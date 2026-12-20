import SwiftUI

/// Grille 3 colonnes réutilisable, avec pagination infinie et préchargement.
struct FileGridView: View {
    var viewModel: FileGridViewModel

    /// Groupement des sections : composant de calendrier + titre (Actualité → jour, Média → mois). nil → grille plate.
    var grouping: (component: Calendar.Component, title: (Date) -> String)?

    /// Navigation dans un dossier (onglet Fichiers uniquement).
    var onOpenDirectory: ((DriveFile) -> Void)?

    /// Ouverture d'une visionneuse (image/vidéo) avec ses voisins pour le pager.
    var onOpenFile: ((DriveFile, [DriveFile]) -> Void)?

    /// Informe l'écran parent de la liste exacte après filtres et recherche.
    /// Les actions de masse utilisent ainsi la même source que les cartes.
    var onVisibleItemsChanged: (([DriveFile]) -> Void)?

    var onResetFilters: (() -> Void)? = nil
    var onEmptyAction: (() -> Void)? = nil
    var onBackgroundTap: (() -> Void)? = nil

    /// Filtre client des éléments affichés (barre de recherche de l'Accueil).
    var searchText: String = ""
    
    /// Options de tri et de filtrage (bouton filtre de l'Accueil).
    var filters: FileFilters = .init()

    /// Décalage ajouté en haut du contenu (barre de recherche flottante) pour
    /// que la première rangée ne soit jamais masquée.
    var contentTopInset: CGFloat = 0
    /// Clearance inside the scroll content for screen-owned floating controls.
    var contentBottomInset: CGFloat = 0

    /// Pull-to-refresh, actif sur tous les écrans (Accueil, Favoris, Corbeille).
    var allowsPullToRefresh = true

    /// Mode sélection : le tap coche au lieu d'ouvrir.
    var selectionMode = false

    /// Identifiants des éléments sélectionnés (mode sélection).
    var selectedIDs: Set<Int> = []

    /// Appelé quand l'utilisateur tape une carte en mode sélection.
    var onToggleSelection: ((DriveFile) -> Void)?

    /// Demande de déplacement individuel depuis une carte.
    var onMove: ((DriveFile) -> Void)?

    /// Jeton incrémenté par l'écran parent pour ramener la grille au début.
    /// Il ne modifie ni les filtres ni les données déjà chargées.
    var scrollToTopRequest = 0

