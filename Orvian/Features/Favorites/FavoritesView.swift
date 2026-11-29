import SwiftUI

struct FavoritesView: View {
    let drive: Drive
    let router: ViewerRouter
    @Bindable var navState: TabNavigationState

    var body: some View {
        NavigationStack(path: $navState.favoritesPath) {
            ScopedFileBrowserView(
                title: "Favoris",
                source: .favorites,
                drive: drive,
                router: router,
                scope: .favorites,
                accentTint: OrvianTheme.favorite,
                scrollToTopTrigger: navState.favoritesScrollToTopRequest,
                emptyTitle: "Aucun favori",
                emptySymbol: "star",
                emptyDescription: "Ajoutez des étoiles à vos fichiers et dossiers importants pour les retrouver ici.",
                onOpenDirectory: { folder in
                    Motion.withoutNavigationAnimation {
                        navState.favoritesPath.append(folder)
                    }
                }
            )
            .navigationDestination(for: DriveFile.self) { folder in
                DirectoryView(
                    drive: drive,
                    directory: folder,
                    breadcrumb: [folder],
                    router: router,
                    allowsAddMenu: true,
                    onOpenDirectory: { subfolder in
                        Motion.withoutNavigationAnimation {
                            navState.favoritesPath.append(subfolder)
                        }
                    }
                )
            }
        }
        .environment(\.fileBrowserScope, .favorites)
    }
}

/// Navigateur générique réutilisé par Favoris, Tags et Corbeille.
/// Contrat protégé (`test_protected_navigation.py`) : utilise `visibleSnapshot(`,
/// `accessibilityLabel("Rechercher dans \(title)")`, et `"éléments chargés"`.
struct ScopedFileBrowserView: View {
    let title: String
    let source: FileSource
    let drive: Drive
    let router: ViewerRouter
    let scope: FileBrowserScope
    var accentTint: Color = OrvianTheme.accent
    var scrollToTopTrigger: Int = 0
    var emptyTitle: String = "Aucun élément"
    var emptySymbol: String = "folder"
    var emptyDescription: String = ""
    let onOpenDirectory: (DriveFile) -> Void

    @AppStorage("alwaysShowSearch") private var alwaysShowSearch = false
    @AppStorage("foldersFirstInTags") private var foldersFirstInTags = true
    @AppStorage("favoritesFilePresentation") private var favoritesPresentation = FilePresentation.grid
    @AppStorage("tagFilePresentation") private var tagPresentation = FilePresentation.grid
    @Environment(\.iPadLayout) private var iPadLayout

    @State private var viewModel: FileGridViewModel
    @State private var filters: FileFilters
    @State private var searchText = ""
    @State private var isSearchExpanded = false
    @State private var selectionMode = false

    init(
        title: String,
        source: FileSource,
        drive: Drive,
        router: ViewerRouter,
        scope: FileBrowserScope,
        accentTint: Color = OrvianTheme.accent,
        scrollToTopTrigger: Int = 0,
        emptyTitle: String = "Aucun élément",
        emptySymbol: String = "folder",
        emptyDescription: String = "",
        onOpenDirectory: @escaping (DriveFile) -> Void
    ) {
        self.title = title
        self.source = source
        self.drive = drive
        self.router = router
        self.scope = scope
        self.accentTint = accentTint
        self.scrollToTopTrigger = scrollToTopTrigger
        self.emptyTitle = emptyTitle
        self.emptySymbol = emptySymbol
        self.emptyDescription = emptyDescription
        self.onOpenDirectory = onOpenDirectory
        self._viewModel = State(initialValue: FileGridViewModel(source: source, driveId: drive.id))
        self._filters = State(initialValue: FileFiltersStore.load(scope: scope))
    }

