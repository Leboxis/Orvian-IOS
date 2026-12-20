import SwiftUI

enum ObsidienneAddAction: Equatable {
    case newFolder
    case importPhotos
    case importFiles
}

/// Pont léger entre la barre extensible Obsidienne et l'écran actif
/// (recherche, filtres, ajout de dossier / import).
@Observable
@MainActor
final class ObsidienneDockState {
    var isExpanded = false
    var isAddMenuOpen = false
    var searchRequestCount = 0
    var filterRequestCount = 0
    var pendingAddAction: ObsidienneAddAction?
    var hasActiveFilters = false
    var isSearchOpen = false

    func collapse() {
        isAddMenuOpen = false
        isExpanded = false
    }

    func requestSearch() {
        collapse()
        searchRequestCount += 1
    }

    func requestFilters() {
        collapse()
        filterRequestCount += 1
    }

    func requestAdd(_ action: ObsidienneAddAction) {
        collapse()
        pendingAddAction = action
    }
}

extension EnvironmentValues {
    @Entry var obsidienneDock: ObsidienneDockState? = nil
}

/// Barre d'onglets flottante extensible du style Obsidienne, fidèle à la maquette v2.
///
/// - 56 pt de hauteur, 5 onglets dans l'ordre protégé (`AppTab.presentationOrder`).
/// - Sur iPhone : pilule élastique (onglet actif élargi avec libellé, 4 autres en icône seule)
///   + glissement tactile entre onglets. Sur iPad : les 5 libellés visibles.
/// - À droite : orbe contextuel (`+` sur Accueil, `Filtres` sur Favoris/Tags, masqué sur
///   Réglages/Profil sauf transfert en cours). Au tap, la barre d'onglets se replie en cercle
///   et l'orbe se déploie en carte Liquid Glass (espace + Ajouter / Recherche / Filtres / Vue)
///   avec menu flottant au-dessus de la barre.
struct ObsidienneTabBar: View {
    @Binding var selection: AppTab
    let driveName: String
    let uploadManager: UploadManager
    let downloadService: FileDownloadService
    let dock: ObsidienneDockState
    var onSelect: ((AppTab) -> Void)? = nil
    var onReselect: ((AppTab) -> Void)? = nil
    var onShowUploads: () -> Void

    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled = true
    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    @Namespace private var glassNamespace
    @State private var isScrubbing = false
    @State private var stripWidth: CGFloat = 0
    @State private var lastDragSelection = Date.distantPast

