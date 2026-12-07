import Foundation

/// Listes paginées, fiches fichiers et comptage.
extension KDriveService {
    /// Une entrée du flux `/files/activities` contient le fichier dans la clé
    /// `file`; elle n'est pas elle-même un `DriveFile`.
    private struct ActivityEntry: Decodable {
        let file: DriveFile?
    }

    func page(
        _ source: FileSource,
        driveId: Int,
        cursor: String?,
        orderBy: [String]? = nil,
        order: String = "asc",
        forceNetwork: Bool = false,
        types: [String] = []
    ) async throws -> CursorPage<DriveFile> {
        // `forceNetwork` : pull-to-refresh, changement de tri et rafraîchissements
        // post-mutation exigent l'état courant du serveur. Sinon, la réponse
        // peut être revalidée par le cache HTTP (ETag → 304 sans re-téléchargement).
        let cachePolicy: URLRequest.CachePolicy = forceNetwork
            ? .reloadIgnoringLocalCacheData
            : .useProtocolCachePolicy
        // Le filtre média ne s'applique qu'aux endpoints qui documentent
        // `types[]` : sur les listes, la valeur serait ignorée en silence et
        // l'app croirait à tort que le serveur a filtré.
        let serverTypes = source.supportsServerMediaTypes ? types : []
        // Page 1 reste à 60 pour un premier affichage rapide (latence kDrive linéaire) ;
        // les pages suivantes passent à 100 pour réduire les allers-retours en scroll.
        let pageLimit = cursor == nil ? 60 : 100
        let endpoint: Endpoint
        switch source {
        case let .intersection(selection):
            guard !selection.ids.isEmpty else { throw APIError.invalidResponse }
            guard selection.categoryExpression.count <= 200 else { throw TagIntersectionError.expressionTooLong }
            guard let credential = TokenStore.credentialFingerprint() else { throw CancellationError() }
            let query = safeOrdering(
                .intersectionFiles(driveId: driveId, selection: selection, cursor: cursor,
                                   limit: pageLimit, types: serverTypes),
                requested: orderBy, order: order, allowed: ["last_modified_at", "relevance"],
                aliases: ["updated_at": "last_modified_at"]
            )
            let page = try await api.get(CursorPage<DriveFile>.self, query,
                                         cachePolicy: cachePolicy, originatingCredential: credential)
            try Task.checkCancellation()
            guard credential == TokenStore.credentialFingerprint() else { throw CancellationError() }
            return page
        case let .directory(directoryId):
            endpoint = safeOrdering(
                .directoryContent(driveId: driveId, directoryId: directoryId, cursor: cursor, limit: pageLimit),
                requested: orderBy,
                order: order,
                allowed: FileSource.browsableOrderingFields
            )
        case let .favorites(limit):
            let favLimit = cursor == nil ? limit : max(limit, 100)
            let favEndpoint = safeOrdering(
                .favorites(driveId: driveId, cursor: cursor, limit: favLimit),
                requested: orderBy,
                order: order,
                allowed: FileSource.browsableOrderingFields
            )
            let page = try await api.get(CursorPage<DriveFile>.self, favEndpoint, cachePolicy: cachePolicy)
            let normalized = page.data?.map { file -> DriveFile in
                var copy = file
                copy.isFavorite = true
                return copy
            }
            return CursorPage<DriveFile>(
                result: page.result,
                data: normalized,
                cursor: page.cursor,
                hasMore: page.hasMore
            )
        case let .recents(limit):
            // 1) Priorité /files/last_modified (fichiers modifiés/uploadés récemment sur le drive).
            // Une liste vide est un résultat valide : on ne bascule vers le
            // repli que sur une erreur propre à ce endpoint (indisponible
            // pour le compte, réponse illisible) — `isFallbackCandidate`.
            // Une panne réseau, un 401 ou un 429 concerne tous les endpoints
            // de la cascade : l'ancien comportement tentait les quatre et
            // multipliait les requêtes vouées à l'échec à chaque chargement.
            do {
                return try await api.get(
                    CursorPage<DriveFile>.self,
                    safeOrdering(
                        .lastModified(driveId: driveId, cursor: cursor, limit: limit),
                        requested: orderBy,
                        order: order,
                        allowed: ["last_modified_at"],
                        aliases: ["updated_at": "last_modified_at"]
                    ),
                    cachePolicy: cachePolicy
                )
            } catch let error as APIError where error.isFallbackCandidate {
                // 2) Fallback /files/recents
                do {
                    return try await api.get(
                        CursorPage<DriveFile>.self,
                        safeOrdering(
                            .recents(driveId: driveId, cursor: cursor, limit: limit),
                            requested: orderBy,
                            order: order,
                            allowed: ["updated_at"],
                            aliases: ["last_modified_at": "updated_at"]
                        ),
                        cachePolicy: cachePolicy
                    )
                } catch let error as APIError where error.isFallbackCandidate {
                    // 3) Fallback /files/activities
                    do {
                        let activityPage = try await api.get(
                            CursorPage<ActivityEntry>.self,
                            safeOrdering(
                                .activities(driveId: driveId, cursor: cursor, limit: limit),
                                requested: orderBy,
                                order: order,
                                allowed: ["created_at"],
                                aliases: ["last_modified_at": "created_at", "updated_at": "created_at"]
                            ),
                            cachePolicy: cachePolicy
                        )
                        var seen: Set<Int> = []
                        let files = (activityPage.data ?? [])
                            .compactMap(\.file)
                            .filter { seen.insert($0.id).inserted }
                        return CursorPage<DriveFile>(
                            result: activityPage.result,
                            data: files,
                            cursor: activityPage.cursor,
                            hasMore: activityPage.hasMore
                        )
                    } catch let error as APIError where error.isFallbackCandidate {
                        // 4) Dernier recours : recherche globale
                        endpoint = safeOrdering(
                            .search(driveId: driveId, query: "", directoryId: nil, cursor: cursor, limit: limit),
                            requested: orderBy,
                            order: order,
                            allowed: ["last_modified_at", "relevance"],
                            aliases: ["updated_at": "last_modified_at"]
                        )
                    }
                }
            }
        case let .category(categoryId):
            endpoint = safeOrdering(
                .categoryFiles(driveId: driveId, categoryId: categoryId, cursor: cursor,
                               limit: pageLimit, types: serverTypes),
                requested: orderBy,
                order: order,
                allowed: serverTypes.isEmpty
                    ? FileSource.browsableOrderingFields
                    : ["last_modified_at", "relevance"],
                aliases: serverTypes.isEmpty ? [:] : ["updated_at": "last_modified_at"]
            )
        case .trash:
            endpoint = safeOrdering(
                .trashContent(driveId: driveId, cursor: cursor, limit: pageLimit),
                requested: orderBy,
                order: order,
                allowed: FileSource.browsableOrderingFields
            )
        case let .trashDirectory(directoryId):
            endpoint = safeOrdering(
                .trashDirectoryContent(driveId: driveId, directoryId: directoryId, cursor: cursor, limit: pageLimit),
                requested: orderBy,
                order: order,
                allowed: FileSource.browsableOrderingFields
            )
        case let .search(query, directoryId):
            endpoint = safeOrdering(
                .search(driveId: driveId, query: query, directoryId: directoryId,
                        cursor: cursor, limit: pageLimit, types: serverTypes),
                requested: orderBy,
                order: order,
                allowed: ["last_modified_at", "relevance"],
                aliases: ["updated_at": "last_modified_at"]
            )
        }
        return try await api.get(CursorPage<DriveFile>.self, endpoint, cachePolicy: cachePolicy)
    }

