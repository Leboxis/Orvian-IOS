import SwiftUI

struct FavoritesView: View {
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.layoutMode) private var layoutMode
    @Environment(\.fileBrowserScope) private var browserScope
    @AppStorage("homeFilePresentation") private var homePresentation = FilePresentation.grid
    @AppStorage("favoritesFilePresentation") private var favoritesPresentation = FilePresentation.grid
    @AppStorage("tagFilePresentation") private var tagPresentation = FilePresentation.grid
    @State private var filterRequest = 0
    @Environment(\.isActiveTab) private var isActiveTab
    @State private var bottomControlsHeight: CGFloat = 0
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var mutationCredentialFingerprint = TokenStore.credentialFingerprint()
    @State private var viewModel: FileGridViewModel
    @State private var filters: FileFilters
    private let router: ViewerRouter
    @Binding var path: [DriveFile]
    let scrollToTopRequest: Int
    private let title: String
    private let ownsNavigation: Bool
    private let onOpenFolder: ((DriveFile) -> Void)?
    @AppStorage("foldersFirstInTags") private var foldersFirstInTags = true

    @State private var searchText = ""
    @State private var searchDismissed = false
    @State private var searchRevealed = false
    @FocusState private var searchFocused: Bool
    @AppStorage("alwaysShowSearch") private var alwaysShowSearch = false

    @State private var selectionMode = false
    @State private var selectedIDs: Set<Int> = []
    @State private var pendingMove: MoveRequest?
    @State private var pendingTags: TagRequest?
    @State private var moveBusy = false
    @State private var deleteBusy = false
    @State private var favoriteBusy = false
    @State private var showDeleteConfirm = false
    /// Temporisation de la saisie quand la source est un croisement de tags.
    @State private var intersectionSearchTask: Task<Void, Never>?

    init(
        driveId: Int,
        router: ViewerRouter,
        path: Binding<[DriveFile]>,
        scrollToTopRequest: Int = 0,
        source: FileSource = .favorites,
        title: String = "Favoris",
        ownsNavigation: Bool = true,
        onOpenFolder: ((DriveFile) -> Void)? = nil
    ) {
        self.router = router
        self._path = path
        self.scrollToTopRequest = scrollToTopRequest
        self.title = title
        self.ownsNavigation = ownsNavigation
        self.onOpenFolder = onOpenFolder
        let model = FileGridViewModel(source: source, driveId: driveId)
        let restored = FileFiltersStore.load(scope: FavoritesView.scope(for: source))
        // Le tri restauré doit être connu du vue-modèle avant le premier
        // chargement, sinon le serveur renvoie l'ordre d'origine alors que le
        // menu affiche déjà le tri mémorisé.
        model.applySort(restored)
        _filters = State(initialValue: restored)
        _viewModel = State(initialValue: model)
    }

    /// Les fichiers d'un tag utilisent le même réglage que l'onglet Tags.
    private static func scope(for source: FileSource) -> FileBrowserScope {
        switch source {
        case .category, .intersection: return .tag
        default: return .favorites
        }
    }

    private var filtersScope: FileBrowserScope { Self.scope(for: viewModel.source) }

    private struct MoveRequest: Identifiable {
        let id = UUID()
        let files: [DriveFile]
    }

    private struct TagRequest: Identifiable {
        let id = UUID()
        let files: [DriveFile]
    }

    private var isSearching: Bool {
        !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var searchBarVisible: Bool {
        isSearching || (!searchDismissed && (alwaysShowSearch || searchFocused || searchRevealed))
    }

    private var visibleSelectionItems: [DriveFile] {
        let isTag: Bool
        switch viewModel.source { case .category, .intersection: isTag = true; default: isTag = false }
        return viewModel.visibleSnapshot(filters: filters, searchText: searchText, foldersFirst: isTag && foldersFirstInTags).items
    }

    private var visibleSelectionIDs: Set<Int> {
        Set(visibleSelectionItems.map(\.id))
    }

    private var actionableSelectedIDs: Set<Int> {
        selectedIDs.intersection(visibleSelectionIDs)
    }

    private var actionableSelectionItems: [DriveFile] {
        visibleSelectionItems.filter { selectedIDs.contains($0.id) }
    }

    /// Toute la sélection est déjà favorite : l'action de sélection inverse
    /// alors son sens et retire les favoris au lieu d'en ajouter.
    private var actionableSelectionAllFavorites: Bool {
        let items = actionableSelectionItems
        return !items.isEmpty && items.allSatisfy { $0.isFavorite == true }
    }

    private var allSelected: Bool {
        !visibleSelectionIDs.isEmpty && selectedIDs.isSuperset(of: visibleSelectionIDs)
    }

    private var selectionTitle: String {
        let count = actionableSelectedIDs.count
        guard count > 0 else { return "Sélection" }
        return "\(count) sélectionné\(count > 1 ? "s" : "")"
    }

    private var reportedVisibleItemCount: Int? {
        visibleSelectionItems.count
    }

    private var displayedItemCount: Int? {
        guard viewModel.itemsRevision > 0, !viewModel.isInitialLoading else { return nil }
        if isSearching || hasCountFiltering {
            return reportedVisibleItemCount
        }
        return viewModel.totalItemCount ?? reportedVisibleItemCount ?? viewModel.items.count
    }

    private var itemCountText: String {
        guard let count = displayedItemCount else {
            return hasCountFiltering || isSearching ? "Filtrage…" : "Chargement…"
        }
        let plural = count > 1
        if viewModel.hasMore && viewModel.totalItemCount == nil {
            return "\(count) éléments chargés"
        }
        if isSearching {
            return "\(count) résultat\(plural ? "s" : "")"
        }
        if usesVisibleItemCount {
            return "\(count) élément\(plural ? "s" : "") visible\(plural ? "s" : "")"
        }
        return "\(count) élément\(plural ? "s" : "")"
    }

    private var usesVisibleItemCount: Bool {
        isSearching || hasCountFiltering
    }

    private var hasCountFiltering: Bool {
        filters.orientation != nil
            || filters.highResolutionVideosOnly
            || filters.media != .all
            || filters.filesOnly
    }

    private var playableFiles: [DriveFile] {
        // Le rapport est invalidé dès que la recherche ou les filtres changent.
        visibleSelectionItems.filter { !$0.isDirectory }
    }



    var body: some View {
        Group {
            if ownsNavigation {
                NavigationStack(path: $path) {
                    browser.navigationDestination(for: DriveFile.self) { folderDestination($0) }
                }
                .transaction { $0.disablesAnimations = true }
            } else { browser }
        }
    }

    private var browser: some View {
            FileGridView(
                viewModel: viewModel,
                onOpenDirectory: { folder in
                    searchFocused = false
                    if let onOpenFolder {
                        onOpenFolder(folder)
                    } else {
                        Motion.withoutNavigationAnimation { path.append(folder) }
                    }
                },
                onOpenFile: { file, siblings in
                    searchFocused = false
                    router.open(
                        file,
                        siblings: siblings,
                        filters: filters,
                        searchText: searchText,
                        viewModel: viewModel
                    )
                },
                onResetFilters: { searchText = ""; filters = FileFilters() },
                onBackgroundTap: searchBarVisible ? dismissSearch : nil,
                searchText: searchText,
                filters: filters,
                contentBottomInset: bottomControlsHeight,
                allowsPullToRefresh: true,
                selectionMode: selectionMode,
                selectedIDs: selectedIDs,
                onToggleSelection: { toggleSelection($0) },
                onMove: { prepareMove(files: [$0]) },
                scrollToTopRequest: scrollToTopRequest
            )
            .id(viewModel.source)
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(FileBrowserHeader(isVisible: !selectionMode, searchPresented: !selectionMode && searchBarVisible, search: { searchBar }) {
                if !selectionMode {
                    HStack(spacing: 6) {
                        if iPadLayout.isPad {
                            Text(title).lineLimit(1).truncationMode(.middle)
                                .font(.caption.weight(.medium))
                        }
                        itemCountLabel
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 16)
                }
            })
            .toolbar {
                if selectionMode {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            endSelection()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.callout.weight(.medium))
                        }
                        .accessibilityLabel("Annuler la sélection")
                    }

                    ToolbarItem(placement: .principal) {
                        Text(selectionTitle)
                            .font(.headline)
                            .lineLimit(1)
                    }

                    if iPadLayout.isPad {
                        ToolbarItemGroup(placement: .topBarTrailing) {
                            SelectionActionLayout {
                                Button {
                                    toggleAll()
                                } label: {
                                    Label(allSelected ? "Tout désélectionner" : "Sélectionner les fichiers affichés", systemImage: "checkmark.circle")
                                }
                                .accessibilityLabel(allSelected ? "Tout désélectionner" : "Sélectionner les fichiers affichés")

                                Button {
                                    prepareTagSheet()
                                } label: {
                                    Label("Appliquer des tags", systemImage: "tag")
                                }
                                .disabled(actionableSelectedIDs.isEmpty)
                                .accessibilityLabel("Mettre des tags")

                                Button {
                                    prepareSelectedMove()
                                } label: {
                                    Label("Déplacer", systemImage: "folder")
                                }
                                .disabled(actionableSelectedIDs.isEmpty || moveBusy)
                                .accessibilityLabel("Déplacer")

                                Button(role: .destructive) {
                                    showDeleteConfirm = true
                                } label: {
                                    Label("Supprimer", systemImage: "trash")
                                }
                                .disabled(actionableSelectedIDs.isEmpty || deleteBusy)
                                .accessibilityLabel("Supprimer")
                            }
                        }
                    } else {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button(allSelected ? "Aucun" : "Tout") {
                                toggleAll()
                            }
                            .accessibilityLabel(allSelected ? "Tout désélectionner" : "Sélectionner les fichiers affichés")
                        }
                        ToolbarItem(placement: .bottomBar) {
                            BrowserSelectionBottomActions(
                                allFavorites: actionableSelectionAllFavorites,
                                disabled: actionableSelectedIDs.isEmpty || favoriteBusy,
                                moveDisabled: actionableSelectedIDs.isEmpty || moveBusy,
                                deleteDisabled: actionableSelectedIDs.isEmpty || deleteBusy,
                                onToggleFavorite: { Task { await toggleSelectedFavorites() } },
                                onTag: prepareTagSheet,
                                onMove: prepareSelectedMove,
                                onDelete: { showDeleteConfirm = true }
                            )
                        }
                    }
                } else {
                    if iPadLayout.isPad {
                        ToolbarItemGroup(placement: .topBarLeading) {
                            FilterMenu(filters: $filters, openRequest: filterRequest)
                                .accessibilityIdentifier("browser.filter")
                            FilePresentationToggle()
                            searchToggleButton
                                .accessibilityIdentifier("browser.search")
                        }
                    } else {
                        ToolbarItem(placement: .principal) {
                            Text(title).font(.headline).lineLimit(1)
                        }
                    }

                    BrowserToolbar(canOpenRandom: !playableFiles.isEmpty,
                        canSelect: !visibleSelectionItems.isEmpty && !moveBusy,
                        onRandom: openRandomFile,
                        onSelect: startSelection,
                        onOpenFilters: { filterRequest += 1 },
                        onTogglePresentation: togglePresentation,
                        presentationLabel: currentPresentation == .grid ? "Afficher en liste" : "Afficher en grille",
                        presentationSymbol: currentPresentation == .grid ? "list.bullet" : "square.grid.2x2",
                        onToggleSearch: revealOrDismissSearch
                    )
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if iPadLayout.isPad && (moveBusy || deleteBusy || favoriteBusy) {
                    busyIndicator
                }
            }
            .overlay(alignment: .bottom) {
                if !iPadLayout.isPad {
                    VStack(spacing: 0) {
                        if moveBusy || deleteBusy || favoriteBusy {
                            busyIndicator
                        }
                        if !selectionMode {
                            if layoutMode == .files {
                                FilterMenu(filters: $filters, openRequest: filterRequest)
                                    .frame(width: 0, height: 0)
                                    .opacity(0)
                                    .allowsHitTesting(false)
                                    .accessibilityHidden(true)
                            } else {
                                BrowserBottomControls(
                                    layoutMode: layoutMode,
                                    canOpenRandom: !playableFiles.isEmpty,
                                    showsSearch: !searchBarVisible,
                                    showsAdd: false,
                                    onSearch: revealOrDismissSearch,
                                    onRandom: openRandomFile,
                                    filterControl: {
                                        FilterMenu(filters: $filters, openRequest: filterRequest)
                                            .accessibilityIdentifier("browser.filter")
                                    },
                                    addControl: { EmptyView() }
                                )
                            }
                        }
                    }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        bottomControlsHeight = $0
                    }
                }
            }
            .background {
                BrowserKeyboardCommands(isEditingText: searchFocused, canSelect: !visibleSelectionItems.isEmpty,
                    search: { searchDismissed = false; searchRevealed = true; searchFocused = true },
                    cancel: { if selectionMode { endSelection() }; searchFocused = false; searchRevealed = false },
                    selectAll: { if !selectionMode { startSelection() }; selectedIDs = visibleSelectionIDs })
            }
            .sheet(item: $pendingMove) { request in
                MoveDestinationPicker(
                    driveId: viewModel.driveId,
                    itemCount: request.files.count,
                    excludedDirectoryIDs: Set(request.files.filter(\.isDirectory).map(\.id)),
                    unavailableDestinationIDs: unavailableDestinationIDs(for: request.files),
                    files: request.files, initialDirectory: nil,
                    onSelect: { destination in
                        pendingMove = nil
                        Task { await move(request.files, to: destination) }
                    }
                )
            }
            .sheet(item: $pendingTags) { request in
                ApplyTagsSheet(
                    driveId: viewModel.driveId,
                    files: request.files,
                    onDone: { changes in
                        Task { await refreshAfterTags(changes) }
                    }
                )
            }
            .confirmationDialog(
                "Supprimer \(actionableSelectedIDs.count) élément\(actionableSelectedIDs.count > 1 ? "s" : "") ?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Déplacer vers la corbeille", role: .destructive) {
                    Task { await deleteSelected() }
                }
                Button("Annuler", role: .cancel) {}
            } message: {
                Text("Les éléments sélectionnés seront déplacés dans la corbeille.")
            }
            .onChange(of: searchText) { _, _ in
                if selectionMode { endSelection() }
                scheduleIntersectionSearch()
            }
            .onChange(of: filters) { _, newFilters in
                FileFiltersStore.save(newFilters, scope: filtersScope)
                if selectionMode { endSelection() }
            }
            .onChange(of: viewModel.itemsRevision) { _, _ in selectedIDs.formIntersection(visibleSelectionIDs) }
            .onDisappear {
                searchFocused = false
                intersectionSearchTask?.cancel()
                intersectionSearchTask = nil
            }
    }

    /// Regroupe la frappe avant de relire le serveur.
    ///
    /// Un croisement de tags n'a pas de recherche locale : chaque nouveau texte
    /// crée une source et un vue-modèle, donc une requête. Sans temporisation,
    /// « vacances » déclenchait six modèles et six GET, chacun détruisant la
    /// grille (identité `.id(viewModel.source)`) et sa position de défilement.
    /// Le délai est le même que la recherche de l'onglet Accueil (300 ms).
    private func scheduleIntersectionSearch() {
        intersectionSearchTask?.cancel()
        guard case .intersection = viewModel.source else { return }
        intersectionSearchTask = Task {
            do {
                try await Task.sleep(for: .milliseconds(300))
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            updateIntersectionSearch()
        }
    }

    private func updateIntersectionSearch() {
        guard case let .intersection(selection) = viewModel.source else { return }
        let next = TagIntersection(Set(selection.ids), query: searchText)
        guard next != selection else { return }
        let model = FileGridViewModel(source: .intersection(next), driveId: viewModel.driveId)
        model.applySort(filters)
        viewModel = model
    }

    private func folderDestination(_ directory: DriveFile) -> some View {
                let index = path.firstIndex(where: { $0.id == directory.id })
                let crumbs = ["Favoris"] + (index.map { Array(path[...$0].map(\.name)) } ?? [])
                 return DirectoryView(
                    directory: directory,
                    driveId: viewModel.driveId,
                    crumbs: crumbs,
                    router: router,
                    filtersScope: filtersScope,
                    onNavigateAncestor: { depth in
                        Motion.withoutNavigationAnimation { path = Array(path.prefix(depth)) }
                    },
                    onOpenFolder: { folder in
                        Motion.withoutNavigationAnimation { path.append(folder) }
                    }
                )
            }
    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.secondary)
                .animation(Motion.animation(.snappy(duration: 0.2)), value: searchFocused)
            TextField(
                "Rechercher dans \(title)…",
                text: $searchText
            )
            .focused($searchFocused)
            .autocorrectionDisabled()
            .submitLabel(.search)
            .accessibilityLabel("Rechercher dans \(title)")
            .frame(minHeight: 44)
            if !searchText.isEmpty {
                Button {
                    withAnimation(Motion.animation(.snappy(duration: 0.2))) {
                        searchText = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Effacer la recherche")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 2)
        .animation(Motion.animation(.snappy(duration: 0.2)), value: searchText.isEmpty)
        .floatingChrome(Capsule())
        .frame(maxWidth: horizontalSizeClass == .regular ? 600 : .infinity)
        .padding(.horizontal, DS.gridMargin)
    }

    private func dismissSearch() {
        searchFocused = false
        searchRevealed = false
        searchDismissed = true
    }

    private var currentPresentation: FilePresentation {
        switch browserScope {
        case .home: return homePresentation
        case .favorites: return favoritesPresentation
        case .tag: return tagPresentation
        }
    }

    private func togglePresentation() {
        withAnimation(Motion.animation(.spring(response: 0.32, dampingFraction: 0.82))) {
            let next: FilePresentation = currentPresentation == .grid ? .list : .grid
            switch browserScope {
            case .home: homePresentation = next
            case .favorites: favoritesPresentation = next
            case .tag: tagPresentation = next
            }
        }
    }

    private func revealOrDismissSearch() {
        if searchBarVisible && (!isSearching || searchFocused) {
            dismissSearch()
        } else {
            searchDismissed = false
            searchRevealed = true
            DispatchQueue.main.async { searchFocused = true }
        }
    }

    private var searchToggleButton: some View {
        Button(action: revealOrDismissSearch) {
            Image(systemName: searchBarVisible ? "magnifyingglass.circle.fill" : "magnifyingglass")
        }
        .accessibilityLabel(isSearching ? (searchFocused ? "Masquer le clavier" : "Modifier la recherche") : (searchBarVisible ? "Fermer la recherche" : "Ouvrir la recherche"))
        .accessibilityHint("Une recherche active reste visible jusqu’à son effacement")
    }

    private func openRandomFile() {
        guard let random = playableFiles.randomElement() else { return }
        searchFocused = false
        router.open(
            random,
            siblings: playableFiles,
            filters: filters,
            searchText: searchText,
            viewModel: viewModel
        )
    }

    private var itemCountLabel: some View {
        Group {
            if iPadLayout.isPad {
                Text(itemCountText)
                    .font(.caption.weight(.medium))
                    .contentTransition(.numericText())
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3.5)
                    .inlineChrome(Capsule())
            } else {
                Text(itemCountText)
                    .font(.caption)
                    .contentTransition(.numericText())
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("\(itemCountText) dans \(title)")
    }

    private var busyIndicator: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(.accentColor)
            Text(busyMessage)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .floatingChrome(Capsule(), interactive: false)
        .padding(.vertical, 8)
        .transition(.opacity)
    }

    private var busyMessage: String {
        if deleteBusy { return "Suppression…" }
        if moveBusy { return "Déplacement…" }
        if favoriteBusy { return "Mise à jour des favoris…" }
        return ""
    }

    private func toggleSelection(_ file: DriveFile) {
        if selectedIDs.contains(file.id) {
            selectedIDs.remove(file.id)
        } else {
            selectedIDs.insert(file.id)
        }
    }

    private func toggleAll() {
        let loadedIDs = visibleSelectionIDs
        guard !loadedIDs.isEmpty else { return }
        if allSelected {
            selectedIDs.subtract(loadedIDs)
        } else {
            selectedIDs.formUnion(loadedIDs)
        }
    }

    private func startSelection() {
        searchFocused = false
        searchRevealed = false
        selectionMode = true
    }

    private func endSelection() {
        selectionMode = false
        selectedIDs.removeAll()
    }

    private func prepareMove(files: [DriveFile]) {
        guard !files.isEmpty else { return }
        pendingMove = MoveRequest(files: files)
    }

    private func prepareSelectedMove() {
        prepareMove(files: actionableSelectionItems)
    }

    /// Bascule toute la sélection : ajout des seuls éléments qui ne sont pas
    /// encore favoris, ou retrait de tous lorsqu'ils le sont déjà. Les éléments
    /// déjà dans l'état demandé ne produisent aucun appel API.
    private func toggleSelectedFavorites() async {
        let files = actionableSelectionItems
        guard !files.isEmpty, !favoriteBusy else { return }
        favoriteBusy = true
        defer { favoriteBusy = false }

        let makeFavorite = !files.allSatisfy { $0.isFavorite == true }
        _ = await viewModel.setFavorite(ids: Set(files.map(\.id)), favorite: makeFavorite)

        // Dans l'onglet Favoris, les éléments retirés quittent la liste ; la
        // sélection ne doit conserver que les cartes encore affichées.
        selectedIDs.formIntersection(visibleSelectionIDs)
        if selectedIDs.isEmpty { selectionMode = false }
    }

    private func prepareTagSheet() {
        let files = visibleSelectionItems.filter { selectedIDs.contains($0.id) }
        guard !files.isEmpty else { return }
        pendingTags = TagRequest(files: files)
    }

    private func unavailableDestinationIDs(for files: [DriveFile]) -> Set<Int> {
        guard files.allSatisfy({ $0.parentId != nil }) else { return [] }
        let parentIDs = Set(files.compactMap(\.parentId))
        return parentIDs.count == 1 ? parentIDs : []
    }

    private func move(_ files: [DriveFile], to destination: DriveFile) async {
        let ids = Set(files.map(\.id))
        guard !ids.isEmpty else { return }

        moveBusy = true
        let movedIDs = await viewModel.move(ids: ids, to: destination.id)

        if !movedIDs.isEmpty {
            let needsReload = viewModel.apply(.moved(
                driveId: viewModel.driveId, fileIds: movedIDs, destinationDirectoryId: destination.id
            ))
            if needsReload { await viewModel.reload(forceNetwork: true) }
        }

        selectedIDs.subtract(movedIDs)
        moveBusy = false

        if selectedIDs.isEmpty {
            selectionMode = false
        }
    }

    private func deleteSelected() async {
        let ids = actionableSelectedIDs
        guard !ids.isEmpty else { return }

        deleteBusy = true
        let deletedIDs = await viewModel.trash(ids: ids)

        selectedIDs.subtract(deletedIDs)
        selectedIDs.formIntersection(visibleSelectionIDs)
        deleteBusy = false

        if selectedIDs.isEmpty {
            selectionMode = false
        }
    }

    private func refreshAfterTags(_ changes: [TagChange]) async {
        let library = CategoryLibrary.shared.categories(for: viewModel.driveId)
        for change in changes {
            guard let category = library[change.categoryId] else { continue }
            let mutation = FileGridMutation.category(
                driveId: viewModel.driveId,
                fileId: change.file.id,
                category: category,
                applied: change.isAdd
            )
            viewModel.apply(mutation)
            FileGridMutationCenter.shared.publish(mutation, credentialFingerprint: mutationCredentialFingerprint
        )
        }
    }
}