    @ScaledMetric(relativeTo: .caption2) private var barHeight: CGFloat = 56
    private let inset: CGFloat = 4
    private let segmentGap: CGFloat = 8
    private let activeWeight: CGFloat = 2.05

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
        .spring(response: 0.38, dampingFraction: 0.78)
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                accessibilityMenu
            } else {
                VStack(alignment: .trailing, spacing: 10) {
                    if dock.isExpanded && dock.isAddMenuOpen && selection == .home {
                        floatingAddMenu
                            .transition(
                                .asymmetric(
                                    insertion: .scale(scale: 0.78, anchor: .bottomTrailing).combined(with: .opacity),
                                    removal: .scale(scale: 0.84, anchor: .bottomTrailing).combined(with: .opacity)
                                )
                            )
                    }

                    expandableDock
                }
            }
        }
        .animation(Motion.animation(barSpring), value: selection)
        .animation(Motion.animation(barSpring), value: dock.isExpanded)
        .animation(Motion.animation(barSpring), value: dock.isAddMenuOpen)
        .animation(Motion.animation(barSpring), value: showsRightOrb)
        .frame(maxWidth: DS.maxTabBarWidth)
        .padding(.horizontal, 14)
        .sensoryFeedback(.selection, trigger: selection) { oldValue, newValue in
            hapticFeedbackEnabled && oldValue != newValue
        }
        .onChange(of: selection) { _, _ in
            if dock.isExpanded || dock.isAddMenuOpen {
                withAnimation(Motion.animation(barSpring)) {
                    dock.collapse()
                }
            }
        }
    }

    // MARK: - Menu flottant « + » (au-dessus de la barre déployée)

    private var floatingAddMenu: some View {
        VStack(spacing: 4) {
            floatingMenuRow("Nouveau dossier", systemImage: "folder.badge.plus") {
                dock.requestAdd(.newFolder)
            }
            floatingMenuRow("Importer photos / vidéos", systemImage: "photo.on.rectangle.angled") {
                dock.requestAdd(.importPhotos)
            }
            floatingMenuRow("Importer des fichiers", systemImage: "doc.badge.plus") {
                dock.requestAdd(.importFiles)
            }
        }
        .padding(6)
        .frame(width: 244)
        .modifier(ObsidienneGlassSurface(shape: RoundedRectangle(cornerRadius: 24, style: .continuous), opaque: reduceTransparency))
    }

    private func floatingMenuRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button {
            withAnimation(Motion.animation(barSpring)) {
                action()
            }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: systemImage)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(ObsidiennePalette.accent)
                    .frame(width: 28, height: 28)
                    .background(ObsidiennePalette.accentSoft, in: Circle())
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(ObsidiennePalette.accent)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .pressable(0.96)
    }

    // MARK: - Dock Liquid Glass extensible

    private var expandableDock: some View {
        GlassEffectContainer(spacing: segmentGap) {
            HStack(spacing: showsRightOrb || dock.isExpanded ? segmentGap : 0) {
                navigationSegment

                if showsRightOrb || dock.isExpanded {
                    actionSegment
                        .transition(.scale(scale: 0.65).combined(with: .opacity))
                }
            }
        }
    }

    private var navigationSegment: some View {
        ZStack {
            if dock.isExpanded {
                Button {
                    withAnimation(Motion.animation(barSpring)) {
                        dock.collapse()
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
        .frame(maxWidth: dock.isExpanded ? barHeight : .infinity)
        .frame(height: barHeight)
        .modifier(ObsidienneGlassSurface(shape: Capsule(), opaque: reduceTransparency))
    }

    private var tabStrip: some View {
        let tabs = AppTab.presentationOrder
        let innerWidth = max(0, stripWidth - inset * 2)
        let totalWeight = CGFloat(tabs.count - 1) + activeWeight

        return HStack(spacing: 0) {
            ForEach(tabs) { tab in
                let isSelected = selection == tab
                let tabWidth: CGFloat? = (!iPadLayout.isPad && innerWidth > 0)
                    ? innerWidth * ((isSelected ? activeWeight : 1.0) / totalWeight)
                    : nil

                Button {
                    guard Date.now.timeIntervalSince(lastDragSelection) > 0.3 else { return }
                    select(tab)
                } label: {
                    tabLabel(for: tab, isSelected: isSelected)
                        .frame(width: tabWidth, height: barHeight - inset * 2)
                        .frame(maxWidth: tabWidth == nil ? .infinity : nil)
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
                    .font(.system(size: 17, weight: isSelected ? .semibold : .regular))
                    .symbolEffect(.bounce, value: isSelected && !reduceMotion)
                if isSelected {
                    Text(tab.title)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .padding(.horizontal, isSelected ? 8 : 0)
            .foregroundStyle(isSelected ? ObsidiennePalette.accent : Color.secondary)
        }
    }

    @ViewBuilder
    private var activePill: some View {
        if reduceTransparency {
            Capsule().fill(ObsidiennePalette.accentSoft)
        } else {
            Color.clear
                .glassEffect(.regular.interactive(), in: Capsule())
                .glassEffectID("obsidienneActiveTab", in: glassNamespace)
        }
    }

    // MARK: - Orbe contextuel <-> Carte déployée

    private var actionSegment: some View {
        ZStack {
            if dock.isExpanded {
                expandedCard
                    .transition(.scale(scale: 0.84).combined(with: .opacity))
            } else {
                Button {
                    withAnimation(Motion.animation(barSpring)) {
                        dock.isExpanded = true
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
                        if !hasActiveTransfer && selection != .home && dock.hasActiveFilters {
                            Circle()
                                .fill(ObsidiennePalette.accent)
                                .frame(width: 6, height: 6)
                                .offset(x: 11, y: -11)
                        }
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
        .frame(maxWidth: dock.isExpanded ? .infinity : barHeight)
        .frame(height: barHeight)
        .modifier(ObsidienneGlassSurface(shape: Capsule(), opaque: reduceTransparency))
    }

    private var expandedCard: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(expandedTitle)
                    .font(.caption.weight(.semibold))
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
                    dock.collapse()
                    onShowUploads()
                }
            }

            HStack(spacing: 5) {
                if selection == .home {
                    expandedActionButton(
                        systemImage: "plus",
                        label: "Ajouter ou importer",
                        isActive: dock.isAddMenuOpen
                    ) {
                        withAnimation(Motion.animation(barSpring)) {
                            dock.isAddMenuOpen.toggle()
                        }
                    }
                }

                if isBrowserTab {
                    expandedActionButton(
                        systemImage: "magnifyingglass",
                        label: "Rechercher",
                        isActive: dock.isSearchOpen
                    ) {
                        withAnimation(Motion.animation(barSpring)) {
                            dock.requestSearch()
                        }
                    }

                    expandedActionButton(
                        systemImage: "line.3.horizontal.decrease",
                        label: "Filtres",
                        isActive: dock.hasActiveFilters
                    ) {
                        withAnimation(Motion.animation(barSpring)) {
                            dock.requestFilters()
                        }
                    }

                    FilePresentationToggle()
                        .labelStyle(.iconOnly)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ObsidiennePalette.accent)
                        .frame(width: 36, height: 36)
                        .background(ObsidiennePalette.accentSoft, in: Circle())
                        .environment(\.fileBrowserScope, activeBrowserScope)
                }

                if hasActiveTransfer && !isBrowserTab {
                    expandedActionButton(
                        systemImage: "arrow.up.arrow.down",
                        label: "Voir les transferts",
                        isActive: false
                    ) {
                        dock.collapse()
                        onShowUploads()
                    }
                }
            }
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
    }

    private func expandedActionButton(
        systemImage: String,
        label: String,
        isActive: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isActive ? ObsidiennePalette.canvas : ObsidiennePalette.accent)
                .frame(width: 36, height: 36)
                .background(isActive ? ObsidiennePalette.accent : ObsidiennePalette.accentSoft, in: Circle())
        }
        .buttonStyle(.plain)
        .pressable(0.92)
        .accessibilityLabel(label)
    }

    private var rightOrbSymbol: String {
        if hasActiveTransfer && !isBrowserTab { return "arrow.up" }
        switch selection {
        case .home: return "plus"
        case .favorites, .tag: return "line.3.horizontal.decrease"
        default: return "arrow.up"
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
            return count == 1 ? "1 import" : "\(count) imports"
        }
        if uploadManager.isPillVisible {
            return uploadManager.hasFailures ? "Erreur" : "Terminé"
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
