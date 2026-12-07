import Foundation
import Observation

/// Vue-modèle partagé par toutes les grilles paginées
/// (Actualité, Fichiers, Favoris, Média).
@MainActor
@Observable
final class FileGridViewModel {
    private(set) var items: [DriveFile] = [] {
        didSet {
            // Version incrémentale du contenu : les clés de mémoïsation des
            // vues (cache des filtres, tâches de pagination et de métadonnées)
            // s'appuient sur ce compteur au lieu de relire tout le tableau à
            // chaque rendu — un coût O(n) par frame sur les très grandes
            // listes. Toute mutation passe ici, y compris la modification
            // d'un élément (nom, favori, couleur, tags), le tri ou l'ajout
            // paginé, car un tableau valeur est réécrit en entier.
            // Dans une opération groupée (`withoutSnapshot`), la révision
            // n'est comptée qu'une fois, à la fin : `mergeUploaded` faisait
            // removeAll + append + sort, donc trois redessins de la grille
            // pour un seul import confirmé.
            if snapshotSuppressionDepth > 0 {
                revisionBumpPending = true
            } else {
                itemsRevision &+= 1
            }
            // Les mutations locales (corbeille, déplacement, import, favoris,
            // renommage…) resynchronisent l'entrée de cache : une réouverture
            // de la liste affiche immédiatement l'état à jour.
            // Regroupées via `withoutSnapshot`, plusieurs mutations
            // synchrones (ex. removeAll + append + sort) ne stockent qu'une
            // fois au lieu de N fois.
            if loadedOnce {
                if snapshotSuppressionDepth > 0 {
                    snapshotDirtyWhileSuppressed = true
                } else {
                    storeListSnapshot()
                }
            }
        }
    }
    /// Compteur incrémenté à chaque mutation de `items`.
    private(set) var itemsRevision = 0
    private(set) var isInitialLoading = false
    private(set) var isLoadingMore = false
    private(set) var hasMore = false
    /// Nombre total d'éléments renvoyé par le serveur (première page).
    /// `nil` tant que le chargement n'a pas eu lieu ou si le endpoint
    /// ne fournit pas cette information.
    private(set) var totalItemCount: Int?
    private(set) var errorMessage: String?
    /// Erreurs des opérations de mutation (favoris, corbeille, restauration,
    /// déplacement, renommage, couleur) : séparées de `errorMessage` (chargement
    /// et pagination) pour que l'UI affiche une alerte dédiée au lieu du
    /// bouton « Réessayer » réservé à la pagination.
    private(set) var mutationErrorMessage: String?
    /// Index id → catégorie pour afficher les pastilles de tags des cartes.
    /// Il reste lié au cache partagé afin que les renommages et suppressions
    /// confirmés soient reflétés sans recharger tous les fichiers.
    var categoriesById: [Int: Category] {
        CategoryLibrary.shared.categories(for: driveId)
    }

    @ObservationIgnored private var cursor: String?
    @ObservationIgnored private var loadedOnce = false
    @ObservationIgnored private var fetchedAt = Date.distantPast
    private let credentialFingerprint = TokenStore.credentialFingerprint()
    private var isCurrentSession: Bool {
        !Task.isCancelled && credentialFingerprint != nil
            && credentialFingerprint == TokenStore.credentialFingerprint()
    }

    private func publish(_ mutation: FileGridMutation) {
        guard isCurrentSession else { return }
        // Enregistrer aussi les confirmations originaires de cette grille :
        // elle peut ne pas être montée (donc ne pas recevoir son propre broadcast).
        confirmedMutationGeneration &+= 1
        FileGridMutationCenter.shared.publish(mutation, credentialFingerprint: credentialFingerprint)
    }

    private(set) var isReloading = false
    /// Invalide toute réponse appartenant à un rechargement ou une pagination
    /// antérieur. Un ancien tri ne peut ainsi jamais remplacer le plus récent.
    @ObservationIgnored private var dataGeneration = 0
    /// Un nouveau tri doit obtenir sa première page avant de paginer.
    @ObservationIgnored private var orderingNeedsReload = false
    /// Les GET commencés avant une confirmation ne peuvent plus publier ni page
    /// ni compteur. Séparé de dataGeneration : les defer du propriétaire de la
    /// requête libèrent encore les flags, même si une mutation la rend obsolète.
    @ObservationIgnored private var confirmedMutationGeneration = 0
    /// Tri serveur en cours (`order_by[]` + sens) : conservé pour que la
    /// pagination continue dans le même ordre que la première page.
    @ObservationIgnored private var orderBy: [String] = []
    @ObservationIgnored private var order = "asc"
    /// Types kDrive (`types[]`) déjà appliqués par le serveur pour la liste
    /// courante. Conservés comme le tri : chaque page suivante doit demander
    /// exactement le même filtre, sinon la pagination mélangerait deux
    /// ensembles de résultats.
    @ObservationIgnored private var mediaTypes: [String] = []
    /// Empêche deux taps rapides de lancer des valeurs favorites opposées en
    /// parallèle pour le même fichier.
    @ObservationIgnored private var favoriteMutationsInFlight: Set<Int> = []
    /// Regroupement des écritures cache : `mergeUploaded` fait
    /// removeAll + append + sort, soit 3 `didSet`. Sans regroupement, 3
    /// snapshots mémoire (et 3 révisions) pour une seule opération logique.
    @ObservationIgnored private var snapshotSuppressionDepth = 0
    @ObservationIgnored private var snapshotDirtyWhileSuppressed = false
    /// Au moins un `items` muté pendant l'opération groupée en cours : la
    /// révision n'est comptée qu'une fois, quand la profondeur revient à zéro.
    @ObservationIgnored private var revisionBumpPending = false
    /// Une écriture d'instantané est en attente : les mutations suivantes se
    /// regrouperont avec elle au lieu d'en écrire une chacune.
    @ObservationIgnored private var snapshotWriteScheduled = false
    /// Mémoïsation du filtre/tri de la grille. Elle vit ici, et non dans un
    /// `@State` de la vue : la muter pendant l'évaluation du `body` est
    /// précisément ce que SwiftUI signale comme écriture d'état pendant une
    /// mise à jour (comportement non défini, avertissements en console,
    /// redessins en boucle). Le composant qui possède les données possède donc
    /// aussi le calcul dérivé, et rien n'est écrit pendant le rendu.
    @ObservationIgnored private var visibleItemsCache = VisibleItemsCache()

    func visibleSnapshot(filters: FileFilters, searchText: String, foldersFirst: Bool) -> VisibleFileSnapshot {
        let metadata = MediaMetadataStore.shared
        let needsMetadata = filters.sort == .duration || filters.orientation != nil || filters.highResolutionVideosOnly
        let key = VisibleItemsKey(source: source, driveId: driveId, itemsRevision: itemsRevision,
                                  filters: filters, searchText: source.isServerFiltered ? "" : searchText,
                                  metadataRevision: needsMetadata ? metadata.revision : 0,
                                  foldersFirst: foldersFirst)
        return VisibleFileSnapshot(key: key, items: visibleItems(key: key, mediaMetadata: metadata))
    }

