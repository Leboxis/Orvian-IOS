import Foundation
import Observation

/// Session applicative : token, compte, drives, drive sélectionné.
@MainActor
@Observable
final class SessionStore {
    enum Phase: Equatable {
        case signedOut
        case bootstrapping
        case signedIn
        case error(String)
    }

    private(set) var phase: Phase = .bootstrapping
    private(set) var drives: [Drive] = []
    private(set) var accountId: Int?
    private(set) var selectedDrive: Drive?
    private(set) var signedOutMessage: String?
    private(set) var usesTemporaryCredentials = false
    /// État d'interface qui survit au verrouillage de l'app (voir
    /// `MainTabShellState`). Créé au moment où un drive est sélectionné —
    /// jamais pendant un rendu — et jeté à la déconnexion.
    private(set) var mainShell: MainTabShellState?

    private var sessionGeneration = 0
    private var isSigningIn = false
    private let service: KDriveService
    private let defaults = UserDefaults.standard

    private enum Keys {
        static let accountId = "orvian.account-id"
        static let driveId = "orvian.drive-id"
        static let cachedDrives = "orvian.cached-drives"
    }

    private struct CachedDrives: Codable {
        let fingerprint: String
        let accountId: Int
        let drives: [Drive]
    }

    private static let expiredSessionMessage =
        "Votre token a expiré ou a été révoqué. Connectez-vous avec un token valide."

    init(service: KDriveService = KDriveService()) {
        self.service = service
    }

    // MARK: - Cycle de vie

    /// Au lancement : si un token existe, retrouve compte + drive sélectionné.
    func bootstrap() async {
        let generation = sessionGeneration
        var persisted = await TokenStore.prepare()
        if TokenStore.isReadUnavailable {
            // Le trousseau refuse la lecture quelques instants après un
            // lancement en arrière-plan : réessayer plutôt que d'afficher
            // l'écran de connexion alors que le token est toujours en place.
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, generation == sessionGeneration else { return }
            persisted = await TokenStore.prepare()
        }
        guard !Task.isCancelled, generation == sessionGeneration else { return }
        guard TokenStore.current() != nil else {
            phase = .signedOut
            return
        }
        usesTemporaryCredentials = !persisted
        signedOutMessage = nil
        let preferredDriveId = defaults.object(forKey: Keys.driveId) as? Int
        if let cached = loadCachedDrives(), !cached.drives.isEmpty {
            apply(cached.drives, accountId: cached.accountId, preferredDriveId: preferredDriveId, persist: false)
            phase = .signedIn
            if let driveId = selectedDrive?.id {
                Task { await CategoryLibrary.shared.ensureLoaded(for: driveId) }
            }
            Task { [weak self] in
                guard let self else { return }
                do {
                    try await self.loadDrives(preferredDriveId: self.selectedDrive?.id ?? preferredDriveId)
                } catch {
                    guard generation == self.sessionGeneration, !(error is CancellationError) else { return }
                    if (error as? APIError)?.isUnauthorized == true {
                        self.clearSession(message: Self.expiredSessionMessage)
                    }
                }
            }
            return
        }
        phase = .bootstrapping
        do {
            try await loadDrives(preferredDriveId: preferredDriveId)
            guard generation == sessionGeneration else { return }
            phase = .signedIn
            if let driveId = selectedDrive?.id {
                Task { await CategoryLibrary.shared.ensureLoaded(for: driveId) }
            }
        } catch {
            guard generation == sessionGeneration, !(error is CancellationError) else { return }
            if error is APIError, (error as? APIError)?.isUnauthorized == true {
                clearSession(message: Self.expiredSessionMessage)
            } else {
                phase = .error((error as? APIError)?.errorDescription ?? error.localizedDescription)
            }
        }
    }

    /// Connexion avec un token collé par l'utilisateur.
    func signIn(token: String) async throws {
        sessionGeneration &+= 1
        let generation = sessionGeneration
        isSigningIn = true
        defer { isSigningIn = false }
        discardMediaLinks()
        signedOutMessage = nil
        DirectoryListStore.shared.clear()
        CategoryLibrary.shared.clear()
        usesTemporaryCredentials = !TokenStore.save(token)
        do {
            try await loadDrives(preferredDriveId: nil)
            guard !Task.isCancelled, generation == sessionGeneration else { throw CancellationError() }
            guard selectedDrive != nil else {
                throw APIError.invalidResponse
            }
            phase = .signedIn
        } catch {
            guard generation == sessionGeneration else { throw CancellationError() }
            clearSession(message: nil)
            throw error
        }
    }

    func signOut() {
        clearSession(message: nil)
    }

    /// Ignore un 401 tardif provenant d'un ancien token, puis ferme
    /// immédiatement la session réellement expirée.
    func handleUnauthorized(credentialFingerprint: String?) {
        guard !isSigningIn,
              let credentialFingerprint,
              credentialFingerprint == TokenStore.credentialFingerprint()
        else { return }
        clearSession(message: Self.expiredSessionMessage)
    }

