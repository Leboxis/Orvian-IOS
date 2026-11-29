import SwiftUI

/// Barre flottante extensible Liquid Glass des cinq onglets dans leur ordre protégé.
/// Utilisée par le style iPhone « barre flottante » et par l'option iPad « barre en bas » ;
/// les coques natives utilisent la barre système.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    /// Appelé au toucher d'un onglet différent, juste avant sa sélection.
    var onSelect: ((AppTab) -> Void)? = nil
    var onReselect: ((AppTab) -> Void)? = nil

    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var selectionGlass

    @State private var rowWidth: CGFloat = 358
    @State private var stripWidth: CGFloat = 0
    @State private var lastDragSelection = Date.distantPast
    @State private var barState = ExpandableTabBarState()
    @State private var expansionProgress: CGFloat = 0
    @State private var focusProgress: CGFloat = 0
    @State private var menuProgress: CGFloat = 0

    private let spacing: CGFloat = ExpandableBarTokens.glassSpacing
    private var groupedTabs: [AppTab] {
        [.settings, .tag, .home, .favorites, .profile]
    }

    var body: some View {
        let palette = ExpandablePalette.resolve(colorScheme)
        Group {
            if dynamicTypeSize.isAccessibilitySize {
                Menu {
                    ForEach(AppTab.presentationOrder) { tab in
                        Button { select(tab) } label: {
                            Label(tab.title, systemImage: selection == tab ? "checkmark" : tab.symbol)
                        }
                    }
                } label: {
                    HStack {
                        Label(selection.title, systemImage: selection.symbol)
                        Spacer(minLength: 8)
                        Text("Onglets")
                        Image(systemName: "chevron.up.chevron.down")
                    }
                    .font(.body)
                    .padding(16)
                    .frame(minHeight: 44)
                    .background(Color(uiColor: .systemBackground), in: RoundedRectangle(cornerRadius: DS.panelRadius))
                }
                .accessibilityLabel("Navigation, \(selection.title)")
                .accessibilityHint("Choisir un onglet")
            } else {
                regularBar(palette: palette)
            }
        }
        .animation(Motion.animation(.spring(response: 0.35, dampingFraction: 0.75)), value: selection)
        .frame(maxWidth: DS.maxTabBarWidth)
        .padding(.horizontal, ExpandableBarTokens.horizontalInset)
        .sensoryFeedback(.selection, trigger: selection) { oldValue, newValue in
            hapticFeedbackEnabled && oldValue != newValue
        }
    }

    private func regularBar(palette: ExpandablePalette) -> some View {
        let layout = ExpandableBarLayout.resolve(rowWidth: rowWidth)

        return GlassEffectContainer(spacing: spacing) {
            ZStack(alignment: .topLeading) {
                NavigationSegment(
                    expansion: expansionProgress,
                    layout: layout,
                    mode: barState.mode,
                    activeTab: selection,
                    palette: palette,
                    reduceTransparency: reduceTransparency,
                    onCollapse: { dispatch(.collapse) }
                ) { availableStripWidth in
                    tabStrip(width: availableStripWidth, showsTitle: layout.showsTabLabels, palette: palette)
                }

                AccessoryGlass(
                    expansion: expansionProgress,
                    layout: layout,
                    mode: barState.mode,
                    reduceTransparency: reduceTransparency,
                    onPress: { dispatch(.open(.workspace)) }
                )

                WorkspaceSegment(
                    expansion: expansionProgress,
                    focus: focusProgress,
                    layout: layout,
                    mode: barState.mode,
                    palette: palette,
                    reduceTransparency: reduceTransparency,
                    onPress: { dispatch(.open(.workspace)) }
                )

                ProfileSegment(
                    expansion: expansionProgress,
                    focus: focusProgress,
                    layout: layout,
                    mode: barState.mode,
                    presence: barState.presence,
                    isMenuOpen: barState.isMenuOpen,
                    palette: palette,
                    reduceTransparency: reduceTransparency,
                    onPress: { dispatch(.open(.profile)) },
                    onToggleMenu: { dispatch(.toggleMenu) }
                )
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: ExpandableBarTokens.barHeight)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                if abs(rowWidth - newWidth) > 0.5, newWidth > 0 { rowWidth = newWidth }
            }
        }
        .background(alignment: .bottomTrailing) {
            StatusGooLayer(
                progress: menuProgress,
                palette: palette
            )
            .offset(x: GooGeometry.gooPadding, y: GooGeometry.gooPadding)
        }
        .background {
            if barState.mode != .collapsed {
                Color.black.opacity(0.001)
                    .frame(width: 2400, height: 2400)
                    .contentShape(Rectangle())
                    .onTapGesture { dispatch(.dismiss) }
                    .accessibilityLabel("Fermer")
                    .accessibilityAddTraits(.isButton)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            StatusMenuPanel(
                progress: menuProgress,
                isOpen: barState.isMenuOpen,
                presence: barState.presence,
                palette: palette,
                onSelect: { next in dispatch(.selectPresence(next)) }
            )
            .offset(x: GooGeometry.gooPadding, y: GooGeometry.gooPadding)
        }
        .accessibilityAction(.escape) {
            if barState.mode != .collapsed {
                dispatch(.dismiss)
            }
        }
    }

    private func tabStrip(width: CGFloat, showsTitle: Bool, palette: ExpandablePalette) -> some View {
        HStack(spacing: 0) {
            ForEach(AppTab.presentationOrder) { tab in
                ExpandableTabButton(
                    tab: tab,
                    isSelected: selection == tab,
                    height: ExpandableBarTokens.tabStripHeight,
                    showsTitle: showsTitle,
                    palette: palette
                ) {
                    guard Date.now.timeIntervalSince(lastDragSelection) > 0.3 else { return }
                    select(tab)
                }
                .background {
                    if selection == tab {
                        selectionBubble(palette: palette)
                    }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if abs(stripWidth - newWidth) > 0.5 { stripWidth = newWidth }
        }
        .simultaneousGesture(barDrag)
        .frame(width: width, height: ExpandableBarTokens.tabStripHeight)
    }

    @ViewBuilder
    private func selectionBubble(palette: ExpandablePalette) -> some View {
        if reduceTransparency {
            Capsule().fill(.primary.opacity(0.10))
        } else {
            Color.clear
                .glassEffect(.regular.interactive(), in: Capsule())
                .glassEffectID("activeTab", in: selectionGlass)
                .overlay {
                    Capsule().fill(palette.tabSelection)
                        .allowsHitTesting(false)
                }
        }
    }

    /// Glisse d'un onglet à l'autre sans attendre le relâchement. Le seuil
    /// interne laisse les appuis simples aux boutons ; seuls les vrais
    /// déplacements changent la sélection.
    private var barDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard barState.mode == .collapsed,
                      abs(value.location.x - value.startLocation.x) >= 8,
                      stripWidth > 0 else { return }
                lastDragSelection = .now
                let itemWidth = stripWidth / CGFloat(groupedTabs.count)
                let index = min(groupedTabs.count - 1,
                                max(0, Int(value.location.x / itemWidth)))
                let tab = groupedTabs[index]
                if tab != selection { select(tab) }
            }
    }

    private func dispatch(_ action: ExpandableTabBarAction) {
        let previousMode = barState.mode
        let previousMenuOpen = barState.isMenuOpen
        barState.apply(action)
        if barState.mode != previousMode || action == .collapse || action == .dismiss {
            withAnimation(Motion.animation(ExpandableBarTokens.barSpring)) {
                expansionProgress = barState.mode == .collapsed ? 0 : 1
                if barState.mode != .collapsed {
                    focusProgress = barState.mode == .profile ? 1 : 0
                }
            }
        }
        if barState.isMenuOpen != previousMenuOpen {
            let spring = barState.isMenuOpen
                ? ExpandableBarTokens.menuOpenSpring
                : ExpandableBarTokens.menuCloseSpring
            withAnimation(Motion.animation(spring)) {
                menuProgress = barState.isMenuOpen ? 1 : 0
            }
        }
    }

    private func select(_ tab: AppTab) {
        if selection == tab {
            onReselect?(tab)
        } else {
            onSelect?(tab)
            selection = tab
        }
    }
}