    /// Éléments après filtres, recherche et tri, mémoïsés par `key`. La clé
    /// est purement incrémentale : sa comparaison est O(1) au lieu de relire
    /// tout le tableau à chaque rendu.
    func visibleItems(key: VisibleItemsKey, mediaMetadata: MediaMetadataStore) -> [DriveFile] {
        visibleItemsCache.visibleItems(
            key: key,
            items: items,
            mediaMetadata: mediaMetadata
        )
    }

    /// Exécute `work` en ne comptant qu'une seule révision et en ne stockant
    /// qu'un seul snapshot à la fin, même si `items` est muté plusieurs fois.
    /// Les lectures concurrentes sur le MainActor ne peuvent pas observer
    /// d'état intermédiaire.
    private func withoutSnapshot<T>(_ work: () -> T) -> T {
        snapshotSuppressionDepth += 1
        defer {
            snapshotSuppressionDepth = max(0, snapshotSuppressionDepth - 1)
            // Imbrication : seule l'opération la plus externe publie.
            // (`return` est interdit dans un `defer`, d'où le `if`.)
            if snapshotSuppressionDepth == 0 {
                // La révision d'abord : la grille re-rend avec un compteur à
                // jour, puis l'instantané est écrit.
                if revisionBumpPending {
                    revisionBumpPending = false
                    itemsRevision &+= 1
                }
                if snapshotDirtyWhileSuppressed, loadedOnce {
                    snapshotDirtyWhileSuppressed = false
                    storeListSnapshot()
                }
            }
        }
        return work()
    }

    let source: FileSource
    let driveId: Int
    private let service: KDriveService

    /// Âge maximal d'un instantané servi sans revalidation réseau. Au-delà,
    /// la réouverture revalide en arrière-plan (ETag → 304 si inchangé).
    /// Pull-to-refresh, changement de tri et mutations passent toujours par
    /// le réseau, indépendamment de ce seuil.
    private static let freshSnapshotInterval: TimeInterval = 60

    init(source: FileSource, driveId: Int, service: KDriveService = KDriveService()) {
        self.source = source
        self.driveId = driveId
        self.service = service
    }

    // MARK: - Chargement

    /// Charge au premier affichage de l'onglet uniquement. Si une liste
    /// déjà consultée figure dans le cache mémoire, elle est affichée
    /// immédiatement (contenu, pagination et compteur) pendant que le
    /// réseau revalide en arrière-plan : la réouverture d'un dossier ne
    /// repasse plus par le squelette ni par un aller-retour bloquant.
    /// Un instantané encore frais (moins de 60 s) saute cette revalidation :
    /// les endpoints coûteux côté serveur (`last_modified`, ~1 s) ne sont pas
    /// relancés à chaque bascule d'onglet.
    func loadIfNeeded() async {
        guard !isInitialLoading, !isReloading else { return }
        if !loadedOnce, case let .intersection(selection) = source, !selection.query.isEmpty {
            let generation = dataGeneration
            isInitialLoading = true
            do { try await Task.sleep(for: .milliseconds(250)) }
            catch {
                if dataGeneration == generation { isInitialLoading = false }
                return
            }
            guard dataGeneration == generation else { return }
            isInitialLoading = false
            guard isCurrentSession else { return }
        }
        // L'écriture de l'instantané est différée : la vider d'abord, sinon
        // une grille qui remonte pourrait lire une entrée antérieure à la
        // dernière mutation confirmée.
        flushPendingSnapshot()
        if loadedOnce {
            if source == RecentUploadsLoader.source, orderBy.isEmpty,
               let head = RecentUploadsLoader.shared.cachedMemorySnapshot(driveId: driveId),
               head.fetchedAt > fetchedAt {
                // Le Profil a déjà revalidé la tête : adopter cette page via le
                // loader partagé, sans lancer un second GET ni mélanger les curseurs.
                await reload(refreshCount: false)
                return
            }
            // SwiftUI peut conserver le view model alors que l'abonnement au
            // PassthroughSubject de sa vue est démonté. Vérifier aussi cet état
            // vivant au remontage, sans invalider les autres sources du drive.
            let currentSnapshot = DirectoryListSnapshot(
                items: items,
                cursor: cursor,
                hasMore: hasMore,
                totalItemCount: totalItemCount,
                orderBy: orderBy,
                order: order,
                fetchedAt: fetchedAt
            )
            let hasExpired = Date().timeIntervalSince(fetchedAt) > Self.freshSnapshotInterval
            if orderingNeedsReload || hasExpired || FileGridMutationCenter.shared.isSnapshotStale(
                currentSnapshot,
                source: source,
                driveId: driveId
            ) {
                await reload(forceNetwork: true)
            }
            return
        }
        let restoreGeneration = dataGeneration
        let restoreMutationGeneration = confirmedMutationGeneration
        let memorySnapshot: DirectoryListSnapshot?
        if source == RecentUploadsLoader.source, orderBy.isEmpty {
            memorySnapshot = RecentUploadsLoader.shared.cachedMemorySnapshot(driveId: driveId)
        } else {
            memorySnapshot = DirectoryListStore.shared.snapshot(
                source: source,
                driveId: driveId,
                orderBy: orderBy,
                order: order,
                types: mediaTypes
            )
        }
        // Une lecture disque n'empêche pas SwiftUI de rendre l'écran.
        // Réserver le chargement pendant l'attente évite deux restaurations.
        isInitialLoading = true
        let diskSnapshot: DirectoryListSnapshot?
        if memorySnapshot == nil {
            diskSnapshot = await DirectoryListStore.shared.diskSnapshot(
                source: source, driveId: driveId, orderBy: orderBy, order: order,
                types: mediaTypes
            )
        } else {
            diskSnapshot = nil
        }
        guard dataGeneration == restoreGeneration else {
            // Un `reload` concurrent a pris le relais : mourir sans laisser
            // `isInitialLoading` bloqué (squelette permanent et pagination
            // `loadMoreIfNeeded` verrouillée par sa garde).
            isInitialLoading = false
            return
        }
        isInitialLoading = false
        guard !Task.isCancelled,
              credentialFingerprint == TokenStore.credentialFingerprint() else { return }
        if confirmedMutationGeneration != restoreMutationGeneration {
            await reload(forceNetwork: true)
            return
        }
        if let snapshot = memorySnapshot ?? diskSnapshot {
            // Les onglets hors Home sont démontés et manquent donc les valeurs
            // du PassthroughSubject. Ne restaurer ni servir 60 s un snapshot
            // qui ne reflète pas une mutation confirmée pendant leur absence.
            if FileGridMutationCenter.shared.isSnapshotStale(
                snapshot,
                source: source,
                driveId: driveId
            ) {
                await reload(forceNetwork: true)
                return
            }
            // L'ordre des affectations importe : `items` en dernier déclenche
            // la resynchronisation du cache avec un état déjà complet.
            // `withoutSnapshot` ne change rien ici : `items` n'est affecté
            // qu'une fois, donc une seule révision et une seule écriture.
            withoutSnapshot {
                orderBy = snapshot.orderBy
                order = snapshot.order
                cursor = snapshot.cursor
                hasMore = snapshot.hasMore
                totalItemCount = snapshot.totalItemCount
                fetchedAt = snapshot.fetchedAt
                loadedOnce = true
                items = snapshot.items
            }
            // Revalidation silencieuse : les cartes restent affichées et
            // l'ETag renvoie 304 (quelques octets) si rien n'a changé.
            // Un instantané de moins de 60 s est jugé à jour : aucun appel.
            if diskSnapshot != nil || Date().timeIntervalSince(snapshot.fetchedAt) > Self.freshSnapshotInterval {
                await reload(forceNetwork: diskSnapshot != nil)
            }
            return
        }
        await reload()
    }