    private let mediaMetadata = MediaMetadataStore.shared
    // Les préférences ci-dessous sont lues **une seule fois par grille** puis
    // transmises aux cartes : observées par chaque vignette, elles faisaient
    // 450 abonnements sur une grille de 150 cartes, et un simple changement de
    // réglage redessinait toutes les vignettes.
    @AppStorage("prefetchThumbnails") private var prefetchThumbnails = true
    @AppStorage("prefetchVideoURLs") private var prefetchVideoURLs = true
    @AppStorage("prefetchOnWiFiOnly") private var prefetchOnWiFiOnly = true
    @AppStorage("phoneFileGridColumns") private var phoneColumns = 3
    @AppStorage("padFileGridDensity") private var padDensity = 3
    @AppStorage("homeFilePresentation") private var homePresentation = FilePresentation.grid
    @AppStorage("favoritesFilePresentation") private var favoritesPresentation = FilePresentation.grid
    @AppStorage("tagFilePresentation") private var tagPresentation = FilePresentation.grid
    @Environment(\.fileBrowserScope) private var browserScope
    @Environment(\.interfaceStyle) private var interfaceStyle
    private var fileGridColumns: Int {
        if interfaceStyle.isCloud && !iPadLayout.isPad { return 3 }
        return iPadLayout.isPad ? padDensity : min(3, max(2, phoneColumns))
    }
    private var presentation: FilePresentation {
        if !interfaceStyle.isObsidienne {
            guard iPadLayout.isPad || interfaceStyle.isCloud else { return .grid }
        }
        switch browserScope {
        case .home: return homePresentation
        case .favorites: return favoritesPresentation
        case .tag: return tagPresentation
        }
    }
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.phoneBottomChromeHeight) private var phoneBottomChromeHeight
    @Environment(\.phoneBrowserHeaderHeight) private var phoneBrowserHeaderHeight
    @Environment(\.phoneBrowserBottomInset) private var phoneBrowserBottomInset
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var containerWidth: CGFloat = 0
    @State private var containerHeight: CGFloat = 0
    // Measure the window-level layout, not the grid after the inspector has
    // taken its width: using that width would alternate inspector and sheet.
    private var usesDetailsInspector: Bool {
        iPadLayout.isPad && iPadLayout.width >= (browserScope == .tag ? 1300 : 1000)
    }
    @AppStorage("foldersFirstInTags") private var foldersFirstInTags = true
    /// Préférence globale : affiche l'étoile des favoris sur les cartes,
    /// y compris dans l'onglet Favoris où elle était autrefois masquée d'office.
    @AppStorage("showFavoriteStars") private var showFavoriteStars = true
    @AppStorage("showFileSizes") private var showFileSizes = true
    @AppStorage("defaultFolderColor") private var defaultFolderColor = "#4285F5"
    @State private var metadataRevision = 0
    @State private var prefetchTask: Task<Void, Never>?
    @State private var prefetchRequestID: UUID?
    /// Demande de préchargement la plus récente. Une rafale d'apparitions de
    /// cartes pendant le scroll ne fait que remplacer cette demande : la
    /// tâche d'accalmie unique la relit, au lieu d'être annulée et recréée
    /// (coût + allocation) à chaque carte.
    @State private var pendingPrefetch: PrefetchRequest?
    @State private var paginationTask: Task<Void, Never>?
    @State private var paginationRequestID: UUID?
    /// Vrai quand une demande de pagination a été refusée parce qu'un
    /// rechargement était en cours : elle est rejouée une seule fois à la fin
    /// de ce rechargement.
    @State private var paginationReplayPending = false
    @State private var sortReloadTask: Task<Void, Never>?
    @State private var mutationReloadTask: Task<Void, Never>?
    @State private var videoMetadataResolutionCount = 0
    /// Fiche détails demandée par une carte (une seule feuille pour toute la grille).
    @State private var detailRequest: FileRequest?
    @State private var detailsModel = FileDetailsViewModel()
    /// Éditeur de tags demandé par une carte.
    @State private var tagsRequest: FileRequest?
    /// Sélecteur de couleur demandé par une carte (dossiers).
    @State private var colorRequest: FileRequest?
    @State private var subtitleRequest: FileRequest?
    /// Confirmation de suppression demandée par une carte.
    @State private var deleteRequest: FileRequest?
    /// Alerte de renommage demandée par une carte.
    @State private var renameRequest: FileRequest?
    /// Texte de l'alerte de renommage, conservé entre l'ouverture et la validation.
    @State private var renameText = ""

    private var needsVideoMetadata: Bool {
        filters.sort == .duration || filters.orientation != nil || filters.highResolutionVideosOnly
    }

    var body: some View {
        scrollContent
            .background {
                // Translucent cards need the same underlay beneath the phone's native toolbar.
                CloudPalette.surfaceCanvas(for: interfaceStyle)
                    .ignoresSafeArea(.container, edges: iPadLayout.isPad ? [] : [.top, .bottom])
            }
            .task(id: viewModel.source) {
                await viewModel.loadIfNeeded()
            }
            // Un déclencheur de pagination avalé pendant un rechargement ne
            // se répète pas tout seul (`onAppear` déjà consommé pour ces
            // cartes) : le rejouer une fois le rechargement terminé, sinon la
            // grille reste figée sur sa première page sans erreur visible.
            // Le rejeu est conditionné à une demande réellement perdue : sinon
            // chaque rechargement (y compris celui d'une mutation) relançait
            // la page suivante dans le dos de l'utilisateur.
            .onChange(of: viewModel.isReloading) { oldValue, newValue in
                guard oldValue, !newValue, paginationReplayPending else { return }
                paginationReplayPending = false
                requestMoreFiles()
            }
            // Un changement de tri (dates, type, poids) relit le serveur avec
            // l'ordre demandé : la pagination entière respecte alors le tri,
            // et pas seulement les éléments déjà chargés. Un seul déclencheur
            // sur l'ensemble `filters` : changer le tri ET le sens en même
            // temps ne lance plus deux rechargements réseau.
            //
            // Le filtre média suit la même règle quand le serveur sait
            // l'appliquer (`types[]` sur la recherche) : « Vidéos » change
            // l'ensemble des résultats, pas seulement leur affichage. Sans ce
            // rechargement, la grille continuerait à paginer l'ancien ensemble.
            .onChange(of: filters) { oldFilters, newFilters in
                restartPaginationIfNeeded()
                guard newFilters.requiresServerReload(from: oldFilters, source: viewModel.source) else { return }
                sortReloadTask?.cancel()
                sortReloadTask = Task {
                    await viewModel.syncSort(with: newFilters)
                }
            }
            .onChange(of: effectiveSearchText) { _, _ in restartPaginationIfNeeded() }
            .onChange(of: viewModel.source) { _, _ in restartPaginationIfNeeded() }
            .onAppear {
                onVisibleItemsChanged?(visibleItems)
            }
            // La clé de mémoïsation change exactement quand la liste visible
            // peut avoir changé : comparer la clé (O(1)) remplace la
            // comparaison du tableau complet à chaque rendu.
            .onChange(of: visibleItemsKey) { _, _ in
                onVisibleItemsChanged?(visibleItems)
            }
            .task(id: emptyFilteredPageTaskKey) {
                await loadUntilFilteredResultIfNeeded()
            }
            .task(id: filterTaskKey) {
                await resolveVideoMetadata(for: viewModel.items)
            }
            .onReceive(FileGridMutationCenter.shared.mutations) { mutation in
                guard mutation.driveId == viewModel.driveId else { return }
                if viewModel.apply(mutation) {
                    scheduleMutationReload()
                }
            }
            .modifier(MetadataRevisionGate(
                needsVideoMetadata: needsVideoMetadata,
                metadata: mediaMetadata,
                onUpdate: { metadataRevision = $0 }
            ))
            .onDisappear {
                cancelPagination()
                prefetchTask?.cancel()
                prefetchTask = nil
                prefetchRequestID = nil
                pendingPrefetch = nil
                sortReloadTask?.cancel()
                sortReloadTask = nil
                mutationReloadTask?.cancel()
                mutationReloadTask = nil
            }
            .overlay(alignment: .top) {
                if let message = viewModel.mutationErrorMessage {
                    ErrorBanner(title: "Modification impossible", message: message) {
                        withAnimation(Motion.animation(.snappy(duration: 0.2))) {
                            viewModel.clearMutationError()
                        }
                    }
                    .padding(.top, 8 + (iPadLayout.isPad ? 0 : phoneBrowserHeaderHeight))
                }
            }
            .animation(Motion.animation(.snappy(duration: 0.25)), value: viewModel.mutationErrorMessage != nil)
            .modifier(FileDetailsPresentation(
                file: Binding(
                    get: { detailRequest.map { currentFile(matching: $0) } },
                    set: { detailRequest = $0.map { FileRequest(file: $0) } }
                ),
                usesInspector: usesDetailsInspector,
                driveId: viewModel.driveId,
                isTrashed: viewModel.source.isTrash,
                preparedModel: detailsModel
            ))
            .sheet(item: $tagsRequest) { request in
                TagsEditorSheet(
                    driveId: viewModel.driveId,
                    file: currentFile(matching: request),
                    onChanged: { category, applied in
                        viewModel.updateCategories(for: request.file, category: category, applied: applied)
                    }
                )
            }
            .sheet(item: $subtitleRequest) { request in
                PreparedSubtitleSheet(file: currentFile(matching: request), driveID: viewModel.driveId)
            }
            .sheet(item: $colorRequest) { request in
                FolderColorPickerSheet(
                    file: currentFile(matching: request),
                    onSetColor: { color in
                        Task { await viewModel.setColor(request.file, color: color) }
                    }
                )
            }
            .alert(
                "Supprimer",
                isPresented: deleteAlertBinding,
                presenting: deleteRequest
            ) { request in
                Button("Supprimer", role: .destructive) {
                    Task { await viewModel.trash(request.file) }
                }
                Button("Annuler", role: .cancel) {}
            } message: { request in
                Text("« \(request.file.name) » sera déplacé dans la corbeille.")
            }
            .alert(
                "Renommer",
                isPresented: renameAlertBinding,
                presenting: renameRequest
            ) { request in
                TextField("Nouveau nom", text: $renameText)
                Button("Renommer") {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        Task { await viewModel.rename(request.file, name: trimmed) }
                    }
                    renameText = ""
                }
                Button("Annuler", role: .cancel) { renameText = "" }
            } message: { request in
                Text("Ancien nom : \(request.file.name)")
            }
            // Les présentations vivaient sur les cartes : une carte dont
            // l'élément quittait la grille démontait sa feuille (suppression
            // depuis la fiche, retrait des favoris…). La grille referme donc
            // ses présentations quand leur fichier disparaît de la liste.
            .onChange(of: viewModel.itemsRevision) { _, _ in
                if isMissing(detailRequest) { detailRequest = nil }
                if isMissing(tagsRequest) { tagsRequest = nil }
                if isMissing(colorRequest) { colorRequest = nil }
                if isMissing(subtitleRequest) { subtitleRequest = nil }
                if isMissing(deleteRequest) { deleteRequest = nil }
                if isMissing(renameRequest) { renameRequest = nil }
            }
    }

    // MARK: - Présentations contextuelles

    /// Fichier ciblé par une présentation de la grille.
    private struct FileRequest: Identifiable {
        let file: DriveFile
        var id: Int { file.id }
    }

    private var deleteAlertBinding: Binding<Bool> {
        Binding(
            get: { deleteRequest != nil },
            set: { if !$0 { deleteRequest = nil } }
        )
    }

    private var renameAlertBinding: Binding<Bool> {
        Binding(
            get: { renameRequest != nil },
            set: { if !$0 { renameRequest = nil } }
        )
    }

    /// Version la plus récente du fichier présenté : une mutation confirmée
    /// pendant l'ouverture (renommage depuis la fiche…) doit se refléter dans
    /// la feuille, comme lorsque celle-ci vivait sur la carte re-rendue.
    private func currentFile(matching request: FileRequest) -> DriveFile {
        viewModel.items.first { $0.id == request.file.id } ?? request.file
    }

    private func isMissing(_ request: FileRequest?) -> Bool {
        guard let request else { return false }
        return !viewModel.items.contains { $0.id == request.file.id }
    }

    /// Ouvre la présentation demandée par une carte. Une seule occurrence de
    /// chaque feuille/alerte est montée au niveau de la grille : le view-graph
    /// ne porte plus ces modificateurs sur chacune des cartes.
    private func present(_ intent: FileCardView.Intent, for file: DriveFile) {
        switch intent {
        case .details:
            // Avoid animating the entire grid through the inspector's resize.
            // The native menu still finishes retiring its anchor first.
            var transaction = Transaction(animation: nil)
            transaction.disablesAnimations = true
            withTransaction(transaction) { detailRequest = FileRequest(file: file) }
        case .prepareSubtitles:
            subtitleRequest = FileRequest(file: file)
        case .colorPicker:
            colorRequest = FileRequest(file: file)
        case .tags:
            tagsRequest = FileRequest(file: file)
        case .rename:
            renameText = file.name
            renameRequest = FileRequest(file: file)
        case .deleteConfirm:
            deleteRequest = FileRequest(file: file)
        }
    }

    /// Une mutation peut faire entrer un élément absent dans Favoris, Tag ou
    /// Corbeille. Regrouper les publications rapprochées évite une rafale de
    /// rechargements de liste, sans jamais répéter l'API de mutation.
    private func scheduleMutationReload() {
        mutationReloadTask?.cancel()
        mutationReloadTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(120))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            await viewModel.reload(forceNetwork: true)
        }
    }

    /// Relance la résolution des métadonnées vidéo quand le contenu change :
    /// la clé repose sur la version incrémentale de la liste (coût O(1) par
    /// rendu) au lieu d'une empreinte recalculée sur toutes les vidéos à
    /// chaque rendu. La résolution déduplique elle-même (mémoire, disque,
    /// requêtes en vol) : une relance sans vidéo nouvelle ne coûte rien.
    private var filterTaskKey: String {
        guard needsVideoMetadata else { return "none" }
        return "resolve-\(viewModel.driveId)-\(viewModel.source)-\(viewModel.itemsRevision)"
    }

    @ViewBuilder
    private var scrollContent: some View {
        if allowsPullToRefresh {
            baseScroll
                .refreshable {
                    // Geste explicite de l'utilisateur : état serveur garanti.
                    await viewModel.reload(forceNetwork: true)
                }
        } else {
            baseScroll
        }
    }

    private var baseScroll: some View {
        ScrollViewReader { proxy in
            ScrollView {
                Color.clear
                    .frame(height: 0)
                    .id("file-grid-top")

                LazyVStack(alignment: .leading, spacing: 18, pinnedViews: []) {
                    content
                }
                .padding(.horizontal, gridLayout.horizontalInset(base: DS.gridMargin))
                .padding(.top, 6 + contentTopInset + (iPadLayout.isPad ? 0 : phoneBrowserHeaderHeight))
                // Reserve floating controls in the content, never by cropping the viewport.
                .padding(.bottom, DS.contentBottomInset + (iPadLayout.isPad ? 0 : phoneBottomChromeHeight + contentBottomInset + phoneBrowserBottomInset))
                // L'iPhone garde sa borne ; l'iPad adapte les colonnes à la largeur du panneau.
                .frame(maxWidth: iPadLayout.isPad ? .infinity : DS.maxContentWidth)
                .frame(maxWidth: .infinity)
                .frame(minHeight: containerHeight, alignment: .top)
                .background {
                    // This is a sibling behind the cards, not a gesture on
                    // their ancestor: opening/selecting a card stays intact.
                    Color.clear.contentShape(Rectangle())
                        .onTapGesture { onBackgroundTap?() }
                }
            }
            // Le rebond permanent permet le pull-to-refresh même quand le
            // dossier est trop court pour défiler.
            .scrollBounceBehavior(.always, axes: .vertical)
            .scrollIndicators(.hidden)
            // The floating phone header needs a soft transition beneath the native toolbar.
            .scrollEdgeEffectStyle(iPadLayout.isPad ? nil : .soft, for: .top)
            .onGeometryChange(for: CGSize.self) { $0.size } action: { size in
                containerWidth = size.width
                containerHeight = size.height
            }
            .onChange(of: scrollToTopRequest) { oldValue, newValue in
                guard oldValue != newValue else { return }
                withAnimation(Motion.animation(.snappy(duration: 0.3))) {
                    proxy.scrollTo("file-grid-top", anchor: .top)
                }
            }
        }
    }

    // MARK: - Contenu

    private var searchKeywords: [String] {
        searchText
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .map(String.init)
    }

    private var isSearching: Bool {
        !searchKeywords.isEmpty
    }

    /// Source déjà filtrée par le serveur : relancer les mots-clés en local
    /// masquerait des résultats trouvés par l'API selon des règles plus larges
    /// que `localizedStandardContains` sur le nom. La règle unique vit dans
    /// `FileSource.isServerFiltered`, partagée avec la visionneuse.
    private var effectiveSearchText: String {
        viewModel.source.isServerFiltered ? "" : searchText
    }

    /// Éléments après filtres (type, orientation, recherche) et tri.
    /// La clé de mémoïsation est purement incrémentale : sa comparaison est
    /// O(1) au lieu de relire tout le tableau à chaque rendu. Le cache lui-même
    /// appartient au vue-modèle, jamais à un `@State` de la vue.
    private var visibleItems: [DriveFile] {
        viewModel.visibleSnapshot(filters: filters, searchText: effectiveSearchText,
                                  foldersFirst: foldersFirstInTags && sourceIsCategory).items
    }

    private var visibleItemsKey: VisibleItemsKey {
        VisibleItemsKey(
            source: viewModel.source,
            driveId: viewModel.driveId,
            itemsRevision: viewModel.itemsRevision,
            filters: filters,
            searchText: effectiveSearchText,
            metadataRevision: metadataRevision,
            foldersFirst: foldersFirstInTags && sourceIsCategory
        )
    }

    /// Vrai quand la grille affiche le contenu d'un tag (source `.category`).
    private var sourceIsCategory: Bool {
        if case .category = viewModel.source { return true }
        if case .intersection = viewModel.source { return true }
        return false
    }

    /// Message quand aucun élément ne correspond aux filtres ou à la recherche.
    private var noResultsMessage: String {
        if isSearching {
            return "Aucun fichier ne correspond à « \(searchText.trimmingCharacters(in: .whitespacesAndNewlines)) »."
        }
        return "Aucun fichier ne correspond aux filtres sélectionnés."
    }

    @ViewBuilder
    private var content: some View {
        if viewModel.isInitialLoading {
            if case .directory = viewModel.source {
                EmptyView()
            } else {
                skeleton
            }
        } else if let message = viewModel.errorMessage, viewModel.items.isEmpty {
            errorState(message)
        } else if viewModel.items.isEmpty && (viewModel.hasMore || viewModel.isLoadingMore) {
            filteredEmptyState
        } else if viewModel.items.isEmpty {
            emptyState
        } else if visibleItems.isEmpty {
            filteredEmptyState
        } else if let grouping, !isSearching && !filters.isActive {
            ForEach(viewModel.groups(by: grouping.component, title: grouping.title)) { group in
                SectionHeader(title: group.title)
                grid(for: group.files)
            }
            footer
        } else {
            grid(for: visibleItems)
            footer
        }
    }

    @ViewBuilder
    private var filteredEmptyState: some View {
        if videoMetadataResolutionCount > 0 {
            VStack(spacing: 10) {
                ProgressView()
                Text("Analyse des vidéos…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        } else if viewModel.isLoadingMore {
            VStack(spacing: 10) {
                ProgressView()
                Text("Recherche dans les pages suivantes…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 60)
        } else if let message = viewModel.errorMessage, viewModel.hasMore {
            ContentUnavailableView {
                Label("Chargement interrompu", systemImage: "wifi.exclamationmark")
            } description: {
                Text(message)
            } actions: {
                Button("Réessayer") {
                    requestMoreFiles()
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(.top, 60)
        } else if viewModel.hasMore {
            ProgressView("Recherche dans les pages suivantes…")
                .frame(maxWidth: .infinity).padding(.top, 40)
        } else {
            ContentUnavailableView {
                Label("Aucun résultat", systemImage: "line.3.horizontal.decrease.circle")
            } description: {
                Text(noResultsMessage)
            } actions: {
                if let onResetFilters {
                    Button("Effacer la recherche et les filtres", action: onResetFilters)
                }
            }
            .padding(.top, 60)
        }
    }

    /// Une page peut ne contenir que des éléments masqués par le filtre. Sans
    /// carte visible, aucun `onAppear` ne peut déclencher la pagination. Cette
    /// boucle avance donc jusqu'au premier résultat, avec une protection contre
    /// une API qui renverrait la même page.
    private func loadUntilFilteredResultIfNeeded() async {
        guard !viewModel.isInitialLoading,
              visibleItems.isEmpty
        else { return }

        // Les filtres dependant des metadonnees doivent d'abord analyser la
        // page presente. Sans cette attente, chaque video encore inconnue etait
        // consideree comme masquee et declenchait une pagination prematuree.
        await resolveVideoMetadata(for: viewModel.items)
        guard !Task.isCancelled,
              visibleItems.isEmpty
        else { return }

        var previousItemCount = viewModel.items.count
        var previousRevision = viewModel.itemsRevision
        while !Task.isCancelled,
              !viewModel.isReloading, !viewModel.isLoadingMore,
              visibleItems.isEmpty,
              viewModel.hasMore,
              viewModel.errorMessage == nil {
            await loadMoreAfterMetadataResolution()
            guard !Task.isCancelled, viewModel.errorMessage == nil else { return }
            let newItemCount = viewModel.items.count
            guard newItemCount > previousItemCount || (viewModel.hasMore && viewModel.itemsRevision != previousRevision) else { return }
            previousRevision = viewModel.itemsRevision
            if needsVideoMetadata {
                await resolveVideoMetadata(for: Array(viewModel.items.dropFirst(previousItemCount)))
                guard !Task.isCancelled else { return }
            }
            previousItemCount = newItemCount
        }
    }

    private func resolveVideoMetadata(for items: [DriveFile]) async {
        guard needsVideoMetadata, !items.isEmpty else { return }
        videoMetadataResolutionCount += 1
        defer { videoMetadataResolutionCount -= 1 }
        if filters.orientation != nil, filters.sort != .duration, !filters.highResolutionVideosOnly {
            await mediaMetadata.resolveOrientations(driveId: viewModel.driveId, items: items)
        } else {
            await mediaMetadata.resolveAll(driveId: viewModel.driveId, items: items)
        }
    }

    private func cancelPagination() {
        paginationTask?.cancel()
        paginationTask = nil
        paginationRequestID = nil
        paginationReplayPending = false
    }

    private func restartPaginationIfNeeded() {
        let previous = paginationTask
        let wasRequested = previous != nil || paginationReplayPending
        cancelPagination()
        // The same cards may stay mounted after a filter change: preserve their paging demand.
        if wasRequested { requestMoreFiles(after: previous) }
    }

    private func requestMoreFiles(after previous: Task<Void, Never>? = nil) {
        guard paginationTask == nil else { return }
        // Un rechargement en cours fait sortir `loadMoreIfNeeded` sans rien
        // charger : la demande serait perdue, on la mémorise pour la rejouer
        // une fois le rechargement terminé.
        if viewModel.isReloading {
            paginationReplayPending = true
            return
        }
        paginationReplayPending = false
        let requestID = UUID()
        paginationRequestID = requestID
        paginationTask = Task {
            defer {
                if paginationRequestID == requestID {
                    paginationTask = nil
                    paginationRequestID = nil
                }
            }
            // Let the cancelled request release its loading flag before replaying it.
            await previous?.value
            guard !Task.isCancelled else { return }
            if viewModel.isReloading {
                paginationReplayPending = true
                return
            }
            await loadMoreAfterMetadataResolution()
        }
    }

    private func loadMoreAfterMetadataResolution() async {
        await resolveVideoMetadata(for: viewModel.items)
        guard !Task.isCancelled else { return }
        let visibleIDs = Set(visibleItems.map(\.id))
        repeat {
            let previousRevision = viewModel.itemsRevision
            let previousCount = viewModel.items.count
            await viewModel.loadMoreIfNeeded()
            guard !Task.isCancelled, viewModel.itemsRevision != previousRevision,
                  viewModel.errorMessage == nil else { return }
            await resolveVideoMetadata(for: Array(viewModel.items.dropFirst(previousCount)))
            guard !Task.isCancelled else { return }
            // Older matches stay mounted: a wholly hidden page cannot trigger another onAppear.
            if visibleItems.contains(where: { !visibleIDs.contains($0.id) }) { return }
        } while viewModel.hasMore && !viewModel.isReloading && !viewModel.isLoadingMore
    }

    struct EmptyFilteredPageTaskKey: Hashable {
        /// Version incrémentale du contenu : toute mutation de la liste
        /// change la clé, sans recalculer une empreinte O(n) à chaque rendu.
        let source: FileSource
        let itemsRevision: Int
        let filters: FileFilters
        let searchText: String
        let hasMore: Bool
        let isReloading: Bool
    }

    var emptyFilteredPageTaskKey: EmptyFilteredPageTaskKey {
        EmptyFilteredPageTaskKey(
            source: viewModel.source,
            itemsRevision: viewModel.itemsRevision,
            filters: filters,
            searchText: effectiveSearchText,
            hasMore: viewModel.hasMore,
            isReloading: viewModel.isReloading
        )
    }

    private func grid(for files: [DriveFile]) -> some View {
        let rowSpacing: CGFloat = interfaceStyle.isCloud
            ? (presentation == .list ? 0 : 10)
            : (interfaceStyle.isObsidienne && presentation == .list ? 6 : DS.gridSpacing)
        return LazyVGrid(columns: presentation == .list ? [GridItem(.flexible())] : columns, spacing: rowSpacing) {
            ForEach(Array(files.enumerated()), id: \.element.id) { index, file in
                cell(file, index: index, siblings: files)
            }
        }
        .animation(Motion.animation(.spring(response: 0.32, dampingFraction: 0.84)), value: presentation)
        .animation(Motion.animation(.snappy(duration: 0.24)), value: visibleItemsKey)
    }

    private var gridLayout: IPadLayout {
        IPadLayout(isPad: iPadLayout.isPad,
                   width: containerWidth > 0 ? containerWidth : iPadLayout.width,
                   largeText: dynamicTypeSize.isAccessibilitySize)
    }

    private var columns: [GridItem] {
        let spacing: CGFloat = interfaceStyle.isCloud ? 10 : DS.gridSpacing
        return Array(
            repeating: GridItem(.flexible(), spacing: spacing),
            count: gridLayout.fileColumns(preferred: fileGridColumns, margin: DS.gridMargin, spacing: spacing)
        )
    }

    @ViewBuilder
    private var footer: some View {
        if viewModel.isLoadingMore {
            HStack(spacing: 8) {
                ProgressView()
                Text("Chargement…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
        } else if viewModel.errorMessage != nil, !viewModel.items.isEmpty {
            retryRow
        }
    }

    private var retryRow: some View {
        Button {
            requestMoreFiles()
        } label: {
            Label("Réessayer", systemImage: "arrow.clockwise")
                .font(.footnote)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    // MARK: - Cellule

    private func cell(_ file: DriveFile, index: Int, siblings: [DriveFile]) -> some View {
        FileCardView(
            file: file,
            driveId: viewModel.driveId,
            categoriesById: viewModel.categoriesById,
            enabled: selectionMode || !file.isDirectory || onOpenDirectory != nil,
            selectionMode: selectionMode,
            isTrashed: viewModel.source.isTrash,
            isSelected: selectedIDs.contains(file.id),
            showsFavoriteBadge: showFavoriteStars,
            showFileSizes: showFileSizes,
            defaultFolderColor: defaultFolderColor,
            presentation: presentation,
            showsListMetadata: containerWidth >= 700 && !dynamicTypeSize.isAccessibilitySize,
            onToggleSelection: onToggleSelection == nil ? nil : { onToggleSelection?(file) },
            onToggleFavorite: {
                Task { await viewModel.toggleFavorite(file) }
            },
            onMove: onMove == nil ? nil : {
                onMove?(file)
            },
            onPresent: { intent in
                present(intent, for: file)
            },
            onPrepareDetails: {
                Task {
                    await detailsModel.loadIfNeeded(file: file, driveId: viewModel.driveId,
                                                   isTrashed: viewModel.source.isTrash)
                }
            },
            action: {
                if selectionMode {
                    onToggleSelection?(file)
                } else if file.isDirectory {
                    onOpenDirectory?(file)
                } else {
                    onOpenFile?(file, siblings)
                }
            }
        )
        .onAppear {
            appeared(file: file, index: index, in: siblings)
        }
    }

    /// Apparition d'une carte : pagination immédiate, puis préchargement d'une
    /// seule rangée après une courte accalmie. Les apparitions d'une rafale
    /// de scroll remplacent la demande en attente ; la tâche unique repart
    /// pour un nouveau délai avec la demande la plus récente, si bien que le
    /// travail prévu pour les cartes déjà dépassées n'est plus exécuté.
    private func appeared(file: DriveFile, index: Int, in siblings: [DriveFile]) {
        if index >= siblings.count - 6 {
            requestMoreFiles()
        }

        let lookahead = presentation == .list ? 3 : max(3, columns.count)
        let ahead = siblings.dropFirst(index + 1).prefix(lookahead)
        if prefetchThumbnails || prefetchVideoURLs,
           !prefetchOnWiFiOnly || NetworkMonitor.shared.allowsBackgroundPrefetch {
            pendingPrefetch = PrefetchRequest(
                driveId: viewModel.driveId,
                isTrashed: viewModel.source.isTrash,
                thumbnailIds: prefetchThumbnails
                    ? ahead.filter { $0.fileKind.supportsThumbnail && !$0.serverReportsNoThumbnail }.map(\.id) : [],
                videoIds: viewModel.source.isTrash
                    ? [] : Array(ahead.lazy.filter(\.isVideo).prefix(2).map(\.id))
            )
        } else {
            pendingPrefetch = nil
        }
        guard pendingPrefetch != nil else { return }
        guard prefetchTask == nil else { return }

        let requestID = UUID()
        prefetchRequestID = requestID
        prefetchTask = Task {
            defer {
                if prefetchRequestID == requestID {
                    prefetchTask = nil
                    prefetchRequestID = nil
                }
            }
            while !Task.isCancelled, pendingPrefetch != nil {
                do {
                    try await Task.sleep(for: .milliseconds(180))
                } catch {
                    break
                }
                guard !Task.isCancelled,
                      !prefetchOnWiFiOnly || NetworkMonitor.shared.allowsBackgroundPrefetch,
                      let request = pendingPrefetch else { break }
                pendingPrefetch = nil
                if prefetchThumbnails, !request.thumbnailIds.isEmpty {
                    await ThumbnailProvider.shared.prefetch(
                        driveId: request.driveId,
                        fileIds: request.thumbnailIds,
                        isTrashed: request.isTrashed
                    )
                }
                guard !Task.isCancelled else { break }
                if prefetchVideoURLs, !request.videoIds.isEmpty {
                    await VideoAssetCache.shared.prefetch(
                        driveId: request.driveId,
                        fileIds: request.videoIds
                    )
                }
            }
        }
    }

    /// Demande de préchargement issue des cartes qui viennent d'apparaître.
    private struct PrefetchRequest {
        let driveId: Int
        let isTrashed: Bool
        let thumbnailIds: [Int]
        let videoIds: [Int]
    }

    // MARK: - États

    private var skeleton: some View {
        LazyVGrid(columns: columns, spacing: DS.gridSpacing) {
            ForEach(0..<(columns.count * 3), id: \.self) { _ in
                // Le squelette reprend la hauteur finale d'une carte (vignette
                // carrée + deux lignes de texte) : le contenu ne se décale plus
                // quand les données remplacent le chargement.
                VStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous)
                        .fill(.quaternary.opacity(0.4))
                        .aspectRatio(1, contentMode: .fit)
                    Text("Chargement")
                        .font(.footnote)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2, reservesSpace: true)
                        .frame(maxWidth: .infinity)
                    RoundedRectangle(cornerRadius: DS.smallRadius, style: .continuous)
                        .fill(.quaternary.opacity(0.25))
                        .frame(width: 34, height: 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .redacted(reason: .placeholder)
        .skeletonPulse()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chargement des fichiers")
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label(emptyTitle, systemImage: emptySymbol)
        } description: {
            Text(emptyMessage)
        } actions: {
            if let onEmptyAction, case .directory = viewModel.source {
                Button("Importer des fichiers", action: onEmptyAction)
                    .buttonStyle(.borderedProminent)
            }
            if let onResetFilters, isSearching || filters.isActive {
                Button("Effacer la recherche et les filtres", action: onResetFilters)
            }
        }
    }

    private var emptyMessage: String {
        switch viewModel.source {
        case .directory: return "Importez des fichiers ou créez un dossier avec le bouton Ajouter."
        case .favorites: return "Ajoutez un fichier aux favoris depuis son menu ou sa fiche de détails."
        case .category, .intersection: return "Les éléments doivent porter tous les tags choisis."
        case .search: return "Essayez un autre nom ou élargissez la portée de la recherche."
        case .recents: return "Vos prochains imports apparaîtront ici."
        case .trash: return "Les fichiers supprimés apparaîtront ici."
        case .trashDirectory: return "Ce dossier supprimé ne contient aucun élément."
        }
    }

    private func errorState(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Impossible de charger", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Réessayer") {
                Task { await viewModel.reload(forceNetwork: true) }
            }
            .buttonStyle(.borderedProminent)
        }
    }

    private var emptySymbol: String {
        switch viewModel.source {
        case .directory: return "folder"
        case .favorites: return "star"
        case .recents: return "clock"
        case .category, .intersection: return "tag"
        case .trash, .trashDirectory: return "trash"
        case .search: return "magnifyingglass"
        }
    }

    private var emptyTitle: String {
        switch viewModel.source {
        case .directory: return "Dossier vide"
        case .favorites: return "Aucun favori"
        case .recents: return "Aucun import récent"
        case .category, .intersection: return "Aucun élément avec ces tags"
        case .trash: return "Corbeille vide"
        case .trashDirectory: return "Dossier vide"
        case .search: return "Aucun résultat"
        }
    }
}

/// A single owner for the current detail target in either presentation.
/// Inspector content has its own header, without nesting a NavigationStack
/// inside the browser's navigation column.
struct FileDetailsPresentation: ViewModifier {
    @Binding var file: DriveFile?
    let usesInspector: Bool
    let driveId: Int
    var isTrashed = false
    var preparedModel: FileDetailsViewModel?

    func body(content: Content) -> some View {
        content
            .inspector(isPresented: Binding(
                get: { usesInspector && file != nil },
                set: { if !$0 && usesInspector { file = nil } }
            )) {
                if let file {
                    FileDetailSheet(file: file, driveId: driveId, isTrashed: isTrashed,
                                    inInspector: true, close: { self.file = nil }, preparedModel: preparedModel)
                        .id(file.id)
                        .inspectorColumnWidth(min: 300, ideal: 340, max: 360)
                }
            }
            .sheet(item: Binding(
                get: { usesInspector ? nil : file },
                set: { if !usesInspector { file = $0 } }
            )) { file in
                FileDetailSheet(file: file, driveId: driveId, isTrashed: isTrashed, preparedModel: preparedModel)
            }
    }
}

/// N'observe la révision du store global de métadonnées que si les filtres
/// courants en dépendent. Sans ce garde structurel, la lecture de
/// `mediaMetadata.revision` dans le corps de la grille abonnait **toutes**
/// les grilles montées au store global : chaque lot de métadonnées résolu
/// n'importe où dans l'app (pager, favoris, corbeille…) provoquait un
/// re-rendu de chaque grille, y compris en plein défilement.
private struct MetadataRevisionGate: ViewModifier {
    let needsVideoMetadata: Bool
    let metadata: MediaMetadataStore
    let onUpdate: (Int) -> Void

    func body(content: Content) -> some View {
        if needsVideoMetadata {
            content.onChange(of: metadata.revision) { _, newRevision in
                onUpdate(newRevision)
            }
        } else {
            content
        }
    }
}

/// Clé de mémoïsation du résultat des filtres/tri de la grille : la version
/// incrémentale du contenu (itemsRevision) remplace la comparaison du
/// tableau complet — tant que les données, les filtres, la recherche et la
/// révision des métadonnées vidéo n'ont pas changé, la liste visible n'est
/// pas recalculée à chaque rendu. La source et le drive protègent du
/// remplacement du vue-modèle (recherche ↔ dossier) dans la même vue.
///
/// Le type est interne (et non `fileprivate`) parce que le cache vit
/// désormais dans `FileGridViewModel`, qui le mute.
struct VisibleItemsKey: Hashable {
    let source: FileSource
    let driveId: Int
    let itemsRevision: Int
    let filters: FileFilters
    let searchText: String
    let metadataRevision: Int
    let foldersFirst: Bool
}

struct VisibleFileSnapshot {
    let key: VisibleItemsKey
    let items: [DriveFile]
}

/// Mémoïse le résultat des filtres/tri de la grille.
///
/// Ce cache était un `@State` de la vue, muté depuis `visibleItems` — donc
/// **pendant l'évaluation du `body`**. SwiftUI signale ce genre d'écriture
/// comme un comportement défini de façon indéterminée : avertissements en
/// console, redessins en boucle, gel bref lors d'un gros changement. Il est
/// donc détenu par `FileGridViewModel`, le composant qui possède déjà les
/// données de la grille, et rien n'est écrit pendant le rendu.
@MainActor
struct VisibleItemsCache {
    private var cachedKey: VisibleItemsKey?
    private var cachedResult: [DriveFile] = []

    /// Mémoïse la passe filtres + tri + repli « dossiers d'abord ». Ce
    /// repli vivait dans la vue (refait O(n) à chaque évaluation du
    /// corps) ; il ne dépend que de la clé, il est donc calculé une
    /// seule fois ici, au même titre que les filtres.
    mutating func visibleItems(
        key: VisibleItemsKey,
        items: [DriveFile],
        mediaMetadata: MediaMetadataStore
    ) -> [DriveFile] {
        if key == cachedKey {
            return cachedResult
        }
        cachedKey = key
        var result = key.filters.visible(
            items,
            searchText: key.searchText,
            metadata: mediaMetadata.snapshot(driveId: key.driveId, items: items),
            source: key.source
        )
        if key.foldersFirst {
            result = result.filter(\.isDirectory) + result.filter { !$0.isDirectory }
        }
        cachedResult = result
        return result
    }
}
