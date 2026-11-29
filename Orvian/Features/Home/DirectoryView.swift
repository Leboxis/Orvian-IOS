import SwiftUI

struct DirectoryView: View {
    let drive: Drive
    let directory: DriveFile
    var breadcrumb: [DriveFile] = []
    let router: ViewerRouter
    var sourceOverride: FileSource? = nil
    var customTitle: String? = nil
    var allowsAddMenu: Bool = true
    var onOpenDirectory: (DriveFile) -> Void
    var onNavigateToAncestor: ((DriveFile) -> Void)? = nil

    @Environment(\.fileBrowserScope) private var scope
    @Environment(\.canImportFiles) private var canImportFiles
    @Environment(\.iPadLayout) private var iPadLayout

    @AppStorage("alwaysShowSearch") private var alwaysShowSearch = false
    @AppStorage("showBreadcrumb") private var showBreadcrumb = true
    @AppStorage("searchRestrictedToFolder") private var searchRestrictedToFolder = true
    @AppStorage("foldersFirstInTags") private var foldersFirstInTags = true
    @AppStorage("homeFilePresentation") private var homePresentation = FilePresentation.grid
    @AppStorage("tagFilePresentation") private var tagPresentation = FilePresentation.grid

    @State private var viewModel: FileGridViewModel
    @State private var searchViewModel: FileGridViewModel?
    @State private var filters: FileFilters
    @State private var searchText = ""
    @State private var isSearchExpanded = false
    @State private var selectionMode = false
    @State private var dropErrorMessage: String?

    init(
        drive: Drive,
        directory: DriveFile,
        breadcrumb: [DriveFile] = [],
        router: ViewerRouter,
        sourceOverride: FileSource? = nil,
        customTitle: String? = nil,
        allowsAddMenu: Bool = true,
        onOpenDirectory: @escaping (DriveFile) -> Void,
        onNavigateToAncestor: ((DriveFile) -> Void)? = nil
    ) {
        self.drive = drive
        self.directory = directory
        self.breadcrumb = breadcrumb
        self.router = router
        self.sourceOverride = sourceOverride
        self.customTitle = customTitle
        self.allowsAddMenu = allowsAddMenu
        self.onOpenDirectory = onOpenDirectory
        self.onNavigateToAncestor = onNavigateToAncestor

        let effectiveSource = sourceOverride ?? .directory(directory.id)
        self._viewModel = State(initialValue: FileGridViewModel(source: effectiveSource, driveId: drive.id))
        let initialScope: FileBrowserScope = sourceOverride == nil ? .home : .tag
        self._filters = State(initialValue: FileFiltersStore.load(scope: initialScope))
    }

