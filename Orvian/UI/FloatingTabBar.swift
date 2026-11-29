import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case settings
    case tag
    case home
    case favorites
    case profile

    /// Ordre protégé (AGENTS.md & test_protected_navigation.py).
    static let presentationOrder: [AppTab] = [.settings, .tag, .home, .favorites, .profile]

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

    /// Garde en vie les onglets de navigation riches pour préserver le scroll
    /// et le cache mémoire lors des allers-retours.
    var isKeptAlive: Bool {
        switch self {
        case .home, .favorites, .tag: return true
        case .settings, .profile: return false
        }
    }

    var symbol: String {
        switch self {
        case .settings: return "gearshape"
        case .tag: return "tag"
        case .home: return "folder"
        case .favorites: return "star"
        case .profile: return "person"
        }
    }

    var symbolFilled: String {
        switch self {
        case .settings: return "gearshape.fill"
        case .tag: return "tag.fill"
        case .home: return "folder.fill"
        case .favorites: return "star.fill"
        case .profile: return "person.fill"
        }
    }
}

/// Dock flottant Liquid Glass iOS 26 pour iPhone (flotte au-dessus du contenu défilant).
struct FloatingTabBar: View {
    @Binding var selection: AppTab
    var onReselect: (AppTab) -> Void = { _ in }

    @Namespace private var activePillNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true

    var body: some View {
        GlassEffectContainer(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(AppTab.presentationOrder) { tab in
                    tabButton(for: tab)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 6)
            .orvianGlass(in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(
                        LinearGradient(
                            colors: [
                                Color.white.opacity(colorScheme == .dark ? 0.22 : 0.70),
                                Color.white.opacity(0.03)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.75
                    )
                    .allowsHitTesting(false)
            )
            .shadow(
                color: Color.black.opacity(colorScheme == .light ? 0.12 : 0.35),
                radius: 22,
                y: 8
            )
        }
        .dynamicTypeSize(...DynamicTypeSize.large)
        .padding(.horizontal, OrvianSpacing.md)
        .padding(.bottom, 6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Barre d'onglets")
    }

    private func tabButton(for tab: AppTab) -> some View {
        let isSelected = selection == tab
        return Button {
            if isSelected {
                onReselect(tab)
            } else {
                withAnimation(Motion.animation(Motion.snappy)) {
                    selection = tab
                }
            }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: isSelected ? tab.symbolFilled : tab.symbol)
                    .font(.system(size: 18, weight: isSelected ? .semibold : .regular))
                    .symbolVariant(.none)
                    .symbolEffect(.bounce.up, value: isSelected)
                    .symbolEffectsRemoved(reduceMotion)
                    .frame(height: 22)

                Text(tab.title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundStyle(isSelected ? OrvianTheme.accent : OrvianTheme.inkPrimary.opacity(0.76))
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if isSelected {
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    OrvianTheme.accent.opacity(colorScheme == .dark ? 0.28 : 0.16),
                                    OrvianTheme.accent.opacity(colorScheme == .dark ? 0.16 : 0.08)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .overlay(
                            Capsule()
                                .strokeBorder(OrvianTheme.accent.opacity(0.28), lineWidth: 0.75)
                        )
                        .matchedGeometryEffect(id: "orvian.tab.pill", in: activePillNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(OrvianPressButtonStyle(scale: 0.94))
        .sensoryFeedback(.selection, trigger: selection) { _, _ in hapticsEnabled }
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityIdentifier("tab.\(tab.rawValue)")
    }
}
