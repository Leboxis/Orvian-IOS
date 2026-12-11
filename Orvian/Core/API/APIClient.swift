import Foundation

extension Notification.Name {
    /// Émise uniquement avec l'empreinte du token qui a reçu un HTTP 401.
    static let apiUnauthorized = Notification.Name("com.orvian.api.unauthorized")
}

/// Client HTTP pour l'API Infomaniak (`https://api.infomaniak.com`).
///
/// Actor : toutes les requêtes décodent hors du MainActor, la vue ne touche
/// jamais le réseau directement.
actor APIClient {
    static let shared = APIClient()

    static let baseURL = URL(string: "https://api.infomaniak.com")!

    private var session: URLSession
    /// GET identiques actuellement en vol, par empreinte (compte + jeton,
    /// politique de cache, URL complète). Une même ressource demandée par
    /// deux vues en même temps ne part qu'une fois sur le réseau ; les
    /// appelants suivants attendent la réponse de la première.
    private let sharedGETs = SharedRequests<String, Data>()

    /// Session dédiée à l'API au lieu de `URLSession.shared` :
    /// - cache URLCache propre à Orvian, dimensionné pour que la revalidation
    ///   ETag/304 reste efficace — le cache partagé système, quelques Mo
    ///   partagés avec tout le téléphone, évince les réponses de listes
    ///   paginées et force leur re-téléchargement complet au retour dans un
    ///   dossier déjà consulté ;
    /// - huit connexions par hôte, comme le régulateur de miniatures.
    /// Les uploads utilisent une autre session partagée.
    init(session: URLSession? = nil) {
        self.session = session ?? URLSession(configuration: APIClient.apiConfiguration())
    }

    /// Unique cache réseau de l'app. Le `URLCache.shared` n'est plus
    /// redimensionné au lancement : l'app ne conserve donc plus deux fois la
    /// même revalidation HTTP, et les deux justifications contradictoires
    /// (150 Mo de part et d'autre) ont disparu. Le volume restant, lui, est
    /// piloté par les Réglages comme celui du cache d'images.
    private static func apiConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = URLCache(
            memoryCapacity: 8 * 1024 * 1024,
            diskCapacity: currentCacheLimitBytes(),
            diskPath: "api-url-cache"
        )
        configuration.httpMaximumConnectionsPerHost = 8
        return configuration
    }

    /// Capacité du cache réseau sur disque en Mo. `0` désactive le cache disque.
    /// Le cache mémoire de 8 Mo reste actif, indépendamment de cette limite.
    ///
    /// 100 Mo par défaut : l'app retenait 150 Mo de réponses dans le cache
    /// partagé *et* 150 Mo dans celui-ci, soit 300 Mo dont l'utilisateur
    /// ne contrôlait rien. La moitié inutile disparaît avec le doublon, et le
    /// reste est réduit d'un tiers et adjustable.
    static func currentCacheLimitMB() -> Int {
        let stored = UserDefaults.standard.object(forKey: "networkCacheLimitMB") as? Int
        return stored ?? 100
    }

    private static func currentCacheLimitBytes() -> Int {
        let megabytes = currentCacheLimitMB()
        // Une capacité de zéro octet désactive le stockage sur disque.
        return megabytes > 0 ? megabytes * 1024 * 1024 : 0
    }

    /// Applique une nouvelle limite sans redémarrer : la session est
    /// reconstruite autour d'un `URLCache` redimensionné. L'ancien magasin est
    /// vidé dans la foulée — il partage le même `diskPath`, deux caches n'y
    /// peuvent pas cohabiter durablement et la nouvelle capacité ne serait pas
    /// la seule appliquée. Seules les requêtes encore en vol peuvent y écrire
    /// quelques kilo-octets avant l'arrêt, éjectés au lancement suivant.
    /// L'annulation de la session, elle, n'a jamais lieu : elle tuerait les
    /// requêtes en vol.
    func applyCacheSettings() {
        let previousSession = session
        let previous = previousSession.configuration.urlCache
        session = URLSession(configuration: Self.apiConfiguration())
        previous?.removeAllCachedResponses()
        previousSession.finishTasksAndInvalidate()
    }

    func clearHTTPCache() {
        session.configuration.urlCache?.removeAllCachedResponses()
    }

    /// Snapshot privé, conservé uniquement le temps d'un upload et de son nettoyage.
    func captureUploadCredential() throws -> UploadCredential {
        try Task.checkCancellation()
        guard let value = TokenStore.current() else { throw APIError.notSignedIn }
        return UploadCredential(bearer: value, fingerprint: TokenStore.fingerprint(of: value))
    }

    func uploadSessionCleanup(driveId: Int, sessionToken: String, credential: UploadCredential) throws -> UploadSessionCleanup {
        let endpoint = Endpoint.cancelUploadSession(driveId: driveId, token: sessionToken)
        guard var components = URLComponents(url: Self.baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.path = endpoint.path
        guard let url = components.url else { throw APIError.invalidURL }
        return UploadSessionCleanup(url: url, credential: credential)
    }

    // MARK: - Requêtes

    /// Requête authentifiée renvoyant les données brutes (miniatures…).
    ///
    /// Politique de cache par défaut (`useProtocolCachePolicy`) : les listes
    /// et fiches peuvent être revalidées par ETag/Last-Modified (le serveur
    /// répond 304 sans re-transférer le corps quand rien n'a changé). Les
    /// appelants qui exigent un état strictement à jour passent
    /// `.reloadIgnoringLocalCacheData`.
    ///
    /// Les GET identiques lancés en parallèle sont dédoublonnés (coalescing) :
    /// la requête part une seule fois et chaque appelant reçoit la même
    /// réponse. Chaque appelant peut annuler son attente ; le réseau est
    /// annulé dès que plus aucun appelant n'en a besoin.
    func data(
        _ endpoint: Endpoint,
        method: String = "GET",
        cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy,
        originatingCredential: String? = nil
    ) async throws -> Data {
        let request = try request(for: endpoint, method: method, cachePolicy: cachePolicy)
        if let originatingCredential {
            guard Self.credentialFingerprint(for: request) == originatingCredential else { throw CancellationError() }
        }
        if method == "GET" {
            return try await coalescedData(for: request, measuredPath: endpoint.path)
        }
        let (data, response, _) = try await transmit(
            request: request,
            measuredMethod: method,
            measuredPath: endpoint.path
        )
        try Self.check(response: response, data: data, credentialFingerprint: Self.credentialFingerprint(for: request))
        return data
    }

    /// Dédoublonnage des GET concurrent : premier appelant = initiateur
    /// (la requête part réellement), appelants suivants = spectateurs de la
    /// même `Task`.
    private func coalescedData(for request: URLRequest, measuredPath: String) async throws -> Data {
        let fingerprint = Self.credentialFingerprint(for: request)
        let key = "\(fingerprint ?? "anon")|\(request.cachePolicy.rawValue)|\(request.url?.absoluteString ?? measuredPath)"
        return try await sharedGETs.value(for: key) { [self] in
            let first = try await self.transmit(
                request: request, measuredMethod: "GET", measuredPath: measuredPath
            )
            var lastData = first.0
            var lastResponse = first.1
            for attempt in 0..<2 {
                guard let http = lastResponse as? HTTPURLResponse,
                      [429, 502, 503, 504].contains(http.statusCode),
                      let delay = Self.retryDelay(for: http, attempt: attempt)
                else { break }
                try await Task.sleep(for: delay)
                try Task.checkCancellation()
                let retry = try await self.transmit(
                    request: request, measuredMethod: "GET", measuredPath: measuredPath
                )
                lastData = retry.0
                lastResponse = retry.1
            }
            try Self.check(response: lastResponse, data: lastData, credentialFingerprint: fingerprint)
            return lastData
        }
    }

    func download(
        _ endpoint: Endpoint,
        cachePolicy: URLRequest.CachePolicy = .reloadIgnoringLocalCacheData
    ) async throws -> (URL, HTTPURLResponse) {
        let req = try request(for: endpoint, method: "GET", cachePolicy: cachePolicy)
        let credentialFingerprint = Self.credentialFingerprint(for: req)
        let (fileURL, response): (URL, URLResponse)
        do {
            (fileURL, response) = try await session.download(for: req)
        } catch {
            if error is CancellationError { throw error }
            if let urlError = error as? URLError, urlError.code == .cancelled {
                throw CancellationError()
            }
            throw APIError.network(error)
        }
        guard let http = response as? HTTPURLResponse else {
            try? FileManager.default.removeItem(at: fileURL)
            throw APIError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            try? FileManager.default.removeItem(at: fileURL)
            if let credentialFingerprint, Self.isAuthorizationRejection(http) {
                Task { @MainActor in
                    NotificationCenter.default.post(name: .apiUnauthorized, object: credentialFingerprint)
                }
            }
            throw APIError.http(status: http.statusCode, code: nil, description: nil)
        }
        return (fileURL, http)
    }

    /// Requête authentifiée décodée en JSON.
    func get<T: Decodable>(
        _ type: T.Type = T.self,
        _ endpoint: Endpoint,
        cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy,
        originatingCredential: String? = nil
    ) async throws -> T {
        let data = try await self.data(endpoint, cachePolicy: cachePolicy, originatingCredential: originatingCredential)
        do {
            return try await ResponseDecoder.decode(T.self, from: data)
        } catch {
            if error is CancellationError { throw error }
            if let apiError = error as? APIError { throw apiError }
            throw APIError.decoding(error, raw: Data(data.prefix(16_384)))
        }
    }

    /// Requête « vide » (POST/DELETE renvoyant `{result, data}`).
    func sendEmpty(_ endpoint: Endpoint, method: String, credentialFingerprint: String? = TokenStore.credentialFingerprint()) async throws {
        try Task.checkCancellation()
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { throw CancellationError() }
        try await send(endpoint, method: method, body: nil, contentType: nil, credentialFingerprint: credentialFingerprint)
    }

    /// Mutation avec corps optionnel (ex. DELETE groupé `{"file_ids": […]}`).
    /// Le retrait groupé de tags exige un corps JSON sur un DELETE, ce que
    /// `sendEmpty` ne permet pas. Lève une erreur si le statut n'est pas 2xx ;
    /// le contenu de la réponse est ignoré.
    func send(_ endpoint: Endpoint, method: String, body: Data?, contentType: String?, credentialFingerprint: String? = TokenStore.credentialFingerprint()) async throws {
        try Task.checkCancellation()
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { throw CancellationError() }
        var request = try request(for: endpoint, method: method, cachePolicy: .reloadIgnoringLocalCacheData)
        guard Self.credentialFingerprint(for: request) == credentialFingerprint else { throw CancellationError() }
        if let body {
            request.httpBody = body
            if let contentType {
                request.setValue(contentType, forHTTPHeaderField: "Content-Type")
            }
        }
        let (data, response, _) = try await transmit(
            request: request,
            measuredMethod: method,
            measuredPath: endpoint.path
        )
        try Self.check(response: response, data: data, credentialFingerprint: Self.credentialFingerprint(for: request))
        try await waitIfAsynchronous(response: response, data: data, credentialFingerprint: credentialFingerprint)
    }

    /// POST avec corps brut (JSON, octet-stream…). Lève une erreur si le
    /// statut HTTP n'est pas 2xx ; le contenu de la réponse est ignoré.
    func post(_ endpoint: Endpoint, body: Data, contentType: String, credentialFingerprint: String? = TokenStore.credentialFingerprint()) async throws {
        try Task.checkCancellation()
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { throw CancellationError() }
        var request = try request(for: endpoint, method: "POST", cachePolicy: .reloadIgnoringLocalCacheData)
        guard Self.credentialFingerprint(for: request) == credentialFingerprint else { throw CancellationError() }
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let (data, response, _) = try await transmit(
            request: request,
            measuredMethod: "POST",
            measuredPath: endpoint.path
        )
        try Self.check(response: response, data: data, credentialFingerprint: Self.credentialFingerprint(for: request))
        try await waitIfAsynchronous(response: response, data: data, credentialFingerprint: credentialFingerprint)
    }

    /// POST décodé, notamment pour l'ouverture et la fermeture des sessions
    /// d'upload où le corps de réponse fait partie de la confirmation.
    func postDecoded<T: Decodable>(
        _ type: T.Type = T.self,
        _ endpoint: Endpoint,
        body: Data? = nil,
        contentType: String = "application/json",
        originatingCredential: String? = nil
    ) async throws -> T {
        try Task.checkCancellation()
        var request = try request(for: endpoint, method: "POST", cachePolicy: .reloadIgnoringLocalCacheData)
        if let originatingCredential {
            guard Self.credentialFingerprint(for: request) == originatingCredential else { throw CancellationError() }
        }
        if let body {
            request.httpBody = body
            request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        }
        let (data, response, _) = try await transmit(
            request: request,
            measuredMethod: "POST",
            measuredPath: endpoint.path
        )
        try Self.check(response: response, data: data, credentialFingerprint: Self.credentialFingerprint(for: request))
        do {
            return try await ResponseDecoder.decode(T.self, from: data)
        } catch {
            if error is CancellationError { throw error }
            if let apiError = error as? APIError { throw apiError }
            throw APIError.decoding(error, raw: Data(data.prefix(16_384)))
        }
    }

    /// PUT avec corps brut (JSON…). Lève une erreur si le statut HTTP n'est pas 2xx.
    func put(_ endpoint: Endpoint, body: Data, contentType: String = "application/json", credentialFingerprint: String? = TokenStore.credentialFingerprint()) async throws {
        try Task.checkCancellation()
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { throw CancellationError() }
        var request = try request(for: endpoint, method: "PUT", cachePolicy: .reloadIgnoringLocalCacheData)
        guard Self.credentialFingerprint(for: request) == credentialFingerprint else { throw CancellationError() }
        request.httpBody = body
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let (data, response, _) = try await transmit(
            request: request,
            measuredMethod: "PUT",
            measuredPath: endpoint.path
        )
        try Self.check(response: response, data: data, credentialFingerprint: Self.credentialFingerprint(for: request))
        try await waitIfAsynchronous(response: response, data: data, credentialFingerprint: credentialFingerprint)
    }

    /// Upload d'un fichier local par streaming (évite le chargement du fichier en RAM).
    /// La réponse doit contenir le fichier créé : un simple statut HTTP 2xx ne
    /// suffit pas à confirmer que kDrive l'a effectivement enregistré.
    func uploadFile(
        _ endpoint: Endpoint,
        fileURL: URL,
        contentType: String,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> DriveFile {
        var request = try request(for: endpoint, method: "POST")
        let credentialFingerprint = Self.credentialFingerprint(for: request)
        request.timeoutInterval = 300
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")

        let (data, response) = try await transferUpload(request: request, fileURL: fileURL, progress: progress)
        try Self.check(response: response, data: data, credentialFingerprint: credentialFingerprint)
        do {
            let envelope = try await ResponseDecoder.decode(DataResponse<DriveFile>.self, from: data)
            guard envelope.result == nil
                    || envelope.result == "success"
                    || envelope.result == "asynchronous"
            else {
                throw APIError.invalidResponse
            }
            guard let uploadedFile = envelope.data else {
                throw APIError.invalidResponse
            }
            return uploadedFile
        } catch let error as APIError {
            throw error
        } catch {
            if error is CancellationError { throw error }
            if let apiError = error as? APIError { throw apiError }
            throw APIError.decoding(error, raw: Data(data.prefix(16_384)))
        }
    }

    /// Envoie un morceau vers l'URL dédiée renvoyée par `upload/session/start`.
    /// Cette URL reste contrôlée : seuls les hôtes Infomaniak autorisés peuvent
    /// recevoir l'en-tête Bearer de l'utilisateur. Le morceau est lu depuis un
    /// fichier temporaire, sans charger le morceau entier en RAM.
    func uploadFile(
        to url: URL,
        fileURL: URL,
        contentType: String,
        originatingCredential: String? = nil,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> Data {
        try Task.checkCancellation()
        var request = try uploadRequest(for: url, method: "POST")
        if let originatingCredential {
            guard Self.credentialFingerprint(for: request) == originatingCredential else { throw CancellationError() }
        }
        request.timeoutInterval = 300
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        let credentialFingerprint = Self.credentialFingerprint(for: request)

        let (data, response) = try await transferUpload(request: request, fileURL: fileURL, progress: progress)
        try Self.check(response: response, data: data, credentialFingerprint: credentialFingerprint)
        return data
    }

    /// Transfert réel d'un upload : la tâche est créée suspendue, enregistrée
    /// auprès du délégué partagé, puis démarrée. La session est partagée (la
    /// réutilisation des connexions est possible d'un transfert à l'autre,
    /// sans recréer une session pour chaque morceau).
    /// L'annulation ne touche que la tâche, jamais la session : `task.cancel()`
    /// est toujours sûr, même sur une `Task` Swift déjà annulée à l'entrée
    /// (l'ancien code appelait `invalidateAndCancel()` avant la création de la
    /// tâche, et `resume()` sur une session invalidée levait une exception).
    private func transferUpload(
        request: URLRequest,
        fileURL: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> (Data, URLResponse) {
        let task = uploadSession.uploadTask(with: request, fromFile: fileURL)
        let completion = UploadTransferMultiplexer.shared.register(
            taskIdentifier: task.taskIdentifier,
            progress: progress
        )
        defer { UploadTransferMultiplexer.shared.remove(taskIdentifier: task.taskIdentifier) }

        do {
            return try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    completion.install(continuation)
                    task.resume()
                }
            } onCancel: {
                task.cancel()
            }
        } catch {
            if error is APIError { throw error }
            // Une annulation explicite (Swift CancellationError ou URLError.cancelled)
            // n'est pas une erreur réseau : on la propage telle quelle pour que
            // l'appelant la distingue d'une vraie perte de connexion.
            if error is CancellationError { throw error }
            if let urlError = error as? URLError, urlError.code == .cancelled {
                throw CancellationError()
            }
            throw APIError.network(error)
        }
    }

    // MARK: - Internes

    /// Transmission réelle d'une requête construite : mesure Perf (durée,
    /// drapeau cache via la sonde de métriques) puis renvoi des données.
    private func transmit(
        request: URLRequest,
        measuredMethod: String,
        measuredPath: String
    ) async throws -> (Data, URLResponse, String?) {
        let credentialFingerprint = Self.credentialFingerprint(for: request)
        let probe = CacheProbeDelegate()
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await PerfTimer.measure(method: measuredMethod, path: measuredPath) {
                let (data, response) = try await session.data(for: request, delegate: probe)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 0
                return ((data, response), status: status, bytes: data.count, fromCache: probe.fromCache)
            }
            return (data, response, credentialFingerprint)
        } catch {
            if error is CancellationError { throw error }
            if let urlError = error as? URLError, urlError.code == .cancelled {
                throw CancellationError()
            }
            throw APIError.network(error)
        }
    }

    private func request(
        for endpoint: Endpoint,
        method: String,
        cachePolicy: URLRequest.CachePolicy = .useProtocolCachePolicy
    ) throws -> URLRequest {
        guard var components = URLComponents(url: Self.baseURL, resolvingAgainstBaseURL: false) else {
            throw APIError.invalidURL
        }
        components.path = endpoint.path
        if !endpoint.query.isEmpty {
            components.queryItems = endpoint.query
        }
        guard let url = components.url else { throw APIError.invalidURL }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        // Les GET profitent de la revalidation HTTP (ETag → 304) ; les
        // mutations passent explicitement `.reloadIgnoringLocalCacheData`.
        request.cachePolicy = cachePolicy
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let token = TokenStore.current() {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        } else {
            throw APIError.notSignedIn
        }
        return request
    }

    private func uploadRequest(for url: URL, method: String) throws -> URLRequest {
        guard Self.isTrustedUploadURL(url) else { throw APIError.invalidURL }
        guard let token = TokenStore.current() else { throw APIError.notSignedIn }

        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = 30
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        return request
    }

    /// Les sessions d'upload peuvent être réparties sur un hôte dédié.
    /// Ne jamais suivre une URL arbitraire : elle recevrait le jeton API.
    static func isTrustedUploadURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https",
              let host = url.host?.lowercased()
        else { return false }
        return host == "api.infomaniak.com"
            || host == "upload.kdrive.infomaniak.com"
            || host.hasSuffix(".upload.kdrive.infomaniak.com")
    }

    private static func retryDelay(for response: HTTPURLResponse, attempt: Int = 0) -> Duration? {
        if let header = response.value(forHTTPHeaderField: "Retry-After")?.trimmingCharacters(in: .whitespacesAndNewlines),
           let seconds = Double(header), seconds.isFinite, seconds >= 0 {
            return .milliseconds(Int64(min(seconds, 5) * 1_000))
        }
        return .milliseconds(attempt == 0 ? 300 : 700)
    }

    /// Seul un 401 rendu par l'hôte d'API prouve que le token est révoqué. Un
    /// 401 sur un segment d'upload (hôte dédié, jeton de session propre à ce
    /// transfert) ne concerne que cette session et ne doit ni déconnecter
    /// l'utilisateur ni vider la file d'uploads en cours.
    private static func isAuthorizationRejection(_ response: HTTPURLResponse) -> Bool {
        response.statusCode == 401 && response.url?.host?.lowercased() == baseURL.host
    }

    private static func check(response: URLResponse, data: Data, credentialFingerprint: String?) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            if let credentialFingerprint, isAuthorizationRejection(http) {
                Task { @MainActor in
                    NotificationCenter.default.post(name: .apiUnauthorized, object: credentialFingerprint)
                }
            }
            let apiError = decodeError(data: data)
            throw APIError.http(status: http.statusCode, code: apiError?.code, description: apiError?.description)
        }
        if data.count <= 16_384,
           let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
           contentType.contains("json"),
           let envelope = try? JSONDecoder.api.decode(ErrorEnvelope.self, from: data),
           envelope.result == "error" {
            throw APIError.http(status: http.statusCode, code: envelope.error?.code, description: envelope.error?.description)
        }
    }

    private static func credentialFingerprint(for request: URLRequest) -> String? {
        guard let authorization = request.value(forHTTPHeaderField: "Authorization"),
              authorization.hasPrefix("Bearer ")
        else { return nil }
        return TokenStore.fingerprint(of: String(authorization.dropFirst("Bearer ".count)))
    }

    /// Polle `GET /1/async/tasks/{uuid}` lorsqu'une mutation kDrive répond
    /// `"result": "asynchronous"` (déplacement/suppression d'un gros dossier,
    /// vidage de corbeille…).
    private func waitIfAsynchronous(
        response: URLResponse,
        data: Data,
        credentialFingerprint: String?
    ) async throws {
        guard data.count <= 4_096,
              let http = response as? HTTPURLResponse,
              let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased(),
              contentType.contains("json"),
              let envelope = try? JSONDecoder.api.decode(AsyncTaskEnvelope.self, from: data),
              envelope.result == "asynchronous",
              let uuid = envelope.data?.uuid, !uuid.isEmpty
        else { return }

        var delayMs: Int64 = 250
        for _ in 0..<60 {
            try Task.checkCancellation()
            if let credentialFingerprint, credentialFingerprint != TokenStore.credentialFingerprint() {
                throw CancellationError()
            }
            let pollReq = try request(for: .asyncTask(uuid: uuid), method: "GET", cachePolicy: .reloadIgnoringLocalCacheData)
            let (pollData, pollResp, _) = try await transmit(
                request: pollReq, measuredMethod: "GET", measuredPath: "/1/async/tasks/{uuid}"
            )
            try Self.check(response: pollResp, data: pollData, credentialFingerprint: Self.credentialFingerprint(for: pollReq))
            let status = try await ResponseDecoder.decode(DataResponse<AsyncTaskStatus>.self, from: pollData)
            switch status.data?.status {
            case "executed":
                return
            case "failed":
                throw APIError.http(
                    status: 500,
                    code: status.data?.error?.code ?? "async_failed",
                    description: status.data?.error?.description ?? "La tâche asynchrone a échoué."
                )
            default:
                try await Task.sleep(for: .milliseconds(delayMs))
                delayMs = min(delayMs * 2, 2_000)
            }
        }
        // Budget de sondage épuisé : le serveur a accepté la mutation sans
        // jamais confirmer son exécution. La déclarer réussie ferait
        // réapparaître l'élément au prochain rafraîchissement.
        throw APIError.unconfirmedOperation
    }

    private static func decodeError(data: Data) -> (code: String?, description: String?)? {
        guard data.count <= 16_384, let envelope = try? JSONDecoder.api.decode(ErrorEnvelope.self, from: data) else { return nil }
        return (envelope.error?.code, envelope.error?.description)
    }
}