    /// Efface l'erreur de mutation après sa présentation à l'utilisateur.
    func clearMutationError() {
        mutationErrorMessage = nil
    }

    /// Applique le tri courant sans recharger. Un vue-modèle neuf (recherche)
    /// part ainsi de l'ordre demandé par l'écran au lieu de l'ordre
    /// d'origine : sans cela, lancer un tri puis rechercher laissait les
    /// résultats dans l'ordre de pertinence, le tri local étant lui aussi
    /// ignoré au profit d'un serveur censé avoir trié.
    func applySort(_ filters: FileFilters) {
        orderBy = (filters.serverOrderBy ?? []).filter { source.supportedServerOrdering.contains($0) }
        order = orderBy.isEmpty ? "asc" : filters.serverOrder
        mediaTypes = filters.serverHandlesMedia(source) ? (filters.serverMediaTypes ?? []) : []
    }

    /// Realigne le tri et le filtre média sur l'état du menu de filtres, en
    /// rechargeant seulement si l'un des deux a réellement changé côté serveur.
    /// La grille ne recharge que le vue-modèle qu'elle affiche : un tri modifié
    /// pendant la recherche ne parvenait donc jamais au vue-modèle du dossier,
    /// qui repartait de son ancien ordre une fois la recherche effacée, alors
    /// que le menu affiche encore le tri choisi.
    ///
    /// Même raison pour le filtre média : « Vidéos » envoyé au serveur change
    /// l'ensemble des résultats, pas seulement leur présentation. Continuer à
    /// paginer l'ancien ensemble donnerait des pages incohérentes.
    func syncSort(with filters: FileFilters) async {
        let newOrder = (filters.serverOrderBy ?? []).filter { source.supportedServerOrdering.contains($0) }
        let newDirection = newOrder.isEmpty ? "asc" : filters.serverOrder
        let newTypes = filters.serverHandlesMedia(source) ? (filters.serverMediaTypes ?? []) : []
        guard orderBy != newOrder || order != newDirection || mediaTypes != newTypes else { return }
        guard loadedOnce || isReloading || isInitialLoading else {
            // Rien à recharger : le prochargement partira du bon ordre.
            applySort(filters)
            return
        }
        await reload(sortedBy: filters, forceNetwork: true, refreshCount: false)
    }

