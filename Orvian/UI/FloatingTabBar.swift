import SwiftUI

/// Barre flottante des cinq onglets, dans leur ordre protégé.
/// Utilisée par le style iPhone « barre flottante » et par l'option iPad
/// « barre en bas » ; les coques natives utilisent la barre système.
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    /// Appelé au toucher d'un onglet différent, juste avant sa sélection.
    var onSelect: ((AppTab) -> Void)? = nil
    var onReselect: ((AppTab) -> Void)? = nil
    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled = true
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var selectionGlass
    @State private var barWidth: CGFloat = 0
    @State private var lastDragSelection = Date.distantPast

    @ScaledMetric(relativeTo: .caption2) private var height: CGFloat = 64
    private let spacing: CGFloat = 8
    private let inset: CGFloat = 4
    private var groupedTabs: [AppTab] {
        [.settings, .tag, .home, .favorites, .profile]
    }

    var body: some View {
        Group {
            if dynamicTypeSize.isAccessibilitySize {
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
                        Label(selection.title, systemImage: selection.symbolName(selected: false))
                        Spacer(minLength: 8)
                        Text("Onglets")
                        Image(systemName: "chevron.up.chevron.down")
                    }
                    .font(.body)
                    .padding(16)
                    .frame(minHeight: 44)
                    .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.panelRadius, style: .continuous))
                }
                .accessibilityLabel("Navigation, \(selection.title)")
                .accessibilityHint("Choisir un onglet")
            } else {
                regularBar
            }
        }
        .animation(Motion.animation(.spring(response: 0.35, dampingFraction: 0.75)), value: selection)
        .frame(maxWidth: DS.maxTabBarWidth)
        .padding(.horizontal, 16)
        .sensoryFeedback(.selection, trigger: selection) { oldValue, newValue in
            hapticFeedbackEnabled && oldValue != newValue
        }
    }

    private var regularBar: some View {
        GlassEffectContainer(spacing: spacing) {
            HStack(spacing: 0) {
                ForEach(groupedTabs) { tab in
                    TabButton(
                        tab: tab,
                        isSelected: selection == tab,
                        height: height - inset * 2
                    ) {
                        guard Date.now.timeIntervalSince(lastDragSelection) > 0.3 else { return }
                        select(tab)
                    }
                    .background {
                        if selection == tab {
                            selectionBubble
                        }
                    }
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                if abs(barWidth - newWidth) > 0.5 { barWidth = newWidth }
            }
            .simultaneousGesture(barDrag)
            .padding(inset)
            .frame(height: height)
            .modifier(TabGlassSurface(shape: Capsule(), opaque: reduceTransparency))
        }
    }

    @ViewBuilder
    private var selectionBubble: some View {
        if reduceTransparency {
            Capsule().fill(.primary.opacity(0.10))
        } else {
            Color.clear
                .glassEffect(.regular.interactive(), in: Capsule())
                .glassEffectID("activeTab", in: selectionGlass)
        }
    }

    /// Glisse d'un onglet à l'autre sans attendre le relâchement. Le seuil
    /// interne laisse les appuis simples aux boutons ; seuls les vrais
    /// déplacements changent la sélection.
    private var barDrag: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                guard abs(value.location.x - value.startLocation.x) >= 8,
                      barWidth > 0 else { return }
                lastDragSelection = .now
                let itemWidth = barWidth / CGFloat(groupedTabs.count)
                let index = min(groupedTabs.count - 1,
                                max(0, Int(value.location.x / itemWidth)))
                let tab = groupedTabs[index]
                if tab != selection { select(tab) }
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

/// La barre et sa bulle de sélection partagent un seul `GlassEffectContainer`.
/// Un fond opaque respecte Réduire la transparence.
private struct TabGlassSurface<S: Shape>: ViewModifier {
    let shape: S
    let opaque: Bool

    func body(content: Content) -> some View {
        if opaque {
            content
                .background(DS.Surface.card, in: shape)
                .overlay {
                    shape.stroke(DS.Surface.control, lineWidth: 1)
                }
        } else {
            content.glassEffect(.regular.interactive(), in: shape)
        }
    }
}

private struct TabButton: View {
    let tab: AppTab
    let isSelected: Bool
    let height: CGFloat
    var iconOnly = false
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var showsTitle: Bool {
        !iconOnly
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: isSelected ? tab.symbolFilled : tab.symbol)
                    .font(.system(size: iconOnly ? 21 : 19,
                                  weight: isSelected ? .semibold : .regular))
                    .frame(height: 24)
                if showsTitle {
                    Text(tab.title)
                        .font(.caption2.weight(isSelected ? .semibold : .medium))
                        .tracking(-0.01)
                        .lineLimit(2)
                        .multilineTextAlignment(.center)
                }
            }
            .foregroundStyle(isSelected ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(Capsule())
            .scaleEffect(isSelected ? 1 : 0.98)
                .animation(Motion.animation(.snappy(duration: 0.16)), value: isSelected)
        }
        .pressable(0.96)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        case .home: return "house"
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

    /// Glyphe de la barre : plein quand l'onglet est actif, contour sinon.
    /// Une seule famille d'icônes sur l'écran, celle du système.
    func symbolName(selected: Bool) -> String {
        selected ? symbolFilled : symbol
    }
}