/// Session d'upload partagée par tous les transferts : chaque morceau (comme
/// chaque fichier envoyé en direct) peut réutiliser les connexions de son
/// hôte. Le gain dépend du réseau et du serveur ; le nombre de négociations
/// TLS évitées n'est pas mesuré ici. Elle n'est jamais invalidée : elle vit pendant
/// toute la durée du processus.
private let uploadSession: URLSession = {
    let configuration = URLSessionConfiguration.default
    // Six fichiers, jusqu'à quatre segments chacun. Les permis du manager
    // et la fenêtre de segments bornent les requêtes, même en HTTP/2.
    configuration.httpMaximumConnectionsPerHost = 24
    configuration.urlCache = nil
    configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
    return URLSession(
        configuration: configuration,
        delegate: UploadTransferMultiplexer.shared,
        // File série : les rappels du délégué s'exécutent l'un après l'autre.
        delegateQueue: nil
    )
}()

/// Délégué unique de la session d'upload partagée : il route la progression et
/// la fin de chaque transfert vers son appelant, identifié par
/// `taskIdentifier`. Les tâches sont créées suspendues, enregistrées, puis
/// démarrées : aucun événement de session ne peut arriver avant
/// l'enregistrement.
private final class UploadTransferMultiplexer: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    static let shared = UploadTransferMultiplexer()

    private struct Transfer {
        let progress: @Sendable (Double) -> Void
        let completion = TransferCompletion<(Data, URLResponse)>()
        var responseData = Data()
    }

    private let lock = NSLock()
    private var transfers: [Int: Transfer] = [:]

    /// Enregistre une tâche avant son démarrage et renvoie le rendez-vous sur
    /// lequel l'appelant installera sa continuation.
    func register(
        taskIdentifier: Int,
        progress: @escaping @Sendable (Double) -> Void
    ) -> TransferCompletion<(Data, URLResponse)> {
        let transfer = Transfer(progress: progress)
        let completion = transfer.completion
        lock.lock()
        transfers[taskIdentifier] = transfer
        lock.unlock()
        return completion
    }

    /// Oublie la tâche (réussite, échec ou annulation de l'appelant).
    func remove(taskIdentifier: Int) {
        lock.lock()
        transfers.removeValue(forKey: taskIdentifier)
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didSendBodyData bytesSent: Int64,
        totalBytesSent: Int64,
        totalBytesExpectedToSend: Int64
    ) {
        guard totalBytesExpectedToSend > 0 else { return }
        let fraction = Double(totalBytesSent) / Double(totalBytesExpectedToSend)
        lock.lock()
        let progress = transfers[task.taskIdentifier]?.progress
        lock.unlock()
        progress?(min(max(fraction, 0), 1))
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        transfers[dataTask.taskIdentifier]?.responseData.append(data)
        lock.unlock()
    }

    /// Empêche qu'une redirection ne transforme une URL d'upload validée en
    /// destination arbitraire tout en conservant l'en-tête d'autorisation.
    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping (URLRequest?) -> Void
    ) {
        guard let redirectURL = request.url,
              APIClient.isTrustedUploadURL(redirectURL)
        else {
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        lock.lock()
        let transfer = transfers.removeValue(forKey: task.taskIdentifier)
        lock.unlock()

        if let error {
            transfer?.completion.finish(.failure(error))
        } else if let response = task.response {
            transfer?.completion.finish(.success((transfer?.responseData ?? Data(), response)))
        } else {
            transfer?.completion.finish(.failure(APIError.invalidResponse))
        }
    }
}

private struct ErrorEnvelope: Decodable {
    struct Inner: Decodable {
        let code: String?
        let description: String?
    }

    let result: String?
    let error: Inner?
}

private struct AsyncTaskEnvelope: Decodable {
    struct Ref: Decodable {
        let uuid: String?
    }

    let result: String?
    let data: Ref?
}

private struct AsyncTaskStatus: Decodable {
    let status: String
    let error: ErrorEnvelope.Inner?
}

/// Sonde par requête : les métriques URLSession indiquent si la réponse
/// finale a été servie depuis le cache local (entrée encore fraîche, ou
/// revalidée par un 304 sans re-transfert du corps).
private final class CacheProbeDelegate: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    private(set) var fromCache = false

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didFinishCollecting metrics: URLSessionTaskMetrics
    ) {
        fromCache = metrics.transactionMetrics.contains { transaction in
            transaction.resourceFetchType == .localCache
                || (transaction.response as? HTTPURLResponse)?.statusCode == 304
        }
    }
}

extension JSONDecoder {
    static let api: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .useDefaultKeys
        return decoder
    }()
}

