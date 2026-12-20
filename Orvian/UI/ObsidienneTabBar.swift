import SwiftUI

/// Barre d'onglets flottante extensible du style Obsidienne.
///
/// Inspirée d'une barre Liquid Glass extensible :
/// - À gauche, la capsule des 5 onglets dans l'ordre protégé (`AppTab.presentationOrder`),
///   avec pilule élastique sur iPhone (libellé sur l'onglet actif) et glissement tactile.
/// - À droite, un orbe contextuel (espace / transferts / présentation) qui se déploie
///   en carte Liquid Glass horizontale pendant que la barre d'onglets se replie en pilule ronde.
struct ObsidienneTabBar: View {
    @Binding var selection: AppTab
    let driveName: String
    let uploadManager: UploadManager
    let downloadService: FileDownloadService
    var onSelect: ((AppTab) -> Void)? = nil
    var onReselect: ((AppTab) -> Void)? = nil
    var onShowUploads: () -> Void

    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled = true
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Namespace private var glassNamespace
    @State private var isExpanded = false
    @State private var isScrubbing = false
    @State private var stripWidth: CGFloat = 0
    @State private var lastDragSelection = Date.distantPast

    @ScaledMetric(relativeTo: .caption2) private var barHeight: CGFloat = 56
    private let inset: CGFloat = 4
    private let segmentGap: CGFloat = 8

    private var hasActiveTransfer: Bool {
        downloadService.isDownloading || uploadManager.isPillVisible
    }

    private var isBrowserTab: Bool {
        selection == .home || selection == .favorites || selection == .tag
    }

    private var showsRightOrb: Bool {
        isBrowserTab || hasActiveTransfer
    }

    private var activeBrowserScope: FileBrowserScope {
        switch selection {
        case .favorites: return .favorites
        case .tag: return .tag
        default: return .home
        }
    }