    private var presentationBinding: Binding<FilePresentation> {
        scope == .tag ? $tagPresentation : $homePresentation
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var activeViewModel: FileGridViewModel {
        if let searchViewModel, !trimmedSearch.isEmpty, sourceOverride == nil {
            return searchViewModel
        }
        return viewModel
    }

    private var activeTitle: String {
        customTitle ?? directory.name
    }

    var body: some View {
        let foldersFirst = scope == .tag ? foldersFirstInTags : true
        let snapshot = activeViewModel.visibleSnapshot(
            filters: filters,
            searchText: trimmedSearch,
            foldersFirst: foldersFirst
        )
        let openableItems = snapshot.items.filter { !$0.isDirectory }

        VStack(spacing: 0) {
            if alwaysShowSearch || isSearchExpanded || !trimmedSearch.isEmpty {
                InlineSearchBar(
                    text: $searchText,
                    prompt: "Rechercher dans \(activeTitle)",
                    onCancel: {
                        searchText = ""
                        isSearchExpanded = false
                    }
                )
                .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                .padding(.vertical, 6)
            }

            FileGridView(
                viewModel: activeViewModel,
                snapshot: snapshot,
                presentation: presentationBinding.wrappedValue,
                currentDirectory: sourceOverride == nil ? directory : nil,
                selectionMode: selectionMode,
                onSelectionModeChange: { selectionMode = $0 },
                onOpenDirectory: onOpenDirectory,
                onOpenFile: { file, siblings in
                    router.open(
                        file,
                        siblings: siblings,
                        filters: filters,
                        searchText: trimmedSearch,
                        viewModel: activeViewModel
                    )
                },
                emptyTitle: trimmedSearch.isEmpty ? "Dossier vide" : "Aucun résultat",
                emptySymbol: trimmedSearch.isEmpty ? "folder" : "magnifyingglass",
                emptyDescription: trimmedSearch.isEmpty
                    ? "Ajoutez des fichiers ou créez un dossier pour commencer."
                    : "Aucun fichier ne correspond à « \(trimmedSearch) »."
            )
            .modifier(FileDropTarget(
                isEnabled: allowsAddMenu && sourceOverride == nil && canImportFiles(drive.id),
                onFiles: { urls in
                    UploadManager.shared.enqueueDocuments(
                        driveId: drive.id,
                        directoryId: directory.id,
                        urls: urls
                    ) { uploaded in
                        viewModel.mergeUploaded(uploaded)
                    }
                },
                onError: { dropErrorMessage = $0 }
            ))
        }
        .background {
            OrvianAmbientBackdrop(tint: Color(hex: directory.color) ?? OrvianTheme.accent)
        }
        .navigationTitle(activeTitle)
        .navigationBarTitleDisplayMode(.inline)
        .modifier(FileBrowserHeader {
            headerSummary(snapshotCount: snapshot.items.count)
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
                    .accessibilityLabel("Rechercher dans \(activeTitle)")
                }

                FilterMenu(filters: $filters)
                FilePresentationToggle(presentation: presentationBinding)

                if allowsAddMenu && sourceOverride == nil {
                    AddMenuButton(
                        driveId: drive.id,
                        directoryId: directory.id,
                        onCreatedFolder: {
                            Task { await viewModel.reload(sortedBy: filters, forceNetwork: true) }
                        },
                        onUploaded: { uploaded in
                            viewModel.mergeUploaded(uploaded)
                        }
                    )
                }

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
                                    viewModel: activeViewModel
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
                selectAll: {
                    selectionMode = true
                }
            )
        }
        .task(id: "\(drive.id)-\(directory.id)-\(String(describing: sourceOverride))") {
            await viewModel.loadIfNeeded()
        }
        .onChange(of: filters) { oldFilters, newFilters in
            FileFiltersStore.save(newFilters, scope: scope)
            if newFilters.requiresServerReload(from: oldFilters, source: activeViewModel.source) {
                Task { await activeViewModel.reload(sortedBy: newFilters) }
            } else {
                activeViewModel.applySort(newFilters)
            }
        }
        .task(id: "\(trimmedSearch)-\(searchRestrictedToFolder)") {
            guard sourceOverride == nil else { return }
            guard !trimmedSearch.isEmpty else {
                searchViewModel = nil
                return
            }
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let searchSource = FileSource.search(
                query: trimmedSearch,
                directoryId: searchRestrictedToFolder ? directory.id : nil
            )
            let vm = FileGridViewModel(source: searchSource, driveId: drive.id)
            searchViewModel = vm
            await vm.reload(sortedBy: filters)
        }
        .alert(
            "Import impossible",
            isPresented: Binding(
                get: { dropErrorMessage != nil },
                set: { if !$0 { dropErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { dropErrorMessage = nil }
        } message: {
            Text(dropErrorMessage ?? "")
        }
    }

    @ViewBuilder
    private func headerSummary(snapshotCount: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if showBreadcrumb, breadcrumb.count > 1, let onNavigateToAncestor {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(Array(breadcrumb.enumerated()), id: \.element.id) { idx, node in
                            if idx > 0 {
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(OrvianTheme.inkTertiary)
                            }
                            let isCurrent = idx == breadcrumb.count - 1
                            Button {
                                if !isCurrent {
                                    onNavigateToAncestor(node)
                                }
                            } label: {
                                Text(node.name)
                                    .font(.caption.weight(isCurrent ? .semibold : .medium))
                                    .foregroundStyle(isCurrent ? OrvianTheme.inkPrimary : OrvianTheme.accent)
                                    .padding(.horizontal, isCurrent ? 0 : 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        isCurrent ? Color.clear : OrvianTheme.accent.opacity(0.10),
                                        in: Capsule()
                                    )
                                    .lineLimit(1)
                            }
                            .buttonStyle(.plain)
                            .disabled(isCurrent)
                        }
                    }
                }
            }
            Text(countSubtitle(visibleCount: snapshotCount))
                .font(.caption.monospacedDigit())
                .foregroundStyle(OrvianTheme.inkSecondary)
                .lineLimit(1)
        }
    }

    private func countSubtitle(visibleCount: Int) -> String {
        if let total = activeViewModel.totalItemCount, activeViewModel.hasMore {
            return "\(visibleCount) éléments chargés sur \(total)"
        }
        if activeViewModel.hasMore {
            return "\(visibleCount)+ éléments chargés"
        }
        return visibleCount <= 1 ? "\(visibleCount) élément" : "\(visibleCount) éléments"
    }
}

/// Champ de recherche optique encastré.
struct InlineSearchBar: View {
    @Binding var text: String
    let prompt: String
    var onCancel: (() -> Void)? = nil

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline)
                    .foregroundStyle(OrvianTheme.inkSecondary)
                TextField(prompt, text: $text)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($isFocused)
                    .submitLabel(.search)
                if !text.isEmpty {
                    Button {
                        text = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(OrvianTheme.inkTertiary)
                            .frame(width: 28, height: 28)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Effacer la recherche")
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 42)
            .background(OrvianTheme.recessedSurface, in: Capsule())
            .overlay(Capsule().strokeBorder(OrvianTheme.hairline, lineWidth: 0.75))

            if let onCancel {
                Button("Annuler", action: onCancel)
                    .font(.subheadline.weight(.medium))
                    .frame(minHeight: 42)
            }
        }
    }
}