    /// Rafraîchit en conservant les anciennes cartes à l'écran.
    ///
    /// `forceNetwork` (pull-to-refresh, changement de tri, rafraîchissement
    /// post-mutation) impose une lecture réseau sans cache HTTP. Sans lui,
    /// la revalidation ETag/304 sert la liste inchangée en quelques octets.
    func reload(
        sortedBy: FileFilters? = nil,
        forceNetwork: Bool = false,
        refreshCount: Bool = true
    ) async {
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { return }
        if let sortedBy {
            // Un tri serveur (dates, type, poids) remplace l'ordre par défaut
            // ; les tris restants (durée, médias, orientation) sont locaux et
            // n'exigent aucune relecture ordonnée. Le filtre média, lui, est
            // appliqué par le serveur sur les sources qui le permettent : il
            // change l'ensemble de résultats et impose donc une première page.
            let newOrderBy = (sortedBy.serverOrderBy ?? []).filter { source.supportedServerOrdering.contains($0) }
            let newOrder = newOrderBy.isEmpty ? "asc" : sortedBy.serverOrder
            let newTypes = sortedBy.serverHandlesMedia(source) ? (sortedBy.serverMediaTypes ?? []) : []
            if orderBy != newOrderBy || order != newOrder || mediaTypes != newTypes {
                orderingNeedsReload = true
                cursor = nil
                hasMore = false
            }
            orderBy = newOrderBy
            order = newOrder
            mediaTypes = newTypes
        }
        if source == RecentUploadsLoader.source, orderBy.isEmpty {
            // Sans champs de tri, le serveur ignore le sens ; garder la clé
            // canonique du loader pour préserver les pages et le curseur au retour.
            order = "asc"
        }
        dataGeneration &+= 1
        let requestGeneration = dataGeneration
        let requestMutationGeneration = confirmedMutationGeneration
        let requestedOrderBy = orderBy
        let requestedOrder = order
        isLoadingMore = false
        isReloading = true
        isInitialLoading = items.isEmpty
        errorMessage = nil
        defer {
            if dataGeneration == requestGeneration {
                isReloading = false
                isInitialLoading = false
            }
        }
        do {
            // Les tags sont observables : leurs pastilles apparaîtront à la
            // fin de cette tâche, sans retenir la publication des fichiers.
            let categoryDriveId = driveId
            let categoryCredential = credentialFingerprint
            Task {
                guard categoryCredential == TokenStore.credentialFingerprint() else { return }
                await CategoryLibrary.shared.ensureLoaded(for: categoryDriveId)
            }
            let currentCount = totalItemCount
            let page: (data: [DriveFile]?, cursor: String?, hasMore: Bool?, fetchedAt: Date)
            if source == RecentUploadsLoader.source, requestedOrderBy.isEmpty {
                // L'aperçu Profil et « Uploads récents » attendent la même première
                // page et partagent le cache. La pagination reste indépendante.
                guard let snapshot = await RecentUploadsLoader.shared.refresh(
                    driveId: driveId, forceNetwork: forceNetwork
                ) else {
                    try Task.checkCancellation()
                    throw APIError.invalidResponse
                }
                page = (snapshot.items, snapshot.cursor, snapshot.hasMore, snapshot.fetchedAt)
            } else {
                let response = try await service.page(
                    source,
                    driveId: driveId,
                    cursor: nil,
                    orderBy: requestedOrderBy.isEmpty ? nil : requestedOrderBy,
                    order: requestedOrder,
                    forceNetwork: forceNetwork,
                    types: mediaTypes
                )
                page = (response.data, response.cursor, response.hasMore, Date())
            }
            guard !Task.isCancelled, dataGeneration == requestGeneration,
                  confirmedMutationGeneration == requestMutationGeneration,
                  credentialFingerprint == TokenStore.credentialFingerprint() else {
                if dataGeneration == requestGeneration {
                    isReloading = false
                    isInitialLoading = false
                    if (!loadedOnce || orderingNeedsReload), isCurrentSession,
                       confirmedMutationGeneration != requestMutationGeneration {
                        // Un premier chargement ou un nouveau tri a besoin de sa page.
                        // Relancer hors du count obsolète, sans réutiliser un ancien curseur.
                        Task {
                            guard isCurrentSession, dataGeneration == requestGeneration else { return }
                            await reload(forceNetwork: true, refreshCount: refreshCount)
                        }
                    }
                }
                return
            }
            // Curseur et compteur d'abord, items en dernier : la sauvegarde
            // déclenchée par `didSet` capture toujours un état cohérent.
            cursor = page.cursor
            hasMore = page.hasMore ?? false
            fetchedAt = page.fetchedAt
            loadedOnce = true
            orderingNeedsReload = false
            items = filterItemsIfNeeded(page.data ?? [])
            let countItemsRevision = itemsRevision
            // Release the skeleton/pager as soon as the page arrives.
            isReloading = false
            isInitialLoading = false
            if case let .directory(directoryId) = source {
                let firstSubfolders = items.lazy.filter(\.isDirectory).prefix(2).map(\.id)
                DirectoryListStore.shared.prefetchIfEligible(
                    driveId: driveId,
                    directoryIds: Array(firstSubfolders),
                    includeFavorites: directoryId == 1
                )
            }
            if !hasMore {
                // Page 1 complète : inutile d'appeler `/count` (~207 ms économisés).
                if refreshCount, case .directory = source {
                    totalItemCount = items.count
                    storeListSnapshot()
                }
                return
            }
            async let countTask: Int? = refreshCount ? fetchDirectoryCount() : currentCount
            let freshCount = await countTask
            guard isCurrentSession, dataGeneration == requestGeneration,
                  confirmedMutationGeneration == requestMutationGeneration,
                  itemsRevision == countItemsRevision else { return }
            if let freshCount {
                totalItemCount = freshCount
                storeListSnapshot()
            }
        } catch {
            guard !Task.isCancelled, dataGeneration == requestGeneration,
                  credentialFingerprint == TokenStore.credentialFingerprint() else { return }
            if confirmedMutationGeneration != requestMutationGeneration {
                // Une erreur obsolète ne doit pas laisser le premier écran vide
                // sans erreur ni possibilité de reprise.
                if (!loadedOnce || orderingNeedsReload), isCurrentSession {
                    Task {
                        guard isCurrentSession, dataGeneration == requestGeneration else { return }
                        await reload(forceNetwork: true, refreshCount: refreshCount)
                    }
                }
                return
            }
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Vraie quantité d'un dossier via l'endpoint `count` dédié (les listes
    /// paginées n'exposent pas de total). Sans résultat, `nil` : le compteur
    /// affiché retombe sur les éléments chargés ou conserve l'ancienne valeur.
    private func fetchDirectoryCount() async -> Int? {
        guard case let .directory(directoryId) = source else { return nil }
        return try? await service.directoryCount(driveId: driveId, directoryId: directoryId)
    }

    /// Pagination infinie : déclenché par l'apparition des dernières cartes.
    func loadMoreIfNeeded() async {
        guard hasMore, !orderingNeedsReload, !isLoadingMore, !isInitialLoading, !isReloading else { return }
        let requestGeneration = dataGeneration
        let requestMutationGeneration = confirmedMutationGeneration
        let requestedCursor = cursor
        let requestedOrderBy = orderBy
        let requestedOrder = order
        // Filtre média figé avec le curseur : la page suivante doit décrire
        // exactement le même ensemble que celui qui a produit ce curseur.
        let requestedTypes = mediaTypes
        isLoadingMore = true
        // Une nouvelle demande est une tentative explicite : elle efface
        // l'erreur précédente afin que le pager et le bouton « Réessayer »
        // puissent réellement relancer la même page.
        errorMessage = nil
        defer {
            if dataGeneration == requestGeneration {
                isLoadingMore = false
            }
        }
        do {
            let page = try await service.page(
                source,
                driveId: driveId,
                cursor: requestedCursor,
                orderBy: requestedOrderBy.isEmpty ? nil : requestedOrderBy,
                order: requestedOrder,
                types: requestedTypes
            )
            guard !Task.isCancelled, dataGeneration == requestGeneration,
                  confirmedMutationGeneration == requestMutationGeneration,
                  credentialFingerprint == TokenStore.credentialFingerprint() else { return }
            let existing = Set(items.map(\.id))
            let filtered = filterItemsIfNeeded(page.data ?? [])
            let appended = filtered.filter { !existing.contains($0.id) }
            // Même invariant que dans `reload` : cursor/hasMore d'abord,
            // items ensuite, pour que le snapshot issu de `didSet` capture
            // la pagination à jour avec les nouvelles cartes.
            cursor = page.cursor
            hasMore = page.hasMore ?? false
            // Le serveur a renvoyé la même page (curseur inchangé, aucun
            // élément nouveau, p. ex. curseur d'un autre endpoint) : couper
            // `hasMore` au lieu de re-demander la même page à chaque
            // apparition de carte, sans rien afficher ni signaler d'erreur.
            if page.cursor == requestedCursor, appended.isEmpty {
                hasMore = false
            }
            items.append(contentsOf: appended)
        } catch {
            guard !Task.isCancelled, dataGeneration == requestGeneration,
                  confirmedMutationGeneration == requestMutationGeneration,
                  credentialFingerprint == TokenStore.credentialFingerprint() else { return }
            errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func filterItemsIfNeeded(_ raw: [DriveFile]) -> [DriveFile] {
        var seen: Set<Int> = []
        let unique = raw.filter { seen.insert($0.id).inserted }
        switch source {
        case .recents:
            return unique.filter { !$0.isDirectory }
        default:
            return unique
        }
    }

    /// Recale localement le compteur du dossier après corbeille, déplacement
    /// ou import : évite un aller-retour `count` juste pour le badge.
    private func adjustItemCount(by delta: Int) {
        guard delta != 0, case .directory = source, let current = totalItemCount else { return }
        totalItemCount = max(0, current + delta)
    }

    /// Écrit (ou réécrit) l'instantané de la liste dans le cache mémoire.
    /// Appelé après un chargement complet, et à chaque mutation de `items`
    /// via `didSet` tant que la liste a été chargée au moins une fois.
    ///
    /// L'écriture est **différée au tour suivant du MainActor** et les appels
    /// se regroupent : le store mémoire conserve le tableau `items` vivant, si
    /// bien que la mutation suivante devait recopier la liste entière (5 000
    /// fiches sur un gros dossier) sur le fil principal. Chaque étoile posée
    /// payait donc ce prix. En n'écrivant qu'une fois par salve, le tampon
    /// reste unique entre deux écritures et les mutations redeviennent en
    /// place, sans copie.
    private func storeListSnapshot() {
        guard credentialFingerprint == TokenStore.credentialFingerprint() else { return }
        guard !snapshotWriteScheduled else { return }
        snapshotWriteScheduled = true
        // La tâche hérite du MainActor : elle attend le tour suivant, puis
        // écrit l'état le plus récent — les mutations intermédiaires de la
        // même salve sont donc regroupées. `self` est capturé fort : une
        // écriture perdue laisserait le cache disque des favoris en retrait
        // de la dernière mutation confirmée. Aucun cycle n'est créé, la tâche
        // ne vit que le temps d'un tour.
        Task {
            await Task.yield()
            snapshotWriteScheduled = false
            guard loadedOnce else { return }
            commitListSnapshot()
        }
    }

    /// Écrit l'instantané en attente sans attendre : un état plus récent ne
    /// doit jamais être masqué par une entrée plus ancienne au remontage.
    private func flushPendingSnapshot() {
        guard snapshotWriteScheduled else { return }
        snapshotWriteScheduled = false
        commitListSnapshot()
    }

    private func commitListSnapshot() {
        // Les cartes de l’ancien ordre ne doivent pas être enregistrées sous
        // la clé du nouveau tri avant sa première page validée.
        guard !orderingNeedsReload, credentialFingerprint == TokenStore.credentialFingerprint() else { return }
        DirectoryListStore.shared.store(
            source: source,
            driveId: driveId,
            orderBy: orderBy,
            order: order,
            items: items,
            cursor: cursor,
            hasMore: hasMore,
            totalItemCount: totalItemCount,
            fetchedAt: fetchedAt,
            types: mediaTypes
        )
    }

    /// Insère immédiatement les fichiers confirmés par la réponse d'upload.
    /// Cela masque le léger délai possible de l'index du dossier côté serveur,
    /// sans déclencher plusieurs rechargements réseau successifs.
    func mergeUploaded(_ uploadedFiles: [DriveFile]) {
        mergeUploaded(uploadedFiles, broadcast: true)
    }

    private func mergeUploaded(_ uploadedFiles: [DriveFile], broadcast: Bool) {
        guard isCurrentSession, !uploadedFiles.isEmpty else { return }
        let now = Date().timeIntervalSince1970
        // La réponse d'upload n'annonce pas toujours les dates ; les compléter
        // avec l'instant de l'import garantit qu'un tri « Date d'importation »
        // ou « Date de modification » place le fichier fraîchement uploadé
        // tout en haut au lieu de le reléguer hors de la première page.
        let merged = uploadedFiles.map { file -> DriveFile in
            var file = file
            if file.addedAt == nil { file.addedAt = now }
            if file.lastModifiedAt == nil { file.lastModifiedAt = now }
            if file.updatedAt == nil { file.updatedAt = now }
            return file
        }
        withoutSnapshot {
            let uploadedIDs = Set(merged.map(\.id))
            let existingIDs = Set(items.map(\.id))
            // Compteur d'abord, items ensuite : le snapshot issu de `didSet`
            // capture le badge recalé avec les cartes insérées.
            adjustItemCount(by: merged.filter { !existingIDs.contains($0.id) }.count)
            items.removeAll { uploadedIDs.contains($0.id) }
            items.append(contentsOf: merged)
            resortAfterMerge()
        }
        if broadcast {
            // L'écriture groupée de l'instantané est différée : la vider
            // d'abord, sinon `mergeRecentUploads` fusionnerait avec une entrée
            // antérieure à l'import au lieu de l'état qui vient d'être fusionné.
            flushPendingSnapshot()
            DirectoryListStore.shared.mergeRecentUploads(driveId: driveId, files: merged)
            publish(.uploaded(driveId: driveId, files: merged))
        }
    }

    /// Re-trie la grille selon le tri serveur courant (`orderBy` / `order`)
    /// après une insertion : l'ancien code triait toujours par nom, ce qui
    /// écrasait un tri actif par date, type ou taille. Dossiers en premier,
    /// comme partout ailleurs. Sans tri serveur (ordre d'origine), le tri
    /// alphabétique par défaut est conservé.
    private func resortAfterMerge() {
        let ascending = order != "desc"
        func dateOrder(_ lhs: Double?, _ rhs: Double?) -> Bool {
            switch (lhs, rhs) {
            case let (l?, r?): return ascending ? l < r : l > r
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): return false
            }
        }
        if case .recents = source, orderBy.isEmpty {
            // Ordre total (date puis `id`) : `sort` n'est pas stable et les
            // horodatages à la seconde créent des ex æquo lors des imports en
            // rafale. Sans tiebreak, l'instantané partagé (donc l'aperçu
            // Profil qui le relit) permute à chaque fusion.
            items.sort {
                let lhs = $0.updatedAt ?? $0.lastModifiedAt ?? $0.addedAt ?? 0
                let rhs = $1.updatedAt ?? $1.lastModifiedAt ?? $1.addedAt ?? 0
                if lhs != rhs { return lhs > rhs }
                return $0.id > $1.id
            }
            return
        }
        switch orderBy.first {
        case "updated_at":
            items.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return dateOrder($0.updatedAt ?? $0.lastModifiedAt, $1.updatedAt ?? $1.lastModifiedAt)
            }
        case "last_modified_at":
            items.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return dateOrder($0.lastModifiedAt, $1.lastModifiedAt)
            }
        case "added_at":
            items.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return dateOrder($0.addedAt, $1.addedAt)
            }
        case "size":
            items.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                let l = $0.size ?? -1
                let r = $1.size ?? -1
                if l == r { return $0.id < $1.id }
                return ascending ? l < r : l > r
            }
        case "type":
            items.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                let l = $0.fileKind.rawValue
                let r = $1.fileKind.rawValue
                if l == r {
                    return $0.name.localizedStandardCompare($1.name) == .orderedAscending
                }
                return ascending ? l < r : l > r
            }
        default:
            items.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory }
                return $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }
    }

    // MARK: - Favoris

    /// Bascule optimiste : l'étoile change immédiatement, retour arrière si l'API refuse.
    /// Dans l'onglet Favoris, la carte reste présentée pendant la requête puis
    /// n'est retirée qu'après confirmation du serveur.
    @discardableResult
    func toggleFavorite(_ file: DriveFile) async -> Bool {
        guard isCurrentSession else { return false }
        guard !favoriteMutationsInFlight.contains(file.id),
              let index = items.firstIndex(where: { $0.id == file.id }) else { return false }
        favoriteMutationsInFlight.insert(file.id)
        defer { favoriteMutationsInFlight.remove(file.id) }
        mutationErrorMessage = nil
        let oldValue = items[index].isFavorite
        let newValue = !(oldValue ?? false)
        let shouldRemove = source == .favorites && !newValue
        // Une seule révision et un seul instantané pour l'étoile posée, puis
        // pour le retrait de la carte dans l'onglet Favoris.
        withoutSnapshot {
            items[index].isFavorite = newValue
        }
        do {
            try await service.setFavorite(driveId: driveId, fileId: file.id, favorite: newValue, credentialFingerprint: credentialFingerprint)
            guard isCurrentSession else { return false }
            // Un GET a pu arriver pendant la phase optimiste. Réaffirmer la
            // valeur confirmée, même sans abonnement de vue au broadcast.
            _ = applyFavoriteChange(fileId: file.id, isFavorite: newValue)
            if shouldRemove {
                withoutSnapshot {
                    items.removeAll { $0.id == file.id }
                }
            }
            publish(
                .favorite(driveId: driveId, fileId: file.id, isFavorite: newValue)
            )
            return true
        } catch {
            guard isCurrentSession else { return false }
            if let restoredIndex = items.firstIndex(where: { $0.id == file.id }),
               items[restoredIndex].isFavorite == newValue {
                withoutSnapshot {
                    items[restoredIndex].isFavorite = oldValue
                }
            }
            mutationErrorMessage = "Impossible de modifier le favori : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
            return false
        }
    }

    // MARK: - Tags

    /// Met à jour localement les catégories (tags) d'un fichier après
    /// confirmation de l'API, pour que les pastilles des cartes suivent
    /// immédiatement (éditeur de tags et fiche détail).
    func updateCategories(for file: DriveFile, category: Category, applied: Bool) {
        guard isCurrentSession else { return }
        applyCategoryChange(fileId: file.id, category: category, applied: applied)
        // TagsEditorSheet exécute addCategory/removeCategory et n'appelle ce
        // callback qu'après succès : aucune seconde requête n'est lancée ici.
        publish(
            .category(driveId: driveId, fileId: file.id, category: category, applied: applied)
        )
    }

    /// Applique une mutation deja confirmee par une autre interface, telle que
    /// la visionneuse ou le dossier resté ouvert derrière la recherche, sans
    /// repeter l'appel API.
    @discardableResult
    func apply(_ mutation: FileGridMutation) -> Bool {
        guard isCurrentSession, mutation.driveId == driveId else { return false }
        confirmedMutationGeneration &+= 1
        return withoutSnapshot {
            switch mutation {
            case let .favorite(_, fileId, isFavorite):
                return applyFavoriteChange(fileId: fileId, isFavorite: isFavorite)
            case let .category(_, fileId, category, applied):
                return applyCategoryChange(fileId: fileId, category: category, applied: applied)
            case let .rename(_, fileId, name):
                if let index = items.firstIndex(where: { $0.id == fileId }) {
                    items[index].name = name
                }
                // Un renommage peut ajouter ou retirer un résultat de recherche ;
                // seul le serveur peut recalculer cette appartenance.
                if case .search = source { return true }
                if case let .intersection(selection) = source, !selection.query.isEmpty { return true }
                return false
            case let .color(_, fileId, color):
                if let index = items.firstIndex(where: { $0.id == fileId }) {
                    items[index].color = color
                }
                return false
            case let .removal(_, fileIds):
                adjustItemCount(by: -items.filter { fileIds.contains($0.id) }.count)
                items.removeAll { fileIds.contains($0.id) }
                return false
            case .moved:
                var updated = items
                let needsReload = mutation.applyMove(to: &updated, source: source)
                adjustItemCount(by: updated.count - items.count)
                if updated != items { items = updated }
                return needsReload
            case let .trashed(_, fileIds):
                if source.isTrash {
                    let existingIds = Set(items.map(\.id))
                    return !fileIds.isSubset(of: existingIds)
                }
                adjustItemCount(by: -items.filter { fileIds.contains($0.id) }.count)
                items.removeAll { fileIds.contains($0.id) }
                return false
            case let .restored(_, fileIds, destinationDirectoryIds):
                if source.isTrash {
                    items.removeAll { fileIds.contains($0.id) }
                    return false
                }
                if case let .directory(directoryId) = source {
                    return destinationDirectoryIds.contains(directoryId)
                }
                return true
            case let .uploaded(_, files):
                switch source {
                case .recents:
                    mergeUploaded(filterItemsIfNeeded(files), broadcast: false)
                case let .directory(directoryId):
                    // Une autre grille peut avoir confirmé cet import. Ne fusionner
                    // que les fichiers dont le parent confirme cette appartenance.
                    mergeUploaded(files.filter { $0.parentId == directoryId }, broadcast: false)
                default:
                    break
                }
                return false
            }
        }
    }

    /// Renvoie vrai uniquement si la source Favoris doit récupérer un nouvel
    /// élément absent de sa page actuelle.
    private func applyFavoriteChange(fileId: Int, isFavorite: Bool) -> Bool {
        guard let index = items.firstIndex(where: { $0.id == fileId }) else {
            return source == .favorites && isFavorite
        }
        if source == .favorites && !isFavorite {
            items.remove(at: index)
        } else {
            items[index].isFavorite = isFavorite
        }
        return false
    }

    /// Renvoie vrai si une source de tag doit récupérer un fichier qui vient
    /// d'entrer dans la catégorie mais n'est pas présent dans sa page locale.
    private func applyCategoryChange(fileId: Int, category: Category, applied: Bool) -> Bool {
        if case let .intersection(selection) = source {
            if selection.ids.contains(category.id) && !applied {
                items.removeAll { $0.id == fileId }
                return true
            }
            if let index = items.firstIndex(where: { $0.id == fileId }) {
                guard items[index].categories != nil else { return true }
                var categories = items[index].categories ?? []
                categories.removeAll { $0.categoryId == category.id }
                if applied { categories.append(FileCategory(categoryId: category.id)) }
                // The native AND result is authoritative; list metadata may be incomplete.
                items[index].categories = categories
            }
            return selection.ids.contains(category.id)
        }
        guard let index = items.firstIndex(where: { $0.id == fileId }) else {
            if case let .category(categoryId) = source {
                return categoryId == category.id && applied
            }
            return false
        }
        var current = items[index].categories ?? []
        if applied {
            if !current.contains(where: { $0.categoryId == category.id }) {
                current.append(FileCategory(categoryId: category.id))
            }
        } else {
            current.removeAll { $0.categoryId == category.id }
        }
        items[index].categories = current

        if case let .category(categoryId) = source,
           categoryId == category.id,
           !applied {
            items.remove(at: index)
        }
        return false
    }

    // MARK: - Suppression, renommage & déplacement

    func trash(_ file: DriveFile) async {
        guard isCurrentSession else { return }
        do {
            try await service.trash(driveId: driveId, fileId: file.id, credentialFingerprint: credentialFingerprint)
            guard isCurrentSession else { return }
            adjustItemCount(by: -1)
            items.removeAll { $0.id == file.id }
            publish(
                .trashed(driveId: driveId, fileIds: [file.id])
            )
        } catch {
            guard isCurrentSession else { return }
            mutationErrorMessage = "Suppression impossible : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
        }
    }

    // MARK: - Actions de masse

    /// Applique une opération API à chaque identifiant avec une concurrence
    /// bornée : les versions séquentielles faisaient attendre un aller-retour
    /// réseau complet par élément (une sélection de 50 fichiers pouvait
    /// prendre plusieurs dizaines de secondes). Renvoie les identifiants
    /// réussis et la première erreur rencontrée.
    private func performConcurrently(
        ids: Set<Int>,
        operation: @escaping @Sendable (Int) async throws -> Void
    ) async -> (succeeded: Set<Int>, firstError: Error?) {
        let credential = credentialFingerprint
        guard isCurrentSession else { return ([], CancellationError()) }
        let orderedIDs = Array(ids)
        let results = await mapBounded(orderedIDs, concurrency: 4) { id -> Result<Void, Error> in
            do {
                try Task.checkCancellation()
                guard credential == TokenStore.credentialFingerprint() else { throw CancellationError() }
                try await operation(id)
                return .success(())
            } catch {
                return .failure(error)
            }
        }

        guard isCurrentSession else { return ([], CancellationError()) }
        var succeeded: Set<Int> = []
        var firstError: Error?
        for (index, result) in results.enumerated() {
            switch result {
            case .success:
                succeeded.insert(orderedIDs[index])
            case let .failure(error):
                if firstError == nil { firstError = error }
            }
        }
        return (succeeded, firstError)
    }

    /// Message d'échec partiel identique à l'ancien comportement séquentiel.
    private func reportPartialFailure(
        total: Int,
        succeeded: Int,
        firstError: Error?,
        singular: String,
        plural: String
    ) {
        guard let firstError else { return }
        let failedCount = total - succeeded
        let detail = (firstError as? APIError)?.errorDescription ?? firstError.localizedDescription
        mutationErrorMessage = failedCount == 1
            ? String(format: singular, detail)
            : String(format: plural, failedCount, detail)
    }

    /// Applique le même état favori à toute une sélection. Les fichiers déjà
    /// dans l'état demandé ne déclenchent aucune requête. C'est l'appelant qui
    /// choisit l'état : l'action de sélection ajoute, sauf quand toute la
    /// sélection est déjà favorite (elle retire alors les favoris).
    /// Renvoie les identifiants dont le changement a été confirmé par l'API.
    @discardableResult
    func setFavorite(ids: Set<Int>, favorite: Bool) async -> Set<Int> {
        guard isCurrentSession else { return [] }
        mutationErrorMessage = nil
        let targets = Set(items.lazy
            .filter { ids.contains($0.id) && ($0.isFavorite ?? false) != favorite }
            .map(\.id))
        guard !targets.isEmpty else { return [] }

        favoriteMutationsInFlight.formUnion(targets)
        defer { favoriteMutationsInFlight.subtract(targets) }

        let service = self.service
        let driveId = self.driveId
        let credential = credentialFingerprint
        let (changedIDs, firstError) = await performConcurrently(ids: targets) { id in
            try await service.setFavorite(driveId: driveId, fileId: id, favorite: favorite,
                                           credentialFingerprint: credential)
        }
        guard isCurrentSession else { return [] }

        if !changedIDs.isEmpty {
            // Une seule révision et un seul instantané pour toute la sélection.
            withoutSnapshot {
                for id in changedIDs {
                    _ = applyFavoriteChange(fileId: id, isFavorite: favorite)
                }
            }
            for id in changedIDs {
                publish(.favorite(driveId: driveId, fileId: id, isFavorite: favorite))
            }
        }
        reportPartialFailure(
            total: targets.count,
            succeeded: changedIDs.count,
            firstError: firstError,
            singular: favorite
                ? "Un élément n’a pas pu être ajouté aux favoris : %@"
                : "Un élément n’a pas pu être retiré des favoris : %@",
            plural: favorite
                ? "%d éléments n’ont pas pu être ajoutés aux favoris : %@"
                : "%d éléments n’ont pas pu être retirés des favoris : %@"
        )
        return changedIDs
    }

    /// Corbeille une sélection entière ; les échecs partiels sont signalés
    /// dans `mutationErrorMessage` sans bloquer les autres suppressions.
    @discardableResult
    func trash(ids: Set<Int>) async -> Set<Int> {
        guard isCurrentSession else { return [] }
        mutationErrorMessage = nil
        let service = self.service
        let driveId = self.driveId
        let credential = credentialFingerprint
        let (trashedIDs, firstError) = await performConcurrently(ids: ids) { id in
            try await service.trash(driveId: driveId, fileId: id, credentialFingerprint: credential)
        }
        guard isCurrentSession else { return [] }
        adjustItemCount(by: -trashedIDs.count)
        items.removeAll { trashedIDs.contains($0.id) }
        // Les grilles ouvertes du même drive (ex. recherche au-dessus du
        // dossier) retirent les cartes confirmées sans rechargement réseau.
        if !trashedIDs.isEmpty {
            publish(.trashed(driveId: driveId, fileIds: trashedIDs))
        }
        reportPartialFailure(
            total: ids.count,
            succeeded: trashedIDs.count,
            firstError: firstError,
            singular: "Un élément n’a pas pu être supprimé : %@",
            plural: "%d éléments n’ont pas pu être supprimés : %@"
        )
        return trashedIDs
    }

    func rename(_ file: DriveFile, name: String) async {
        guard isCurrentSession else { return }
        guard let index = items.firstIndex(where: { $0.id == file.id }) else { return }
        let oldName = items[index].name
        items[index].name = name
        do {
            try await service.rename(driveId: driveId, fileId: file.id, name: name, credentialFingerprint: credentialFingerprint)
            guard isCurrentSession else { return }
            if let confirmedIndex = items.firstIndex(where: { $0.id == file.id }) {
                items[confirmedIndex].name = name
            }
            publish(
                .rename(driveId: driveId, fileId: file.id, name: name)
            )
        } catch {
            guard isCurrentSession else { return }
            if let restoredIndex = items.firstIndex(where: { $0.id == file.id }),
               items[restoredIndex].name == name {
                items[restoredIndex].name = oldName
            }
            mutationErrorMessage = "Renommage impossible : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
        }
    }

    /// Change la couleur d'un dossier : mise à jour optimiste, retour arrière
    /// si l'API refuse.
    func setColor(_ file: DriveFile, color: String) async {
        guard isCurrentSession else { return }
        guard let index = items.firstIndex(where: { $0.id == file.id }) else { return }
        let oldColor = items[index].color
        items[index].color = color
        do {
            try await service.setFolderColor(driveId: driveId, fileId: file.id, color: color, credentialFingerprint: credentialFingerprint)
            guard isCurrentSession else { return }
            if let confirmedIndex = items.firstIndex(where: { $0.id == file.id }) {
                items[confirmedIndex].color = color
            }
            publish(
                .color(driveId: driveId, fileId: file.id, color: color)
            )
        } catch {
            guard isCurrentSession else { return }
            if let restoredIndex = items.firstIndex(where: { $0.id == file.id }),
               items[restoredIndex].color == color {
                items[restoredIndex].color = oldColor
            }
            mutationErrorMessage = "Couleur impossible à modifier : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
        }
    }

    /// Déplace tous les éléments demandés. Seul le dossier quitté retire
    /// les réussites ; les listes de favoris et de tags les conservent.
    @discardableResult
    func move(ids: Set<Int>, to destinationDirectoryId: Int) async -> Set<Int> {
        guard isCurrentSession else { return [] }
        mutationErrorMessage = nil
        let service = self.service
        let driveId = self.driveId
        let credential = credentialFingerprint
        let destination = destinationDirectoryId
        let (movedIDs, firstError) = await performConcurrently(ids: ids) { id in
            try await service.move(driveId: driveId, fileId: id, destinationDirectoryId: destination, credentialFingerprint: credential)
        }
        guard isCurrentSession else { return [] }
        if !movedIDs.isEmpty {
            let mutation = FileGridMutation.moved(
                driveId: driveId, fileIds: movedIDs, destinationDirectoryId: destination
            )
            let needsReload = apply(mutation)
            publish(mutation)
            if needsReload { await reload(forceNetwork: true) }
        }
        reportPartialFailure(
            total: ids.count,
            succeeded: movedIDs.count,
            firstError: firstError,
            singular: "Un élément n’a pas pu être déplacé : %@",
            plural: "%d éléments n’ont pas pu être déplacés : %@"
        )
        return movedIDs
    }

    // MARK: - Corbeille

    /// Supprime définitivement un fichier de la corbeille.
    func permanentlyDelete(_ file: DriveFile) async {
        guard isCurrentSession else { return }
        do {
            try await service.permanentlyDelete(driveId: driveId, fileId: file.id, credentialFingerprint: credentialFingerprint)
            guard isCurrentSession else { return }
            items.removeAll { $0.id == file.id }
            publish(.removal(driveId: driveId, fileIds: [file.id]))
        } catch {
            guard isCurrentSession else { return }
            mutationErrorMessage = "Suppression définitive impossible : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
        }
    }

    /// Supprime définitivement une sélection entière ; les échecs partiels
    /// sont signalés dans `mutationErrorMessage` sans bloquer les autres
    /// suppressions. Renvoie les identifiants réellement supprimés.
    @discardableResult
    func permanentlyDelete(ids: Set<Int>) async -> Set<Int> {
        guard isCurrentSession else { return [] }
        mutationErrorMessage = nil
        let service = self.service
        let driveId = self.driveId
        let credential = credentialFingerprint
        let (deletedIds, firstError) = await performConcurrently(ids: ids) { id in
            try await service.permanentlyDelete(driveId: driveId, fileId: id, credentialFingerprint: credential)
        }
        guard isCurrentSession else { return [] }
        items.removeAll { deletedIds.contains($0.id) }
        if !deletedIds.isEmpty { publish(.removal(driveId: driveId, fileIds: deletedIds)) }
        reportPartialFailure(
            total: ids.count,
            succeeded: deletedIds.count,
            firstError: firstError,
            singular: "Un élément n’a pas pu être supprimé définitivement : %@",
            plural: "%d éléments n’ont pas pu être supprimés définitivement : %@"
        )
        return deletedIds
    }

    /// Restaure un fichier de la corbeille vers son dossier d'origine ; si ce
    /// dossier n'existe plus, retente vers la racine du drive (id 1).
    func restore(_ file: DriveFile) async -> Bool {
        guard isCurrentSession else { return false }
        do {
            let destination = try await service.restoreToOriginalOrRoot(
                driveId: driveId, fileId: file.id, originalDirectoryId: file.parentId ?? 1,
                credentialFingerprint: credentialFingerprint
            )
            guard isCurrentSession else { return false }
            items.removeAll { $0.id == file.id }
            publish(.restored(driveId: driveId, fileIds: [file.id], destinationDirectoryIds: [destination]))
            return true
        } catch {
            guard isCurrentSession else { return false }
            mutationErrorMessage = "Restauration impossible : \((error as? APIError)?.errorDescription ?? error.localizedDescription)"
            return false
        }
    }

    @discardableResult
    func restore(ids: Set<Int>) async -> Set<Int> {
        guard isCurrentSession else { return [] }
        mutationErrorMessage = nil
        let service = self.service
        let driveId = self.driveId
        let credential = credentialFingerprint
        let destinations = Dictionary(uniqueKeysWithValues: ids.map { id in
            (id, items.first(where: { $0.id == id })?.parentId ?? 1)
        })
        let results = await mapBounded(Array(ids), concurrency: 4) { id -> Result<(Int, Int), Error> in
            do {
                let destination = try await service.restoreToOriginalOrRoot(
                    driveId: driveId, fileId: id, originalDirectoryId: destinations[id] ?? 1,
                    credentialFingerprint: credential
                )
                return .success((id, destination))
            } catch { return .failure(error) }
        }
        guard isCurrentSession else { return [] }
        var restoredIDs: Set<Int> = []
        var restoredDestinations: Set<Int> = []
        var firstError: Error?
        for result in results {
            switch result {
            case let .success((id, destination)):
                restoredIDs.insert(id)
                restoredDestinations.insert(destination)
            case let .failure(error):
                if firstError == nil { firstError = error }
            }
        }
        items.removeAll { restoredIDs.contains($0.id) }
        if !restoredIDs.isEmpty {
            publish(.restored(driveId: driveId, fileIds: restoredIDs, destinationDirectoryIds: restoredDestinations))
        }
        reportPartialFailure(
            total: ids.count, succeeded: restoredIDs.count, firstError: firstError,
            singular: "Un élément n’a pas pu être restauré : %@",
            plural: "%d éléments n’ont pas pu être restaurés : %@"
        )
        return restoredIDs
    }

    // MARK: - Groupes (Actualité par jour, Média par mois)

    struct Group: Identifiable {
        let title: String
        let files: [DriveFile]
        var id: String { title }
    }

    func groups(calendar: Calendar = .current, by component: Calendar.Component, title: (Date) -> String) -> [Group] {
        var buckets: [(Date, [DriveFile])] = []
        for file in items {
            let date = Date(timeIntervalSince1970: file.updatedAt ?? file.lastModifiedAt ?? file.addedAt ?? 0)
            if let last = buckets.last, calendar.isDate(last.0, equalTo: date, toGranularity: component) {
                buckets[buckets.count - 1].1.append(file)
            } else {
                buckets.append((date, [file]))
            }
        }
        return buckets.map { Group(title: title($0.0), files: $0.1) }
    }
}
