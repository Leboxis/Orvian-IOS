import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Card Actions & Helpers

enum FileCardAction: Equatable {
    case details
    case rename
    case move
    case tags
    case folderColor
    case toggleFavorite
    case download
    case trash
    case restore
    case permanentlyDelete
}

/// Diffère l'ouverture d'un inspecteur/feuille jusqu'à ce que le menu contextuel
/// UIKit ait fini de se refermer pour ne pas redimensionner la carte sous son aperçu.
@MainActor
final class ContextMenuDismissal {
    private var isMenuActive = false
    private var pendingAction: (() -> Void)?

    func begin() {
        isMenuActive = true
        pendingAction = nil
    }

    func perform(_ action: @escaping () -> Void) {
        if isMenuActive {
            pendingAction = action
        } else {
            action()
        }
    }

    func complete() {
        guard isMenuActive else { return }
        isMenuActive = false
        let action = pendingAction
        pendingAction = nil
        action?()
    }
}

/// Alloue exactement 95 % de la largeur de la carte au titre du fichier.
struct CardNameLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let subview = subviews.first else { return .zero }
        let targetWidth = (proposal.width ?? 0) * 0.95
        let measured = subview.sizeThatFits(
            ProposedViewSize(width: targetWidth > 0 ? targetWidth : nil, height: proposal.height)
        )
        return CGSize(width: proposal.width ?? measured.width, height: measured.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let subview = subviews.first else { return }
        let targetWidth = bounds.width * 0.95
        subview.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY),
            anchor: .center,
            proposal: ProposedViewSize(width: targetWidth, height: bounds.height)
        )
    }
}

// MARK: - Grid Card View

struct FileCardView: View {
    let file: DriveFile
    let driveId: Int
    var isTrashed: Bool = false
    var selectionMode: Bool = false
    var isSelected: Bool = false
    var durationText: String? = nil
    var is4K: Bool = false
    var categoriesById: [Int: Category] = [:]
    var onToggleSelection: (() -> Void)? = nil
    var onPresent: (FileCardAction) -> Void = { _ in }
    var action: () -> Void