    private var barSpring: Animation {
        .spring(response: 0.36, dampingFraction: 0.80)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityMenu
            } else {
                expandableDock
            }
        }
        .animation(Motion.animation(barSpring), value: selection)
        .animation(Motion.animation(barSpring), value: isExpanded)
        .animation(Motion.animation(barSpring), value: showsRightOrb)
        .frame(maxWidth: DS.maxTabBarWidth)
        .padding(.horizontal, 14)
        .sensoryFeedback(.selection, trigger: selection) { oldValue, newValue in
            hapticFeedbackEnabled && oldValue != newValue
        }
        .onChange(of: selection) { _, _ in
            if isExpanded { isExpanded = false }
        }
    }

    // MARK: - Dock Liquid Glass extensible

    private var expandableDock: some View {
        GlassEffectContainer(spacing: segmentGap) {
            HStack(spacing: showsRightOrb || isExpanded ? segmentGap : 0) {
                navigationSegment

                if showsRightOrb || isExpanded {
                    actionSegment
                        .transition(.scale(scale: 0.65).combined(with: .opacity))
                }
            }
        }
    }

    private var navigationSegment: some View {
        ZStack {
            if isExpanded {
                Button {
                    withAnimation(Motion.animation(barSpring)) {
                        isExpanded = false
                    }
                } label: {
                    Image(systemName: selection.symbolName(selected: true))
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(ObsidiennePalette.accent)
                        .frame(width: barHeight, height: barHeight)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .pressable(0.92)
                .accessibilityLabel("Afficher les onglets")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            } else {
                tabStrip
                    .transition(.scale(scale: 0.78).combined(with: .opacity))
            }
        }
        .frame(maxWidth: isExpanded ? barHeight : .infinity)
        .frame(height: barHeight)
        .modifier(ObsidienneGlassSurface(shape: Capsule(), opaque: reduceTransparency))
    }

    private var tabStrip: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.presentationOrder) { tab in
                let isSelected = selection == tab
                Button {
                    guard Date.now.timeIntervalSince(lastDragSelection) > 0.3 else { return }
                    select(tab)
                } label: {
                    tabLabel(for: tab, isSelected: isSelected)
                        .frame(maxWidth: .infinity)
                        .frame(height: barHeight - inset * 2)
                        .background {
                            if isSelected {
                                activePill
                                    .scaleEffect(
                                        x: isScrubbing && !reduceMotion ? 1.06 : 1.0,
                                        y: isScrubbing && !reduceMotion ? 0.94 : 1.0
                                    )
                            }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .pressable(0.95)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(inset)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if abs(stripWidth - newWidth) > 0.5 { stripWidth = newWidth }
        }
        .simultaneousGesture(barDrag)
    }

    @ViewBuilder
    private func tabLabel(for tab: AppTab, isSelected: Bool) -> some View {
        if iPadLayout.isPad {
            VStack(spacing: 2) {
                Image(systemName: tab.symbolName(selected: isSelected))
                    .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                    .symbolEffect(.bounce, value: isSelected && !reduceMotion)
                Text(tab.title)
                    .font(.caption2.weight(isSelected ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? ObsidiennePalette.accent : Color.secondary)
        } else {
            HStack(spacing: isSelected ? 5 : 0) {
                Image(systemName: tab.symbolName(selected: isSelected))
                    .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                    .symbolEffect(.bounce, value: isSelected && !reduceMotion)
                if isSelected {
                    Text(tab.title)
                        .font(.caption2.weight(.semibold))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .padding(.horizontal, isSelected ? 10 : 0)
            .foregroundStyle(isSelected ? ObsidiennePalette.accent : Color.secondary)
        }
    }

    @ViewBuilder
    private var activePill: some View {
        if reduceTransparency {
            Capsule().fill(ObsidiennePalette.accentSoft)
        } else {
            Capsule()
                .fill(ObsidiennePalette.accentSoft)
                .overlay {
                    Capsule()
                        .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.75)
                }
                .glassEffect(.regular.interactive(), in: Capsule())
                .glassEffectID("obsidienneActiveTab", in: glassNamespace)
        }
    }

    // MARK: - Orbe contextuel <-> Carte déployée

    private var actionSegment: some View {
        ZStack {
            if isExpanded {
                expandedCard
                    .transition(.scale(scale: 0.82).combined(with: .opacity))
            } else {
                Button {
                    withAnimation(Motion.animation(barSpring)) {
                        isExpanded = true
                    }
                } label: {
                    ZStack {
                        if hasActiveTransfer {
                            Circle()
                                .stroke(Color.white.opacity(0.16), lineWidth: 2)
                                .padding(7)
                            Circle()
                                .trim(from: 0, to: max(0.15, transferProgress))
                                .stroke(DS.Status.okInk, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                                .padding(7)
                        }
                        Image(systemName: rightOrbSymbol)
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(ObsidiennePalette.accent)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .frame(width: barHeight, height: barHeight)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .pressable(0.92)
                .accessibilityLabel(hasActiveTransfer ? "Suivi des transferts" : "Actions rapides")
                .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(maxWidth: isExpanded ? .infinity : barHeight)
        .frame(height: barHeight)
        .modifier(ObsidienneGlassSurface(shape: Capsule(), opaque: reduceTransparency))
    }

    private var expandedCard: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(expandedTitle)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ObsidiennePalette.accent)
                    .lineLimit(1)
                Text(expandedSubtitle)
                    .font(.caption2)
                    .foregroundStyle(hasActiveTransfer ? DS.Status.okInk : Color.secondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture {
                if hasActiveTransfer {
                    isExpanded = false
                    onShowUploads()
                }
            }

            HStack(spacing: 6) {
                if isBrowserTab {
                    FilePresentationToggle()
                        .labelStyle(.iconOnly)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(ObsidiennePalette.accent)
                        .frame(width: 38, height: 38)
                        .background(ObsidiennePalette.accentSoft, in: Circle())
                        .environment(\.fileBrowserScope, activeBrowserScope)
                }

                if hasActiveTransfer {
                    Button {
                        isExpanded = false
                        onShowUploads()
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DS.Status.okInk)
                            .frame(width: 38, height: 38)
                            .background(DS.Status.okFill, in: Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Voir les transferts")
                }

                Button {
                    withAnimation(Motion.animation(barSpring)) {
                        isExpanded = false
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(ObsidiennePalette.accent)
                        .frame(width: 38, height: 38)
                        .background(ObsidiennePalette.accentSoft, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Replier")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 9)
    }

    private var rightOrbSymbol: String {
        if hasActiveTransfer { return "arrow.up" }
        switch selection {
        case .home: return "square.grid.2x2"
        case .favorites, .tag: return "slider.horizontal.3"
        default: return "ellipsis"
        }
    }

    private var transferProgress: CGFloat {
        if downloadService.isDownloading {
            return CGFloat(downloadService.progress)
        }
        return CGFloat(uploadManager.overallProgress)
    }

    private var expandedTitle: String {
        if downloadService.isDownloading {
            return downloadService.downloadingFileName ?? "Téléchargement"
        }
        if uploadManager.activeTasksCount > 0 {
            let count = uploadManager.activeTasksCount
            return count == 1 ? "1 import en cours" : "\(count) imports en cours"
        }
        if uploadManager.isPillVisible {
            return uploadManager.hasFailures ? "Erreur de transfert" : "Import terminé"
        }
        return driveName.isEmpty ? "Mon espace" : driveName
    }

    private var expandedSubtitle: String {
        if downloadService.isDownloading {
            return "\(Int((downloadService.progress * 100).rounded())) %"
        }
        if uploadManager.activeTasksCount > 0 {
            return "\(Int((uploadManager.overallProgress * 100).rounded())) %"
        }
        return selection.title
    }

    // MARK: - Glissement tactile sur les 5 onglets

    private var barDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard abs(value.location.x - value.startLocation.x) >= 8,
                      stripWidth > 0 else { return }
                isScrubbing = true
                lastDragSelection = .now
                let tabs = AppTab.presentationOrder
                let itemWidth = stripWidth / CGFloat(tabs.count)
                let index = min(tabs.count - 1, max(0, Int(value.location.x / itemWidth)))
                let tab = tabs[index]
                if tab != selection { select(tab) }
            }
            .onEnded { _ in
                isScrubbing = false
            }
    }

    private func select(_ tab: AppTab) {
        if selection == tab {
            onReselect?(tab)
        } else {
            onSelect?(tab)
            withAnimation(Motion.animation(barSpring)) {
                selection = tab
            }
        }
    }

    // MARK: - Repli accessibilité (tailles de texte maximales)

    private var accessibilityMenu: some View {
        Menu {
            ForEach(AppTab.presentationOrder) { tab in
                Button { select(tab) } label: {
                    if selection == tab {
                        Label(tab.title, systemImage: "checkmark")
                    } else {
                        Label(tab.title, systemImage: tab.symbolName(selected: false))
                    }
                }
            }
        } label: {
            HStack {
                Label(selection.title, systemImage: selection.symbolName(selected: true))
                Spacer(minLength: 8)
                Text("Onglets")
                Image(systemName: "chevron.up.chevron.down")
            }
            .font(.body)
            .foregroundStyle(ObsidiennePalette.accent)
            .padding(14)
            .frame(minHeight: 44)
            .background(ObsidiennePalette.card, in: RoundedRectangle(cornerRadius: DS.panelRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: DS.panelRadius, style: .continuous)
                    .strokeBorder(ObsidiennePalette.control, lineWidth: 1)
            }
        }
        .accessibilityLabel("Navigation, \(selection.title)")
        .accessibilityHint("Choisir un onglet")
    }
}

private struct ObsidienneGlassSurface<S: InsettableShape>: ViewModifier {
    let shape: S
    let opaque: Bool

    func body(content: Content) -> some View {
        if opaque {
            content
                .background(ObsidiennePalette.card, in: shape)
                .overlay {
                    shape.strokeBorder(ObsidiennePalette.control, lineWidth: 1)
                }
        } else {
            content
                .glassEffect(.regular.interactive(), in: shape)
                .overlay {
                    shape.strokeBorder(ObsidiennePalette.hairline, lineWidth: 0.75)
                }
        }
    }
}