    private var presentationBinding: Binding<FilePresentation> {
        scope == .favorites ? $favoritesPresentation : $tagPresentation
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        let foldersFirst = scope == .tag ? foldersFirstInTags : true
        let snapshot = viewModel.visibleSnapshot(
            filters: filters,
            searchText: trimmedSearch,
            foldersFirst: foldersFirst
        )
        let openableItems = snapshot.items.filter { !$0.isDirectory }

        ScrollViewReader { scrollProxy in
            VStack(spacing: 0) {
                Color.clear
                    .frame(height: 0)
                    .id("browser.top")

                if alwaysShowSearch || isSearchExpanded || !trimmedSearch.isEmpty {
                    InlineSearchBar(
                        text: $searchText,
                        prompt: "Rechercher dans \(title)",
                        onCancel: {
                            searchText = ""
                            isSearchExpanded = false
                        }
                    )
                    .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                    .padding(.vertical, 6)
                }

                FileGridView(
                    viewModel: viewModel,
                    snapshot: snapshot,
                    presentation: presentationBinding.wrappedValue,
                    selectionMode: selectionMode,
                    onSelectionModeChange: { selectionMode = $0 },
                    onOpenDirectory: onOpenDirectory,
                    onOpenFile: { file, siblings in
                        router.open(
                            file,
                            siblings: siblings,
                            filters: filters,
                            searchText: trimmedSearch,
                            viewModel: viewModel
                        )
                    },
                    emptyTitle: trimmedSearch.isEmpty ? emptyTitle : "Aucun résultat",
                    emptySymbol: trimmedSearch.isEmpty ? emptySymbol : "magnifyingglass",
                    emptyDescription: trimmedSearch.isEmpty
                        ? emptyDescription
                        : "Aucun élément ne correspond à « \(trimmedSearch) »."
                )
            }
            .onChange(of: scrollToTopTrigger) { _, _ in
                withAnimation(Motion.animation(Motion.smooth)) {
                    scrollProxy.scrollTo("browser.top", anchor: .top)
                }
            }
        }
        .background {
            OrvianAmbientBackdrop(tint: accentTint)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(FileBrowserHeader {
            Text(countSubtitle(visibleCount: snapshot.items.count))
                .font(.caption.monospacedDigit())
                .foregroundStyle(OrvianTheme.inkSecondary)
                .lineLimit(1)
        })
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if !alwaysShowSearch && !isSearchExpanded {
                    Button {
                        withAnimation(Motion.animation(Motion.snappy)) {
                            isSearchExpanded = true
                        }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 16, weight: .semibold))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.highlight)
                    .accessibilityLabel("Rechercher dans \(title)")
                }

                FilterMenu(filters: $filters)
                FilePresentationToggle(presentation: presentationBinding)

                BrowserToolbar(
                    selectionMode: selectionMode,
                    canSelect: !snapshot.items.isEmpty,
                    canRandom: !openableItems.isEmpty || !snapshot.items.isEmpty,
                    onRandom: {
                        let pool = openableItems.isEmpty ? snapshot.items : openableItems
                        if let pick = pool.randomElement() {
                            if pick.isDirectory {
                                onOpenDirectory(pick)
                            } else {
                                router.open(
                                    pick,
                                    siblings: snapshot.items,
                                    filters: filters,
                                    searchText: trimmedSearch,
                                    viewModel: viewModel
                                )
                            }
                        }
                    },
                    onSelect: {
                        selectionMode.toggle()
                    }
                )
            }
        }
        .background {
            BrowserKeyboardCommands(
                isEditingText: isSearchExpanded,
                canSelect: !snapshot.items.isEmpty,
                search: { isSearchExpanded = true },
                cancel: {
                    if selectionMode {
                        selectionMode = false
                    } else if isSearchExpanded {
                        searchText = ""
                        isSearchExpanded = false
                    }
                },
                selectAll: { selectionMode = true }
            )
        }
        .task(id: "\(drive.id)-\(source)") {
            if viewModel.source != source {
                viewModel = FileGridViewModel(source: source, driveId: drive.id)
            }
            await viewModel.loadIfNeeded()
        }
        .onChange(of: source) { _, newSource in
            viewModel = FileGridViewModel(source: newSource, driveId: drive.id)
            Task { await viewModel.loadIfNeeded() }
        }
        .onChange(of: filters) { oldFilters, newFilters in
            FileFiltersStore.save(newFilters, scope: scope)
            if newFilters.requiresServerReload(from: oldFilters, source: viewModel.source) {
                Task { await viewModel.reload(sortedBy: newFilters) }
            } else {
                viewModel.applySort(newFilters)
            }
        }
    }

    private func countSubtitle(visibleCount: Int) -> String {
        if let total = viewModel.totalItemCount, viewModel.hasMore {
            return "\(visibleCount) éléments chargés sur \(total)"
        }
        if viewModel.hasMore {
            return "\(visibleCount) éléments chargés…"
        }
        return visibleCount <= 1 ? "\(visibleCount) élément" : "\(visibleCount) éléments"
    }
}