    @AppStorage("showFileSizes") private var showFileSizes = true
    @AppStorage("showFavoriteStars") private var showFavoriteStars = true
    @AppStorage("defaultFolderColor") private var defaultFolderColor = "#4285F5"
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.mediaZoomNamespace) private var mediaZoomNamespace

    @State private var thumbnail: UIImage?
    @State private var dismissal = ContextMenuDismissal()

    init(
        file: DriveFile,
        driveId: Int,
        isTrashed: Bool = false,
        durationText: String? = nil,
        is4K: Bool = false,
        categoriesById: [Int: Category] = [:],
        onPresent: @escaping (FileCardAction) -> Void = { _ in },
        action: @escaping () -> Void
    ) {
        self.file = file
        self.driveId = driveId
        self.isTrashed = isTrashed
        self.selectionMode = false
        self.isSelected = false
        self.durationText = durationText
        self.is4K = is4K
        self.categoriesById = categoriesById
        self.onToggleSelection = nil
        self.onPresent = onPresent
        self.action = action
    }

    init(
        file: DriveFile,
        driveId: Int,
        isTrashed: Bool = false,
        selectionMode: Bool,
        isSelected: Bool,
        durationText: String? = nil,
        is4K: Bool = false,
        categoriesById: [Int: Category] = [:],
        onToggleSelection: @escaping () -> Void,
        action: @escaping () -> Void
    ) {
        self.file = file
        self.driveId = driveId
        self.isTrashed = isTrashed
        self.selectionMode = selectionMode
        self.isSelected = isSelected
        self.durationText = durationText
        self.is4K = is4K
        self.categoriesById = categoriesById
        self.onToggleSelection = onToggleSelection
        self.onPresent = { _ in }
        self.action = action
    }

    private var displayThumbnail: UIImage? {
        thumbnail ?? (file.fileKind.supportsThumbnail
                      ? ThumbnailProvider.shared.cachedMemoryThumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed)
                      : nil)
    }

    private var folderTint: Color {
        Color(hex: file.color) ?? Color(hex: defaultFolderColor) ?? FileKind.folder.tint
    }

    private var resolvedTags: [Category] {
        (file.categories ?? []).compactMap { categoriesById[$0.categoryId] }
    }

    var body: some View {
        VStack(alignment: .center, spacing: 6) {
            thumbnailWell
                .overlay {
                    CardTouchOverlay(
                        file: file,
                        isTrashed: isTrashed,
                        selectionMode: selectionMode,
                        isSelected: isSelected,
                        isEnabled: isEnabled,
                        dismissal: dismissal,
                        onTap: {
                            if selectionMode {
                                onToggleSelection?()
                            } else {
                                action()
                            }
                        },
                        onPresent: onPresent
                    )
                }

            CardNameLayout {
                Text(file.name)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(OrvianTheme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(maxWidth: .infinity)
            }

            if showFileSizes || !resolvedTags.isEmpty {
                metadataFooter
            }
        }
        .frame(minWidth: 44, minHeight: 44)
        .opacity(isEnabled ? 1 : 0.45)
        .hoverEffect(.lift)
        .task(id: "\(driveId)-\(file.id)-\(isTrashed)") {
            guard file.fileKind.supportsThumbnail else { return }
            if let cached = ThumbnailProvider.shared.cachedMemoryThumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed) {
                thumbnail = cached
                return
            }
            if let loaded = await ThumbnailProvider.shared.thumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed) {
                thumbnail = loaded
            }
        }
    }

    @ViewBuilder
    private var thumbnailWell: some View {
        let base = ZStack {
            RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous)
                .fill(file.isDirectory ? folderTint.opacity(colorScheme == .dark ? 0.16 : 0.10) : OrvianTheme.recessedSurface)

            if let image = displayThumbnail {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                    .clipped()
            } else if file.isDirectory {
                Image(systemName: "folder.fill")
                    .font(.system(size: 36, weight: .semibold))
                    .foregroundStyle(folderTint)
            } else {
                VStack(spacing: 4) {
                    Image(systemName: file.fileKind.symbolName)
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(file.fileKind.tint)
                    if let ext = file.fileExtension, !ext.isEmpty {
                        Text(ext.uppercased())
                            .font(.caption2.weight(.semibold).monospaced())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                            .lineLimit(1)
                    }
                }
                .padding(8)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous)
                .strokeBorder(
                    isSelected ? OrvianTheme.accent : OrvianTheme.hairline,
                    lineWidth: isSelected ? 2.5 : 0.75
                )
        )
        .overlay(alignment: .topTrailing) {
            topRightBadge
        }
        .overlay(alignment: .bottomTrailing) {
            bottomRightVideoBadge
        }
        .overlay(alignment: .bottomLeading) {
            if showFavoriteStars && file.isFavorite == true && !selectionMode {
                Image(systemName: "star.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(OrvianTheme.favorite)
                    .padding(5)
                    .background(.ultraThinMaterial, in: Circle())
                    .padding(6)
            }
        }

        if let mediaZoomNamespace, (file.isImage || file.isVideo) {
            base.matchedTransitionSource(id: file.id, in: mediaZoomNamespace)
        } else {
            base
        }
    }

    @ViewBuilder
    private var topRightBadge: some View {
        if selectionMode {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 21, weight: .semibold))
                .foregroundStyle(isSelected ? OrvianTheme.accent : Color.white)
                .shadow(color: Color.black.opacity(0.35), radius: 2, y: 1)
                .padding(7)
        }
    }

    @ViewBuilder
    private var bottomRightVideoBadge: some View {
        if file.isVideo && !selectionMode {
            HStack(spacing: 4) {
                if is4K {
                    Text("4K")
                        .font(.system(size: 9.5, weight: .bold))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(Color.white.opacity(0.22), in: Capsule())
                }
                if let durationText {
                    Text(durationText)
                        .font(.caption2.weight(.semibold).monospacedDigit())
                } else {
                    Image(systemName: "play.fill")
                        .font(.system(size: 9.5, weight: .bold))
                }
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Color.black.opacity(0.68), in: Capsule())
            .padding(6)
        }
    }

    private var metadataFooter: some View {
        HStack(spacing: 5) {
            if !resolvedTags.isEmpty {
                HStack(spacing: 3) {
                    ForEach(resolvedTags.prefix(3)) { tag in
                        Circle()
                            .fill(Color(hex: tag.color) ?? OrvianTheme.accent)
                            .frame(width: 6, height: 6)
                    }
                }
            }
            if showFileSizes, !file.isDirectory, file.size != nil {
                Text(ByteFormatter.format(file.size))
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(OrvianTheme.inkSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - List Row View

struct FileListRowView: View {
    let file: DriveFile
    let driveId: Int
    var isTrashed: Bool = false
    var selectionMode: Bool = false
    var isSelected: Bool = false
    var durationText: String? = nil
    var categoriesById: [Int: Category] = [:]
    var onToggleSelection: (() -> Void)? = nil
    var onPresent: (FileCardAction) -> Void = { _ in }
    var action: () -> Void

    @AppStorage("showFileSizes") private var showFileSizes = true
    @AppStorage("showFavoriteStars") private var showFavoriteStars = true
    @AppStorage("defaultFolderColor") private var defaultFolderColor = "#4285F5"
    @Environment(\.isEnabled) private var isEnabled

    @State private var thumbnail: UIImage?
    @State private var dismissal = ContextMenuDismissal()

    private var displayThumbnail: UIImage? {
        thumbnail ?? (file.fileKind.supportsThumbnail
                      ? ThumbnailProvider.shared.cachedMemoryThumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed)
                      : nil)
    }

    private var folderTint: Color {
        Color(hex: file.color) ?? Color(hex: defaultFolderColor) ?? FileKind.folder.tint
    }

    private var resolvedTags: [Category] {
        (file.categories ?? []).compactMap { categoriesById[$0.categoryId] }
    }

    var body: some View {
        HStack(spacing: OrvianSpacing.sm) {
            if selectionMode {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? OrvianTheme.accent : OrvianTheme.inkTertiary)
            }

            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(file.isDirectory ? folderTint.opacity(0.14) : OrvianTheme.recessedSurface)
                if let image = displayThumbnail {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                } else {
                    Image(systemName: file.fileKind.symbolName)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(file.isDirectory ? folderTint : file.fileKind.tint)
                }
            }
            .frame(width: 48, height: 48)

            VStack(alignment: .leading, spacing: 3) {
                Text(file.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(OrvianTheme.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: 6) {
                    Text(file.fileKind.label)
                    if showFileSizes, !file.isDirectory, file.size != nil {
                        Text("·")
                        Text(ByteFormatter.format(file.size))
                    }
                    if let durationText {
                        Text("·")
                        Text(durationText)
                    }
                    if !resolvedTags.isEmpty {
                        HStack(spacing: 3) {
                            ForEach(resolvedTags.prefix(3)) { tag in
                                Circle()
                                    .fill(Color(hex: tag.color) ?? OrvianTheme.accent)
                                    .frame(width: 6, height: 6)
                            }
                        }
                    }
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(OrvianTheme.inkSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: 8)

            if showFavoriteStars && file.isFavorite == true {
                Image(systemName: "star.fill")
                    .font(.caption)
                    .foregroundStyle(OrvianTheme.favorite)
            }

            if file.isDirectory && !selectionMode {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(OrvianTheme.inkTertiary)
            }
        }
        .padding(.horizontal, OrvianSpacing.sm)
        .padding(.vertical, 8)
        .frame(minHeight: 62)
        .orvianCard(cornerRadius: OrvianRadius.tile)
        .overlay {
            CardTouchOverlay(
                file: file,
                isTrashed: isTrashed,
                selectionMode: selectionMode,
                isSelected: isSelected,
                isEnabled: isEnabled,
                dismissal: dismissal,
                onTap: {
                    if selectionMode {
                        onToggleSelection?()
                    } else {
                        action()
                    }
                },
                onPresent: onPresent
            )
        }
        .opacity(isEnabled ? 1 : 0.45)
        .hoverEffect(.highlight)
        .task(id: "\(driveId)-\(file.id)-\(isTrashed)") {
            guard file.fileKind.supportsThumbnail else { return }
            if let cached = ThumbnailProvider.shared.cachedMemoryThumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed) {
                thumbnail = cached
                return
            }
            if let loaded = await ThumbnailProvider.shared.thumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed) {
                thumbnail = loaded
            }
        }
    }
}

// MARK: - UIKit Touch, Context Menu & Accessibility Overlay

private struct CardTouchOverlay: UIViewRepresentable {
    let file: DriveFile
    let isTrashed: Bool
    let selectionMode: Bool
    let isSelected: Bool
    let isEnabled: Bool
    let dismissal: ContextMenuDismissal
    let onTap: () -> Void
    let onPresent: (FileCardAction) -> Void

    func makeUIView(context: Context) -> CardOverlayButton {
        let button = CardOverlayButton(type: .custom)
        button.backgroundColor = .clear
        button.showsTouchWhenHighlighted = false
        button.adjustsImageWhenHighlighted = false
        button.addTarget(context.coordinator, action: #selector(Coordinator.handleTap), for: .touchUpInside)
        let interaction = UIContextMenuInteraction(delegate: context.coordinator)
        button.addInteraction(interaction)
        context.coordinator.interaction = interaction
        update(button: button, coordinator: context.coordinator)
        return button
    }

    func updateUIView(_ button: CardOverlayButton, context: Context) {
        update(button: button, coordinator: context.coordinator)
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(
            file: file,
            isTrashed: isTrashed,
            selectionMode: selectionMode,
            dismissal: dismissal,
            onTap: onTap,
            onPresent: onPresent
        )
    }

    private func update(button: CardOverlayButton, coordinator: Coordinator) {
        coordinator.file = file
        coordinator.isTrashed = isTrashed
        coordinator.selectionMode = selectionMode
        coordinator.onTap = onTap
        coordinator.onPresent = onPresent

        button.backgroundColor = .clear
        button.isEnabled = isEnabled
        button.isAccessibilityElement = true
        button.accessibilityLabel = file.name
        button.accessibilityTraits = selectionMode && isSelected ? [.button, .selected] : [.button]

        if selectionMode {
            button.accessibilityCustomActions = []
            if let interaction = coordinator.interaction, button.interactions.contains(where: { $0 === interaction }) {
                button.removeInteraction(interaction)
            }
        } else {
            if let interaction = coordinator.interaction, !button.interactions.contains(where: { $0 === interaction }) {
                button.addInteraction(interaction)
            }
            var actions: [UIAccessibilityCustomAction] = [
                UIAccessibilityCustomAction(name: "Détails") { _ in
                    onPresent(.details)
                    return true
                }
            ]
            if isTrashed {
                actions.append(UIAccessibilityCustomAction(name: "Restaurer") { _ in
                    onPresent(.restore)
                    return true
                })
                actions.append(UIAccessibilityCustomAction(name: "Supprimer définitivement") { _ in
                    onPresent(.permanentlyDelete)
                    return true
                })
            } else {
                actions.append(UIAccessibilityCustomAction(name: "Renommer") { _ in
                    onPresent(.rename)
                    return true
                })
                actions.append(UIAccessibilityCustomAction(name: file.isFavorite == true ? "Retirer des favoris" : "Ajouter aux favoris") { _ in
                    onPresent(.toggleFavorite)
                    return true
                })
                actions.append(UIAccessibilityCustomAction(name: "Tags") { _ in
                    onPresent(.tags)
                    return true
                })
                actions.append(UIAccessibilityCustomAction(name: "Déplacer") { _ in
                    onPresent(.move)
                    return true
                })
                actions.append(UIAccessibilityCustomAction(name: "Mettre à la corbeille") { _ in
                    onPresent(.trash)
                    return true
                })
            }
            button.accessibilityCustomActions = actions
        }
    }

    final class CardOverlayButton: UIButton {
        override var isHighlighted: Bool {
            didSet {
                backgroundColor = .clear
            }
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIContextMenuInteractionDelegate {
        var file: DriveFile
        var isTrashed: Bool
        var selectionMode: Bool
        let dismissal: ContextMenuDismissal
        var onTap: () -> Void
        var onPresent: (FileCardAction) -> Void
        weak var interaction: UIContextMenuInteraction?

        init(
            file: DriveFile,
            isTrashed: Bool,
            selectionMode: Bool,
            dismissal: ContextMenuDismissal,
            onTap: @escaping () -> Void,
            onPresent: @escaping (FileCardAction) -> Void
        ) {
            self.file = file
            self.isTrashed = isTrashed
            self.selectionMode = selectionMode
            self.dismissal = dismissal
            self.onTap = onTap
            self.onPresent = onPresent
        }

        @objc func handleTap() {
            onTap()
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            configurationForMenuAtLocation location: CGPoint
        ) -> UIContextMenuConfiguration? {
            guard !selectionMode else { return nil }
            interaction.view?.backgroundColor = .clear
            return UIContextMenuConfiguration(identifier: nil, previewProvider: nil) { [weak self] _ in
                self?.buildMenu()
            }
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            previewForHighlightingMenuWithConfiguration configuration: UIContextMenuConfiguration
        ) -> UITargetedPreview? {
            guard let view = interaction.view else { return nil }
            let parameters = UIPreviewParameters()
            parameters.backgroundColor = .clear
            parameters.shadowPath = UIBezierPath()
            return UITargetedPreview(view: view, parameters: parameters)
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            willDisplayMenuFor configuration: UIContextMenuConfiguration,
            animator: (any UIContextMenuInteractionAnimating)?
        ) {
            dismissal.begin()
        }

        func contextMenuInteraction(
            _ interaction: UIContextMenuInteraction,
            willEndFor configuration: UIContextMenuConfiguration,
            animator: (any UIContextMenuInteractionAnimating)?
        ) {
            if let animator {
                animator.addCompletion { [dismissal] in
                    dismissal.complete()
                }
            } else {
                dismissal.complete()
            }
        }

        private func buildMenu() -> UIMenu {
            if isTrashed {
                let restore = UIAction(title: "Restaurer", image: UIImage(systemName: "arrow.uturn.backward")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.restore) }
                }
                let details = UIAction(title: "Détails", image: UIImage(systemName: "info.circle")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.details) }
                }
                let delete = UIAction(
                    title: "Supprimer définitivement",
                    image: UIImage(systemName: "trash"),
                    attributes: .destructive
                ) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.permanentlyDelete) }
                }
                return UIMenu(children: [restore, details, delete])
            }

            var primary: [UIAction] = [
                UIAction(title: "Détails", image: UIImage(systemName: "info.circle")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.details) }
                },
                UIAction(
                    title: file.isFavorite == true ? "Retirer des favoris" : "Ajouter aux favoris",
                    image: UIImage(systemName: file.isFavorite == true ? "star.slash" : "star")
                ) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.toggleFavorite) }
                },
                UIAction(title: "Tags", image: UIImage(systemName: "tag")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.tags) }
                }
            ]

            if !file.isDirectory {
                primary.append(UIAction(title: "Partager / Télécharger", image: UIImage(systemName: "square.and.arrow.up")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.download) }
                })
            }

            var editActions: [UIAction] = [
                UIAction(title: "Renommer", image: UIImage(systemName: "pencil")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.rename) }
                },
                UIAction(title: "Déplacer", image: UIImage(systemName: "folder")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.move) }
                }
            ]
            if file.isDirectory {
                editActions.append(UIAction(title: "Couleur du dossier", image: UIImage(systemName: "paintpalette")) { [weak self] _ in
                    self?.dismissal.perform { self?.onPresent(.folderColor) }
                })
            }

            let trashAction = UIAction(
                title: "Mettre à la corbeille",
                image: UIImage(systemName: "trash"),
                attributes: .destructive
            ) { [weak self] _ in
                self?.dismissal.perform { self?.onPresent(.trash) }
            }

            return UIMenu(children: [
                UIMenu(options: .displayInline, children: primary),
                UIMenu(options: .displayInline, children: editActions),
                UIMenu(options: .displayInline, children: [trashAction])
            ])
        }
    }
}
