import Foundation

/// Instantané d'une liste déjà chargée : première(s) page(s), curseur de
/// pagination, compteur du dossier et tri serveur utilisé.
struct DirectoryListSnapshot: Codable {
    var items: [DriveFile]
    var cursor: String?
    var hasMore: Bool
    var totalItemCount: Int?
    var orderBy: [String]
    var order: String
    /// Date de la lecture réseau qui a produit cet instantané : permet aux
    /// appelants de sauter la revalidation quand l'entrée est encore fraîche
    /// (les endpoints coûteux comme `last_modified` ne doivent pas repartir
    /// à chaque bascule d'onglet).
    var fetchedAt: Date = Date()
}

/// Mémoire des listings déjà consultés (dossiers, favoris, recents, tag,
/// corbeille), conservée le temps de la session. Une réouverture affiche
/// l'instantané immédiatement ; le view-model revalide ensuite le réseau
/// en arrière-plan (ETag → 304 si rien n'a changé) et resynchronise
/// l'entrée à chaque mutation locale (corbeille, déplacement, import…).
///
/// Les favoris et le petit aperçu des fichiers récents sont aussi conservés
/// sur disque, isolés par autorisation. Leur restauration est toujours suivie
/// d’une actualisation réseau. Les sources de recherche ne sont pas mémorisées (espace
/// de clés trop vaste pour leur réutilisation).
@MainActor
final class DirectoryListStore {
    static let shared = DirectoryListStore()

    /// Au-delà de cette durée, l'entrée n'est plus servie : la grille
    /// repart du réseau et du squelette, comme sans cache.
    private let ttl: TimeInterval = 5 * 60
    /// Plafond d'entrées ; au-delà, les plus anciennes sont éjectées.
    private let capacity = 50

    private var entries: [String: DirectoryListSnapshot] = [:]
    private var dates: [String: Date] = [:]
    private var prefetchInFlight: Set<String> = []
    private var prefetchTasks: [Task<Void, Never>] = []

    private init() {}

    /// Clé de cache : drive + source + tri serveur courant + filtre média
    /// appliqué par le serveur. Un changement de tri ou de types relit une
    /// autre clé ; le retour au tri par défaut retrouve l'instantané d'origine.
    /// `nil` pour les sources non mémorisées.
    static func cacheKey(
        source: FileSource,
        driveId: Int,
        orderBy: [String],
        order: String,
        types: [String] = []
    ) -> String? {
        guard let credential = TokenStore.credentialFingerprint() else { return nil }
        // Le filtre média n'a de sens que sur les endpoints qui l'acceptent :
        // l'inclure ailleurs créerait deux clés pour une seule et même liste.
        let media = source.supportsServerMediaTypes && !types.isEmpty
            ? "|t:\(types.joined(separator: ","))"
            : ""
        let ordering = "\(orderBy.joined(separator: ","))|\(order)\(media)"
        switch source {
        case let .directory(directoryId):
            return "\(credential)|\(driveId)|dir|\(directoryId)|\(ordering)"
        case let .favorites(limit):
            return "\(credential)|\(driveId)|fav|\(limit)|\(ordering)"
        case let .recents(limit):
            return "\(credential)|\(driveId)|rec|\(limit)|\(ordering)"
        case let .category(categoryId):
            return "\(credential)|\(driveId)|cat-v2|\(categoryId)|\(ordering)"
        case let .intersection(selection):
            guard selection.query.isEmpty else { return nil }
            // Old cursors belonged to one tag, not to the native AND predicate.
            return "\(credential)|\(driveId)|and-v3|\(selection.ids.map(String.init).joined(separator: ","))|\(ordering)"
        case .trash:
            return "\(credential)|\(driveId)|trash|\(ordering)"
        case let .trashDirectory(directoryId):
            return "\(credential)|\(driveId)|trash-dir|\(directoryId)|\(ordering)"
        case .search:
            return nil
        }
    }

    /// Instantané servi s'il existe et n'a pas dépassé le TTL.
    func snapshot(
        source: FileSource,
        driveId: Int,
        orderBy: [String],
        order: String,
        types: [String] = []
    ) -> DirectoryListSnapshot? {
        guard let key = Self.cacheKey(source: source, driveId: driveId, orderBy: orderBy,
                                      order: order, types: types),
              let snapshot = entries[key] else { return nil }
        guard let date = dates[key], Date().timeIntervalSince(date) < ttl else {
            entries.removeValue(forKey: key)
            dates.removeValue(forKey: key)
            return nil
        }
        return snapshot
    }

    /// Âge de l'instantané mémorisé pour une clé, `nil` s'il n'existe pas ou
    /// a expiré. Les vues l'utilisent pour sauter une revalidation réseau
    /// encore inutile (pull-to-refresh et mutations restent toujours servis).
    func store(
        source: FileSource,
        driveId: Int,
        orderBy: [String],
        order: String,
        items: [DriveFile],
        cursor: String?,
        hasMore: Bool,
        totalItemCount: Int?,
        fetchedAt: Date = Date(),
        types: [String] = []
    ) {
        guard let key = Self.cacheKey(source: source, driveId: driveId, orderBy: orderBy,
                                      order: order, types: types) else { return }
        entries[key] = DirectoryListSnapshot(
            items: items,
            cursor: cursor,
            hasMore: hasMore,
            totalItemCount: totalItemCount,
            orderBy: orderBy,
            order: order,
            fetchedAt: fetchedAt
        )
        dates[key] = Date()
        evictIfNeeded()
        if source.isPersistedList, let snapshot = entries[key] {
            FavoritesDiskCache.shared.store(snapshot, key: key)
        }
    }