    /// Chaque endpoint kDrive possède sa propre liste de valeurs `order_by`.
    /// Un tri non pris en charge reste local dans `FileFilters` au lieu de
    /// transformer une page valide en erreur HTTP 400.
    ///
    /// La décision inverse — « le serveur va-t-il vraiment trier ? » — vit
    /// dans `FileSource.supportedServerOrdering`, qui reprend l'intersection
    /// des `allowed:`/`aliases:` ci-dessous. Les deux doivent rester en
    /// accord : ici on protège la requête, là on décide du tri local.
    private func safeOrdering(
        _ endpoint: Endpoint,
        requested: [String]?,
        order: String,
        allowed: Set<String>,
        aliases: [String: String] = [:]
    ) -> Endpoint {
        guard let requested, !requested.isEmpty else { return endpoint }
        let resolved = requested.compactMap { field -> String? in
            if let alias = aliases[field], allowed.contains(alias) {
                return alias
            }
            return allowed.contains(field) ? field : nil
        }
        guard resolved.count == requested.count else { return endpoint }
        if endpoint.path.hasSuffix("/files/search") {
            return endpoint.searchOrdering(resolved, order: order)
        }
        return endpoint.ordering(resolved, order: order)
    }

    /// Fiche complète d'un fichier (v3). Les listes (notamment la recherche
    /// par tag) ne renvoient pas toujours `categories` : cette fiche est la
    /// source fiable pour connaître les tags réellement appliqués.
    func fileInfo(driveId: Int, fileId: Int, credentialFingerprint: String? = TokenStore.credentialFingerprint()) async throws -> DriveFile {
        guard let file = try await api.get(DataResponse<DriveFile>.self, .fileInfo(driveId: driveId, fileId: fileId),
                                          originatingCredential: credentialFingerprint).data else {
            throw APIError.invalidResponse
        }
        return file
    }