/// Onglets de l'application, de gauche à droite dans la barre.
enum AppTab: String, CaseIterable, Identifiable {
    static let presentationOrder: [AppTab] = [.settings, .tag, .home, .favorites, .profile]
    case settings
    case tag
    case home
    case favorites
    case profile

    var id: String { rawValue }

    var title: String {
        switch self {
        case .settings: return "Réglages"
        case .tag: return "Tags"
        case .home: return "Accueil"
        case .favorites: return "Favoris"
        case .profile: return "Profil"
        }
    }

    /// Rétention manuelle de la coque iPad à barre basse : les onglets
    /// conservés gardent leurs données et leur position de défilement.
    /// Profil et Réglages y sont recréés à chaque visite — leur contenu est
    /// peu coûteux à reconstruire et le gain de mémoire vaut le coup. Les
    /// coques natives laissent `TabView` gérer cette rétention.
    var isKeptAlive: Bool {
        switch self {
        case .home, .favorites, .tag: return true
        case .settings, .profile: return false
        }
    }

    var symbol: String {
        switch self {
        case .settings: return "slider.horizontal.3"
        case .tag: return "tag"
        case .home: return "house.fill"
        case .favorites: return "star"
        case .profile: return "person.crop.circle"
        }
    }

    var symbolFilled: String {
        switch self {
        case .settings: return "slider.horizontal.3"
        case .tag: return "tag.fill"
        case .home: return "house.fill"
        case .favorites: return "star.fill"
        case .profile: return "person.crop.circle.fill"
        }
    }
}