    func diskSnapshot(
        source: FileSource,
        driveId: Int,
        orderBy: [String],
        order: String,
        types: [String] = []
    ) async -> DirectoryListSnapshot? {
        guard source.isPersistedList,
              let key = Self.cacheKey(source: source, driveId: driveId, orderBy: orderBy,
                                      order: order, types: types)
        else { return nil }
        return await FavoritesDiskCache.shared.snapshot(key: key)
    }

    /// Place immédiatement les réponses d'upload en tête de l'aperçu récent.
    /// L'âge réseau n'est pas renouvelé : le prochain chargement revalide donc
    /// toujours l'index serveur, qui peut mettre quelques secondes à converger.
    func mergeRecentUploads(driveId: Int, files: [DriveFile], limit: Int = 12) {
        guard !files.isEmpty else { return }
        RecentUploadsLoader.shared.recordLocalUploads(driveId: driveId, files: files)
        let source = FileSource.recents(limit: limit)
        let previous = snapshot(source: source, driveId: driveId, orderBy: [], order: "asc")
        let uploadedIDs = Set(files.map(\.id))
        let merged = (files + (previous?.items ?? []).filter { !uploadedIDs.contains($0.id) })
            .filter { !$0.isDirectory }
        // Une grille « voir plus » a peut-être déjà paginé au-delà de 12 :
        // conserver sa profondeur et son curseur au lieu de la rabattre à
        // l'aperçu du Profil.
        let storedItems = previous == nil ? Array(merged.prefix(limit)) : merged
        store(
            source: source,
            driveId: driveId,
            orderBy: [],
            order: "asc",
            items: storedItems,
            cursor: previous?.cursor,
            hasMore: previous?.hasMore ?? false,
            totalItemCount: previous?.totalItemCount,
            // Une entrée créée uniquement par une mutation locale doit être
            // assez ancienne pour provoquer une revalidation immédiate.
            fetchedAt: previous?.fetchedAt ?? Date(timeIntervalSinceNow: -61)
        )
    }

    /// Précharge discrètement en arrière-plan les 1–2 premiers sous-dossiers
    /// et Favoris (si Wi-Fi autorisé), sans concurrencer les miniatures visibles.
    func prefetchIfEligible(driveId: Int, directoryIds: [Int], includeFavorites: Bool) {
        let wifiOnly = UserDefaults.standard.object(forKey: "prefetchOnWiFiOnly") as? Bool ?? true
        guard !wifiOnly || NetworkMonitor.shared.allowsBackgroundPrefetch else { return }
        guard let credential = TokenStore.credentialFingerprint() else { return }

        var targets: [FileSource] = directoryIds.prefix(2).map { .directory($0) }
        if includeFavorites { targets.append(.favorites) }

        var queued: [(FileSource, String)] = []
        for source in targets {
            guard let key = Self.cacheKey(source: source, driveId: driveId, orderBy: [], order: "asc") else { continue }
            if let existing = snapshot(source: source, driveId: driveId, orderBy: [], order: "asc"),
               Date().timeIntervalSince(existing.fetchedAt) < 60 { continue }
            guard !prefetchInFlight.contains(key) else { continue }
            prefetchInFlight.insert(key)
            queued.append((source, key))
        }
        guard !queued.isEmpty else { return }

        let task = Task(priority: .utility) { [weak self] in
            let service = KDriveService()
            defer {
                for (_, key) in queued { self?.prefetchInFlight.remove(key) }
            }
            for (source, _) in queued {
                guard !Task.isCancelled, credential == TokenStore.credentialFingerprint() else { return }
                guard let page = try? await service.page(source, driveId: driveId, cursor: nil) else { continue }
                guard !Task.isCancelled, credential == TokenStore.credentialFingerprint() else { return }
                let items = page.data ?? []
                let hasMore = page.hasMore ?? false
                let totalCount: Int? = {
                    if !hasMore, case .directory = source { return items.count }
                    return nil
                }()
                self?.store(
                    source: source,
                    driveId: driveId,
                    orderBy: [],
                    order: "asc",
                    items: items,
                    cursor: page.cursor,
                    hasMore: hasMore,
                    totalItemCount: totalCount
                )
            }
        }
        prefetchTasks.append(task)
        if prefetchTasks.count > 8 {
            prefetchTasks.removeAll { $0.isCancelled }
        }
    }

    func clear() {
        prefetchTasks.forEach { $0.cancel() }
        prefetchTasks.removeAll()
        prefetchInFlight.removeAll()
        entries.removeAll()
        dates.removeAll()
        FavoritesDiskCache.shared.clear()
    }

    private func evictIfNeeded() {
        guard entries.count > capacity else { return }
        let surplus = entries.count - capacity
        let oldestKeys = dates
            .sorted { $0.value < $1.value }
            .prefix(surplus)
            .map(\.key)
        for key in oldestKeys {
            entries.removeValue(forKey: key)
            dates.removeValue(forKey: key)
        }
    }
}

private extension FileSource {
    var isPersistedList: Bool {
        switch self {
        case .directory, .favorites, .recents, .category: return true
        default: return false
        }
    }
}
