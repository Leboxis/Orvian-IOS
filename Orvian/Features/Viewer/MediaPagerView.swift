import SwiftUI

struct MediaPagerView: View {
    let context: MediaViewerContext
    let router: ViewerRouter

    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.displayScale) private var displayScale

    @State private var files: [DriveFile]
    @State private var currentFileID: Int
    @State private var showChrome = true
    @State private var inspectedFile: DriveFile?
    @State private var tagsTarget: DriveFile?
    @State private var renameTarget: DriveFile?
    @State private var renameText = ""
    @State private var dragOffsetY: CGFloat = 0
    @State private var isZoomed = false

    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true

    init(context: MediaViewerContext, router: ViewerRouter) {
        self.context = context
        self.router = router
        self._files = State(initialValue: context.files)
        let start = context.files.indices.contains(context.startIndex)
            ? context.files[context.startIndex].id
            : (context.files.first?.id ?? 0)
        self._currentFileID = State(initialValue: start)
    }

    private var currentIndex: Int {
        files.firstIndex(where: { $0.id == currentFileID }) ?? 0
    }

    private var currentFile: DriveFile? {
        guard files.indices.contains(currentIndex) else { return nil }
        return files[currentIndex]
    }

    private var dismissOpacity: Double {
        let progress = min(1, abs(Double(dragOffsetY)) / 240.0)
        return max(0.35, 1.0 - progress * 0.65)
    }

    var body: some View {
        ZStack {
            Color.black
                .opacity(dismissOpacity)
                .ignoresSafeArea()

            if showChrome, !reduceTransparency, let currentFile, currentFile.isImage,
               let haloThumb = ThumbnailProvider.shared.cachedMemoryThumbnail(
                   driveId: context.driveId,
                   fileId: currentFile.id,
                   isTrashed: false
               ) {
                Image(uiImage: haloThumb)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: 72)
                    .opacity(0.22 * dismissOpacity)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }

            TabView(selection: $currentFileID) {
                ForEach(files) { file in
                    pageContent(for: file)
                        .tag(file.id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .offset(y: dragOffsetY)
            .scaleEffect(max(0.86, 1.0 - abs(dragOffsetY) / 1_400))
            .simultaneousGesture(dismissDragGesture)

            if showChrome {
                chromeOverlay
                    .transition(reduceMotion ? .identity : .opacity)
            }
        }
        .statusBarHidden(!showChrome)
        .onChange(of: currentFileID) { _, newID in
            isZoomed = false
            loadMoreIfApproachingEnd(fileID: newID)
        }
        .sheet(item: $inspectedFile) { file in
            NavigationStack {
                FileDetailSheet(file: file, driveId: context.driveId)
            }
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: $tagsTarget) { file in
            TagsEditorSheet(driveId: context.driveId, files: [file]) { updatedFile, category, applied in
                context.viewModel?.updateCategories(for: updatedFile, category: category, applied: applied)
            }
        }
        .alert("Renommer", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("Nouveau nom", text: $renameText)
            Button("Annuler", role: .cancel) { renameTarget = nil }
            Button("Enregistrer") {
                if let target = renameTarget {
                    let trimmed = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    renameTarget = nil
                    if !trimmed.isEmpty {
                        renameCurrent(target, to: trimmed)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func pageContent(for file: DriveFile) -> some View {
        let isActive = file.id == currentFileID
        if file.isVideo {
            VideoPlayerView(
                driveId: context.driveId,
                file: file,
                isActivePage: isActive,
                showChrome: showChrome,
                onToggleChrome: {
                    withAnimation(Motion.animation(Motion.smooth)) {
                        showChrome.toggle()
                    }
                }
            )
        } else if file.isGIF {
            AnimatedGIFView(driveId: context.driveId, fileId: file.id) {
                withAnimation(Motion.animation(Motion.smooth)) {
                    showChrome.toggle()
                }
            }
        } else {
            ZoomableImagePage(
                driveId: context.driveId,
                file: file,
                displayScale: displayScale,
                onZoomChanged: { zoomed in
                    isZoomed = zoomed
                },
                onTap: {
                    withAnimation(Motion.animation(Motion.smooth)) {
                        showChrome.toggle()
                    }
                }
            )
        }
    }

    private var chromeOverlay: some View {
        VStack {
            LinearGradient(
                colors: [OrvianTheme.mediaScrim, .clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 110)
            .allowsHitTesting(false)

            Spacer()

            if currentFile?.isVideo != true {
                LinearGradient(
                    colors: [.clear, OrvianTheme.mediaScrim],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 100)
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
        .overlay(alignment: .top) {
            topBar
        }
        .overlay(alignment: .bottom) {
            if let currentFile, !currentFile.isVideo {
                bottomPhotoBar(for: currentFile)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            MediaChromeButton(systemImage: "xmark", label: "Fermer") {
                router.mediaContext = nil
                dismiss()
            }

            Spacer(minLength: 4)

            if let currentFile {
                VStack(spacing: 2) {
                    Text(currentFile.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("\(currentIndex + 1) sur \(files.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.white.opacity(0.78))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .orvianGlass(in: Capsule(), clearOverMedia: true, interactive: false)
            }

            Spacer(minLength: 4)

            if let currentFile {
                MediaChromePill {
                    MediaChromeButton(systemImage: "info.circle", label: "Détails") {
                        inspectedFile = currentFile
                    }
                    Menu {
                        Button {
                            tagsTarget = currentFile
                        } label: {
                            Label("Tags", systemImage: "tag")
                        }
                        Button {
                            renameText = currentFile.name
                            renameTarget = currentFile
                        } label: {
                            Label("Renommer", systemImage: "pencil")
                        }
                        Button(role: .destructive) {
                            trashCurrent(currentFile)
                        } label: {
                            Label("Mettre à la corbeille", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .accessibilityLabel("Plus d'actions")
                }
            }
        }
        .padding(.horizontal, OrvianSpacing.md)
        .padding(.top, OrvianSpacing.xs)
    }

    private func bottomPhotoBar(for file: DriveFile) -> some View {
        let isFav = file.isFavorite == true
        return MediaChromePill {
            Button {
                toggleFavorite(for: file)
            } label: {
                Image(systemName: isFav ? "star.fill" : "star")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isFav ? OrvianTheme.favorite : .white)
                    .symbolEffect(.bounce.up, value: isFav)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(width: 44, height: 44)
                    .orvianGlass(in: Circle(), clearOverMedia: true)
                    .contentShape(Circle())
            }
            .buttonStyle(OrvianPressButtonStyle())
            .hoverEffect(.highlight)
            .accessibilityLabel(isFav ? "Retirer des favoris" : "Ajouter aux favoris")

            MediaChromeButton(
                systemImage: "square.and.arrow.up",
                label: "Partager et télécharger"
            ) {
                Task { await FileDownloadService.shared.downloadAndShare(driveId: context.driveId, file: file) }
            }
        }
        .sensoryFeedback(.selection, trigger: isFav) { _, _ in hapticsEnabled }
        .padding(.bottom, OrvianSpacing.md)
    }

    private var dismissDragGesture: some Gesture {
        DragGesture(minimumDistance: 24)
            .onChanged { value in
                guard !isZoomed, currentFile?.isVideo != true else { return }
                let vertical = value.translation.height
                let horizontal = value.translation.width
                guard abs(vertical) > abs(horizontal) * 1.25 else { return }
                dragOffsetY = vertical
            }
            .onEnded { value in
                guard !isZoomed, currentFile?.isVideo != true else {
                    dragOffsetY = 0
                    return
                }
                if abs(value.translation.height) > 130 || abs(value.predictedEndTranslation.height) > 260 {
                    router.mediaContext = nil
                    dismiss()
                } else {
                    withAnimation(Motion.animation(Motion.snappy)) {
                        dragOffsetY = 0
                    }
                }
            }
    }

    private func toggleFavorite(for file: DriveFile) {
        let next = !(file.isFavorite == true)
        if let idx = files.firstIndex(where: { $0.id == file.id }) {
            files[idx].isFavorite = next
        }
        Task {
            if let vm = context.viewModel {
                _ = await vm.toggleFavorite(file)
            } else {
                try? await KDriveService().setFavorite(
                    driveId: context.driveId,
                    fileId: file.id,
                    favorite: next,
                    credentialFingerprint: TokenStore.credentialFingerprint()
                )
            }
        }
    }

    private func renameCurrent(_ file: DriveFile, to newName: String) {
        if let idx = files.firstIndex(where: { $0.id == file.id }) {
            files[idx].name = newName
        }
        Task {
            if let vm = context.viewModel {
                await vm.rename(file, name: newName)
            } else {
                try? await KDriveService().rename(
                    driveId: context.driveId,
                    fileId: file.id,
                    name: newName,
                    credentialFingerprint: TokenStore.credentialFingerprint()
                )
            }
        }
    }

    private func trashCurrent(_ file: DriveFile) {
        Task {
            if let vm = context.viewModel {
                await vm.trash(file)
            } else {
                try? await KDriveService().trash(
                    driveId: context.driveId,
                    fileId: file.id,
                    credentialFingerprint: TokenStore.credentialFingerprint()
                )
            }
            files.removeAll { $0.id == file.id }
            if files.isEmpty {
                router.mediaContext = nil
                dismiss()
            } else {
                currentFileID = files[min(currentIndex, files.count - 1)].id
            }
        }
    }

    private func loadMoreIfApproachingEnd(fileID: Int) {
        guard let viewModel = context.viewModel,
              viewModel.hasMore,
              let idx = files.firstIndex(where: { $0.id == fileID }),
              idx >= max(0, files.count - 4) else { return }
        Task {
            await viewModel.loadMoreIfNeeded()
            let updatedMedia = viewModel.visibleSnapshot(
                filters: context.filters,
                searchText: context.localSearchText,
                foldersFirst: false
            ).items.filter { $0.isImage || $0.isVideo }
            if !updatedMedia.isEmpty {
                files = updatedMedia
            }
        }
    }
}

private struct ZoomableImagePage: View {
    let driveId: Int
    let file: DriveFile
    let displayScale: CGFloat
    let onZoomChanged: (Bool) -> Void
    let onTap: () -> Void

    @State private var image: UIImage?
    @State private var isLoading = true
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(offset)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        MagnifyGesture()
                            .onChanged { value in
                                let next = min(max(1.0, lastScale * value.magnification), 5.0)
                                scale = next
                                onZoomChanged(next > 1.02)
                            }
                            .onEnded { _ in
                                lastScale = scale
                                if scale <= 1.02 {
                                    resetZoom()
                                } else {
                                    Task {
                                        if let hires = await HiresImageStore.shared.fullResolutionImage(driveId: driveId, fileId: file.id) {
                                            self.image = hires
                                        }
                                    }
                                }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { value in
                                guard scale > 1.02 else { return }
                                offset = CGSize(
                                    width: lastOffset.width + value.translation.width,
                                    height: lastOffset.height + value.translation.height
                                )
                            }
                            .onEnded { _ in
                                lastOffset = offset
                            }
                    )
                    .onTapGesture(count: 2) {
                        if scale > 1.02 {
                            resetZoom()
                        } else {
                            withAnimation(reduceMotion ? nil : Motion.snappy) {
                                scale = 2.4
                                lastScale = 2.4
                                onZoomChanged(true)
                            }
                            Task {
                                if let hires = await HiresImageStore.shared.fullResolutionImage(driveId: driveId, fileId: file.id) {
                                    self.image = hires
                                }
                            }
                        }
                    }
                    .onTapGesture(count: 1) {
                        onTap()
                    }
            } else if isLoading {
                VStack(spacing: 12) {
                    if let thumb = ThumbnailProvider.shared.cachedMemoryThumbnail(driveId: driveId, fileId: file.id, isTrashed: false) {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFit()
                            .blur(radius: 6)
                            .opacity(0.6)
                    }
                    ProgressView()
                        .tint(.white)
                }
            } else {
                ContentUnavailableView(
                    "Image indisponible",
                    systemImage: "photo",
                    description: Text("Impossible de charger cette image.")
                )
                .foregroundStyle(.white)
            }
        }
        .task(id: "\(driveId)-\(file.id)") {
            isLoading = true
            let maxPixels = max(1600, 1400 * displayScale)
            image = await HiresImageStore.shared.displayImage(
                driveId: driveId,
                fileId: file.id,
                maximumPixelSize: maxPixels
            )
            isLoading = false
        }
    }

    private func resetZoom() {
        withAnimation(reduceMotion ? nil : Motion.snappy) {
            scale = 1.0
            lastScale = 1.0
            offset = .zero
            lastOffset = .zero
            onZoomChanged(false)
        }
    }
}
