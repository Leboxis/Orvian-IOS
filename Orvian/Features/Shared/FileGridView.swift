import SwiftUI

// MARK: - Details Presentation Modifier (Inspector on iPad, Sheet on iPhone)

struct FileDetailsPresentation: ViewModifier {
    @Binding var file: DriveFile?
    let usesInspector: Bool
    let driveId: Int
    var isTrashed: Bool = false

    func body(content: Content) -> some View {
        if usesInspector {
            content
                .inspector(isPresented: Binding(
                    get: { file != nil },
                    set: { if !$0 { file = nil } }
                )) {
                    if let file {
                        NavigationStack {
                            FileDetailSheet(file: file, driveId: driveId, isTrashed: isTrashed)
                                .id(file.id)
                        }
                        .inspectorColumnWidth(min: 300, ideal: 350, max: 420)
                    }
                }
        } else {
            content
                .sheet(item: $file) { item in
                    NavigationStack {
                        FileDetailSheet(file: item, driveId: driveId, isTrashed: isTrashed)
                            .id(item.id)
                    }
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
                }
        }
    }
}

// MARK: - Main Grid / List Browser View

struct FileGridView: View {
    let viewModel: FileGridViewModel
    var snapshot: VisibleFileSnapshot? = nil
    var presentation: FilePresentation = .grid
    var currentDirectory: DriveFile? = nil
    var selectionMode: Bool = false
    var onSelectionModeChange: ((Bool) -> Void)? = nil
    var onOpenDirectory: (DriveFile) -> Void
    var onOpenFile: ((DriveFile, [DriveFile]) -> Void)? = nil
    var emptyTitle: String = "Aucun élément"
    var emptySymbol: String = "folder"
    var emptyDescription: String = "Ce dossier est vide."

    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.fileBrowserScope) private var scope
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.phoneBottomChromeHeight) private var phoneBottomChromeHeight

    @AppStorage("phoneFileGridColumns") private var phoneColumns = 3
    @AppStorage("padFileGridDensity") private var padDensity = 4
    @AppStorage("prefetchThumbnails") private var prefetchThumbnails = true
    @AppStorage("prefetchVideoURLs") private var prefetchVideoURLs = false
    @AppStorage("prefetchOnWiFiOnly") private var prefetchOnWiFiOnly = true

    @State private var selectedIds: Set<Int> = []
    @State private var inspectedFile: DriveFile?
    @State private var renameTarget: DriveFile?
    @State private var renameText = ""
    @State private var colorTarget: DriveFile?
    @State private var moveTargets: [DriveFile]?
    @State private var tagsTargets: [DriveFile]?
    @State private var permanentDeleteTargets: [DriveFile]?

    private var isTrashed: Bool { viewModel.source == .trash }

    private var visibleItems: [DriveFile] {
        snapshot?.items ?? viewModel.items
    }

    private var columnCount: Int {
        let preferred = iPadLayout.isPad ? padDensity : phoneColumns
        return iPadLayout.fileColumns(preferred: preferred, margin: OrvianSpacing.md, spacing: 14)
    }

    private var gridColumns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: max(1, columnCount))
    }

    private var metadata: MediaMetadataStore { MediaMetadataStore.shared }

    private var usesInspector: Bool {
        iPadLayout.isPad && horizontalSizeClass == .regular
    }

    private var scrollBottomInset: CGFloat {
        let dockAllowance: CGFloat = selectionMode ? 88 : 16
        return phoneBottomChromeHeight + dockAllowance
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            contentBody
            if selectionMode {
                selectionDock
                    .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .modifier(
            FileDetailsPresentation(
                file: $inspectedFile,
                usesInspector: usesInspector,
                driveId: viewModel.driveId,
                isTrashed: isTrashed
            )
        )
        .onChange(of: selectionMode) { _, active in
            if !active {
                selectedIds.removeAll()
            }
        }
        .onChange(of: viewModel.itemsRevision) { _, _ in
            let validIds = Set(viewModel.items.map(\.id))
            selectedIds = selectedIds.intersection(validIds)
        }
        .task(id: "\(viewModel.driveId)-\(viewModel.itemsRevision)") {
            await resolvePrefetchAndMetadata()
        }
        .alert("Renommer", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Nouveau nom", text: $renameText)
            Button("Annuler", role: .cancel) { renameTarget = nil }
            Button("Enregistrer") {
                if let target = renameTarget {
                    let next = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    renameTarget = nil
                    if !next.isEmpty {
                        Task { await viewModel.rename(target, name: next) }
                    }
                }
            }
            .disabled(renameText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .sheet(item: $colorTarget) { folder in
            FolderColorSheet(currentHex: folder.color) { hex in
                Task { await viewModel.setColor(folder, color: hex) }
            }
        }
        .sheet(
            isPresented: Binding(
                get: { moveTargets != nil },
                set: { if !$0 { moveTargets = nil } }
            )
        ) {
            if let targets = moveTargets {
                MoveDestinationPicker(
                    driveId: viewModel.driveId,
                    files: targets,
                    initialDirectory: currentDirectory
                ) { destination in
                    let ids = Set(targets.map(\.id))
                    Task {
                        _ = await viewModel.move(ids: ids, to: destination.id)
                        if selectionMode {
                            selectedIds.subtract(ids)
                            if selectedIds.isEmpty { onSelectionModeChange?(false) }
                        }
                    }
                }
            }
        }
        .sheet(
            isPresented: Binding(
                get: { tagsTargets != nil },
                set: { if !$0 { tagsTargets = nil } }
            )
        ) {
            if let targets = tagsTargets {
                TagsEditorSheet(driveId: viewModel.driveId, files: targets) { file, category, applied in
                    viewModel.updateCategories(for: file, category: category, applied: applied)
                }
            }
        }
        .alert(
            "Supprimer définitivement ?",
            isPresented: Binding(
                get: { permanentDeleteTargets != nil },
                set: { if !$0 { permanentDeleteTargets = nil } }
            )
        ) {
            Button("Annuler", role: .cancel) { permanentDeleteTargets = nil }
            Button("Supprimer", role: .destructive) {
                if let targets = permanentDeleteTargets {
                    permanentDeleteTargets = nil
                    let ids = Set(targets.map(\.id))
                    Task {
                        _ = await viewModel.permanentlyDelete(ids: ids)
                        selectedIds.subtract(ids)
                        if selectedIds.isEmpty { onSelectionModeChange?(false) }
                    }
                }
            }
        } message: {
            if let targets = permanentDeleteTargets {
                Text(targets.count == 1
                     ? "« \(targets[0].name) » sera supprimé définitivement."
                     : "\(targets.count) éléments seront supprimés définitivement.")
            }
        }
        .alert(
            "Action impossible",
            isPresented: Binding(
                get: { viewModel.mutationErrorMessage != nil },
                set: { if !$0 { viewModel.clearMutationError() } }
            )
        ) {
            Button("OK", role: .cancel) { viewModel.clearMutationError() }
        } message: {
            Text(viewModel.mutationErrorMessage ?? "")
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        if viewModel.isInitialLoading && viewModel.items.isEmpty {
            VStack(spacing: OrvianSpacing.sm) {
                ProgressView()
                    .controlSize(.regular)
                    .tint(OrvianTheme.accent)
                Text("Chargement…")
                    .font(.subheadline)
                    .foregroundStyle(OrvianTheme.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = viewModel.errorMessage, viewModel.items.isEmpty {
            ContentUnavailableView {
                Label("Chargement impossible", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Réessayer") {
                    Task { await viewModel.reload(forceNetwork: true) }
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if visibleItems.isEmpty {
            ContentUnavailableView(
                emptyTitle,
                systemImage: emptySymbol,
                description: Text(emptyDescription)
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                Group {
                    if presentation == .grid {
                        LazyVGrid(columns: gridColumns, spacing: 16) {
                            ForEach(visibleItems) { file in
                                gridCard(for: file)
                            }
                        }
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(visibleItems) { file in
                                listRow(for: file)
                            }
                        }
                    }
                }
                .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                .padding(.top, OrvianSpacing.sm)
                .padding(.bottom, scrollBottomInset)

                if viewModel.isLoadingMore {
                    ProgressView()
                        .padding(.bottom, scrollBottomInset)
                }
            }
            .refreshable {
                await viewModel.reload(forceNetwork: true)
            }
        }
    }

    @ViewBuilder
    private func gridCard(for file: DriveFile) -> some View {
        let info = file.isVideo ? metadata.info(driveId: viewModel.driveId, for: file.id) : nil
        let durationText = info.map { Self.formatDuration($0.duration) }
        let is4K = info?.is4KOrAbove ?? false

        Group {
            if selectionMode {
                FileCardView(
                    file: file,
                    driveId: viewModel.driveId,
                    isTrashed: isTrashed,
                    selectionMode: true,
                    isSelected: selectedIds.contains(file.id),
                    durationText: durationText,
                    is4K: is4K,
                    categoriesById: viewModel.categoriesById,
                    onToggleSelection: { toggleSelection(for: file.id) },
                    action: { handleOpen(file) }
                )
            } else {
                FileCardView(
                    file: file,
                    driveId: viewModel.driveId,
                    isTrashed: isTrashed,
                    durationText: durationText,
                    is4K: is4K,
                    categoriesById: viewModel.categoriesById,
                    onPresent: { cardAction in handleCardAction(cardAction, for: file) },
                    action: { handleOpen(file) }
                )
            }
        }
        .orvianScrollDepth()
        .onAppear {
            triggerPaginationIfNeeded(current: file)
        }
    }

    @ViewBuilder
    private func listRow(for file: DriveFile) -> some View {
        let info = file.isVideo ? metadata.info(driveId: viewModel.driveId, for: file.id) : nil
        let durationText = info.map { Self.formatDuration($0.duration) }

        FileListRowView(
            file: file,
            driveId: viewModel.driveId,
            isTrashed: isTrashed,
            selectionMode: selectionMode,
            isSelected: selectedIds.contains(file.id),
            durationText: durationText,
            categoriesById: viewModel.categoriesById,
            onToggleSelection: { toggleSelection(for: file.id) },
            onPresent: { cardAction in handleCardAction(cardAction, for: file) },
            action: { handleOpen(file) }
        )
        .onAppear {
            triggerPaginationIfNeeded(current: file)
        }
    }

    // MARK: - Selection Dock (Floating Liquid Glass)

    private var selectedFiles: [DriveFile] {
        visibleItems.filter { selectedIds.contains($0.id) }
    }

    private var selectionDock: some View {
        let count = selectedIds.count
        let allSelected = !visibleItems.isEmpty && count == visibleItems.count

        return GlassEffectContainer(spacing: 8) {
            HStack(spacing: 10) {
                Button {
                    if allSelected {
                        selectedIds.removeAll()
                    } else {
                        selectedIds = Set(visibleItems.map(\.id))
                    }
                } label: {
                    Text(allSelected ? "Aucun" : "Tout")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Capsule())
                }
                .buttonStyle(OrvianPressButtonStyle())

                Text("\(count)")
                    .font(.system(.subheadline, design: .rounded, weight: .bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(OrvianTheme.accent, in: Capsule())

                Spacer(minLength: 4)

                SelectionActionLayout {
                    if isTrashed {
                        Button {
                            let ids = selectedIds
                            Task {
                                _ = await viewModel.restore(ids: ids)
                                selectedIds.subtract(ids)
                                if selectedIds.isEmpty { onSelectionModeChange?(false) }
                            }
                        } label: {
                            Label("Restaurer", systemImage: "arrow.uturn.backward")
                        }
                        .disabled(count == 0)

                        Button(role: .destructive) {
                            permanentDeleteTargets = selectedFiles
                        } label: {
                            Label("Supprimer définitivement", systemImage: "trash")
                        }
                        .disabled(count == 0)
                    } else {
                        let anyNotFavorite = selectedFiles.contains { $0.isFavorite != true }
                        Button {
                            let ids = selectedIds
                            Task {
                                _ = await viewModel.setFavorite(ids: ids, favorite: anyNotFavorite)
                            }
                        } label: {
                            Label(anyNotFavorite ? "Ajouter aux favoris" : "Retirer des favoris",
                                  systemImage: anyNotFavorite ? "star" : "star.slash")
                        }
                        .disabled(count == 0)

                        Button {
                            tagsTargets = selectedFiles
                        } label: {
                            Label("Tags", systemImage: "tag")
                        }
                        .disabled(count == 0)

                        Button {
                            moveTargets = selectedFiles
                        } label: {
                            Label("Déplacer", systemImage: "folder")
                        }
                        .disabled(count == 0)

                        Button(role: .destructive) {
                            let ids = selectedIds
                            Task {
                                _ = await viewModel.trash(ids: ids)
                                selectedIds.subtract(ids)
                                if selectedIds.isEmpty { onSelectionModeChange?(false) }
                            }
                        } label: {
                            Label("Mettre à la corbeille", systemImage: "trash")
                        }
                        .disabled(count == 0)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .orvianGlass(in: Capsule())
            .shadow(color: Color.black.opacity(0.18), radius: 18, y: 6)
        }
        .padding(.horizontal, OrvianSpacing.md)
        .padding(.bottom, iPadLayout.isPad ? OrvianSpacing.md : phoneBottomChromeHeight + OrvianSpacing.xs)
    }

    // MARK: - Interactions

    private func toggleSelection(for id: Int) {
        if selectedIds.contains(id) {
            selectedIds.remove(id)
        } else {
            selectedIds.insert(id)
        }
    }

    private func handleOpen(_ file: DriveFile) {
        if file.isDirectory {
            onOpenDirectory(file)
        } else {
            onOpenFile?(file, visibleItems)
        }
    }

    private func handleCardAction(_ cardAction: FileCardAction, for file: DriveFile) {
        switch cardAction {
        case .details:
            inspectedFile = file
        case .rename:
            renameText = file.name
            renameTarget = file
        case .move:
            moveTargets = [file]
        case .tags:
            tagsTargets = [file]
        case .folderColor:
            colorTarget = file
        case .toggleFavorite:
            Task { _ = await viewModel.toggleFavorite(file) }
        case .download:
            Task { await FileDownloadService.shared.downloadAndShare(driveId: viewModel.driveId, file: file) }
        case .trash:
            Task { await viewModel.trash(file) }
        case .restore:
            Task { _ = await viewModel.restore(file) }
        case .permanentlyDelete:
            permanentDeleteTargets = [file]
        }
    }

    private func triggerPaginationIfNeeded(current: DriveFile) {
        guard viewModel.hasMore, !viewModel.isLoadingMore else { return }
        let thresholdIndex = max(0, visibleItems.count - 8)
        if let idx = visibleItems.firstIndex(where: { $0.id == current.id }), idx >= thresholdIndex {
            Task { await viewModel.loadMoreIfNeeded() }
        }
    }

    private func resolvePrefetchAndMetadata() async {
        let items = viewModel.items
        guard !items.isEmpty else { return }
        await MediaMetadataStore.shared.resolveAll(driveId: viewModel.driveId, items: items)
        let allowPrefetch = !prefetchOnWiFiOnly || NetworkMonitor.shared.allowsBackgroundPrefetch
        guard allowPrefetch else { return }
        if prefetchThumbnails {
            let thumbIds = items.prefix(36).filter { $0.fileKind.supportsThumbnail }.map(\.id)
            await ThumbnailProvider.shared.prefetch(driveId: viewModel.driveId, fileIds: thumbIds, isTrashed: isTrashed)
        }
        if prefetchVideoURLs {
            let videoIds = items.prefix(12).filter(\.isVideo).map(\.id)
            await MediaURLCache.shared.prefetch(driveId: viewModel.driveId, fileIds: videoIds)
        }
    }

    private static func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

// MARK: - Folder Color Picker Sheet

private struct FolderColorSheet: View {
    let currentHex: String?
    let onSelect: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let palette: [(name: String, hex: String)] = [
        ("Bleu", "#4285F5"),
        ("Indigo", "#5856D6"),
        ("Turquoise", "#32ADE6"),
        ("Menthe", "#00C7BE"),
        ("Vert", "#34C759"),
        ("Ambre", "#FF9500"),
        ("Corail", "#FF3B30"),
        ("Rose", "#FF2D55"),
        ("Gris", "#8E8E93")
    ]

    var body: some View {
        NavigationStack {
            List {
                ForEach(palette, id: \.hex) { entry in
                    Button {
                        onSelect(entry.hex)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Circle()
                                .fill(Color(hex: entry.hex) ?? .blue)
                                .frame(width: 24, height: 24)
                            Text(entry.name)
                                .foregroundStyle(OrvianTheme.inkPrimary)
                            Spacer()
                            if currentHex?.caseInsensitiveCompare(entry.hex) == .orderedSame {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(OrvianTheme.accent)
                            }
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Couleur du dossier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// MARK: - Memoized Visible Items Snapshot (Owned by FileGridViewModel)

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

@MainActor
struct VisibleItemsCache {
    private var cachedKey: VisibleItemsKey?
    private var cachedResult: [DriveFile] = []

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