    /// Le `size` d’une entrée de liste n’est pas le total récursif du dossier.
    func directorySize(driveId: Int, directoryId: Int, credentialFingerprint: String) async throws -> Int {
        try Task.checkCancellation()
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { throw CancellationError() }
        let response = try await api.get(DataResponse<DirectorySize>.self,
                                         .directorySize(driveId: driveId, directoryId: directoryId),
                                         cachePolicy: .reloadIgnoringLocalCacheData,
                                         originatingCredential: credentialFingerprint)
        try Task.checkCancellation()
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { throw CancellationError() }
        guard let size = response.data?.size else { throw APIError.invalidResponse }
        return size
    }

    /// Nombre total d'éléments d'un dossier (fichiers + dossiers), via
    /// l'endpoint `count` dédié : les listes paginées n'exposent pas de total.
    func directoryCount(driveId: Int, directoryId: Int) async throws -> Int {
        let wrapper = try await api.get(DataResponse<DirectoryCount>.self, .directoryCount(driveId: driveId, directoryId: directoryId))
        guard let count = wrapper.data?.count else { throw APIError.invalidResponse }
        return count
    }

    /// Comptage récursif du drive entier (fichiers et dossiers), via l'endpoint
    /// `count` appliqué à la racine avec `depth=unlimited`. Toujours relu au
    /// réseau : la statistique affichée dans les réglages doit être courante.
    func driveCount(driveId: Int) async throws -> DirectoryCount {
        let wrapper = try await api.get(DataResponse<DirectoryCount>.self, .driveCount(driveId: driveId),
                                         cachePolicy: .reloadIgnoringLocalCacheData)
        guard let data = wrapper.data else { throw APIError.invalidResponse }
        return data
    }

    /// Nombre d'éléments dans la corbeille (`GET /2/drive/{id}/trash/count`).
    func trashCount(driveId: Int) async throws -> Int {
        let wrapper = try await api.get(DataResponse<TrashCount>.self, .trashCount(driveId: driveId),
                                         cachePolicy: .reloadIgnoringLocalCacheData)
        guard let count = wrapper.data?.count else { throw APIError.invalidResponse }
        return count
    }
}