    private func clearSession(message: String?) {
        sessionGeneration &+= 1
        discardMediaLinks()
        // Annuler avant d'effacer le token afin que les URLSession actives
        // cessent d'envoyer des octets avec les anciennes autorisations.
        UploadManager.shared.cancelAllAndClear()
        FileDownloadService.shared.cancelAllAndClear()
        DirectoryListStore.shared.clear()
        CategoryLibrary.shared.clear()
        TokenStore.clear()
        usesTemporaryCredentials = false
        defaults.removeObject(forKey: Keys.accountId)
        defaults.removeObject(forKey: Keys.driveId)
        defaults.removeObject(forKey: Keys.cachedDrives)
        drives = []
        selectedDrive = nil
        accountId = nil
        mainShell = nil
        signedOutMessage = message
        phase = .signedOut
    }

    private func discardMediaLinks() {
        RecentUploadsLoader.shared.clear()
        VideoAssetCache.shared.clear()
        MediaMetadataStore.shared.clearMemory()
        let credential = TokenStore.credentialFingerprint()
        Task {
            if let credential {
                await MediaURLCache.shared.clear(credentialFingerprint: credential)
                await PreparedSubtitleStore.shared.clear(credential: credential)
            }
            await HiresImageStore.shared.purgeCache()
            await GIFImageStore.shared.purgeCache()
            await ThumbnailProvider.shared.clearMemoryAndPrefetch()
            await APIClient.shared.clearHTTPCache()
        }
    }

    func selectDrive(_ drive: Drive) {
        selectedDrive = drive
        refreshMainShell(for: drive)
        defaults.set(drive.id, forKey: Keys.driveId)
    }

    /// Un changement de drive reconstruit l'état d'interface, comme le
    /// `.id(drive.id)` de `RootView` reconstruit les onglets.
    private func refreshMainShell(for drive: Drive) {
        guard mainShell?.driveId != drive.id else { return }
        mainShell = MainTabShellState(driveId: drive.id)
    }

    /// Actualise le quota sans restaurer un ancien choix de drive après l'attente réseau.
    func reloadDrives() async throws {
        guard let accountId else { return }
        let generation = sessionGeneration
        let list = accountId > 0
            ? try await service.drives(accountId: accountId)
            : try await service.accessibleDrives()
        guard !Task.isCancelled, generation == sessionGeneration else { throw CancellationError() }
        guard !list.isEmpty else { throw APIError.invalidResponse }
        apply(list, accountId: accountId, preferredDriveId: selectedDrive?.id)
    }

    // MARK: - Internes

    private func loadDrives(preferredDriveId: Int?) async throws {
        let generation = sessionGeneration
        if let stored = defaults.object(forKey: Keys.accountId) as? Int, stored > 0 {
            do {
                let list = try await service.drives(accountId: stored)
                if !list.isEmpty {
                    guard !Task.isCancelled, generation == sessionGeneration else { throw CancellationError() }
                    apply(list, accountId: stored, preferredDriveId: preferredDriveId)
                    return
                }
            } catch {
                // Un token expiré ne doit pas être masqué par un repli sur la
                // découverte : on remonte immédiatement le 401 pour déclencher
                // la déconnexion propre dans `bootstrap()`.
                if (error as? APIError)?.isUnauthorized == true { throw error }
                // Toute autre erreur (réseau, 5xx…) laisse sa chance à la
                // découverte complète, qui re-trouvera le bon compte.
            }
        }

        let (accountId, list) = try await service.discoverDrives()
        guard !Task.isCancelled, generation == sessionGeneration else { throw CancellationError() }
        if accountId > 0 {
            defaults.set(accountId, forKey: Keys.accountId)
        } else {
            defaults.removeObject(forKey: Keys.accountId)
        }
        apply(list, accountId: accountId, preferredDriveId: preferredDriveId)
    }

    private func apply(_ list: [Drive], accountId: Int, preferredDriveId: Int?, persist: Bool = true) {
        drives = list
        self.accountId = accountId
        if let preferredDriveId, let match = list.first(where: { $0.id == preferredDriveId }) {
            selectedDrive = match
        } else {
            selectedDrive = list.first
        }
        if let selectedDrive {
            refreshMainShell(for: selectedDrive)
            defaults.set(selectedDrive.id, forKey: Keys.driveId)
        }
        if persist, let fingerprint = TokenStore.credentialFingerprint(),
           let data = try? JSONEncoder().encode(CachedDrives(fingerprint: fingerprint, accountId: accountId, drives: list)) {
            defaults.set(data, forKey: Keys.cachedDrives)
        }
    }

    private func loadCachedDrives() -> CachedDrives? {
        guard let fingerprint = TokenStore.credentialFingerprint(),
              let data = defaults.data(forKey: Keys.cachedDrives),
              let cached = try? JSONDecoder().decode(CachedDrives.self, from: data),
              cached.fingerprint == fingerprint
        else { return nil }
        return cached
    }
}
