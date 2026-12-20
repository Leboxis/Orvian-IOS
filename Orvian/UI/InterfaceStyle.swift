import SwiftUI
import UIKit

/// Style d'interface global, activable à chaud dans Réglages.
enum AppInterfaceStyle: String, CaseIterable, Identifiable {
    static let storageKey = "appInterfaceStyle"

    case standard
    case cloud

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: return "Standard"
        case .cloud: return "Cloud"
        }
    }

    var subtitle: String {
        switch self {
        case .standard: return "Interface native Orvian"
        case .cloud: return "Barre arrondie, animations et grille 3 colonnes"
        }
    }

    var isCloud: Bool { self == .cloud }
}

extension EnvironmentValues {
    @Entry var interfaceStyle: AppInterfaceStyle = .standard
}

/// Jetons visuels de l'interface alternative Cloud.
/// Palette neutre à fort contraste (blanc pur / charbon sombre) et accent carmin.
enum CloudPalette {
    static var canvas: Color { resolved(light: 0xFFFFFF, dark: 0x121214) }
    static var card: Color { resolved(light: 0xFFFFFF, dark: 0x1C1C20) }
    static var tray: Color { resolved(light: 0xF3F4F6, dark: 0x242429) }
    static var accent: Color { resolved(light: 0xD9272E, dark: 0xE63946) }
    static var accentSoft: Color { accent.opacity(0.14) }
    static var hairline: Color { separator(light: 0.08, dark: 0.09) }
    static var control: Color { separator(light: 0.13, dark: 0.15) }

    static func surfaceCanvas(for style: AppInterfaceStyle) -> Color {
        style.isCloud ? canvas : DS.Surface.canvas
    }

    static func surfaceCard(for style: AppInterfaceStyle) -> Color {
        style.isCloud ? card : DS.Surface.card
    }

    static func surfaceTray(for style: AppInterfaceStyle) -> Color {
        style.isCloud ? tray : DS.Surface.tray
    }

    static func accentColor(for style: AppInterfaceStyle) -> Color {
        style.isCloud ? accent : Color.accentColor
    }

    private static func resolved(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: 1)
        })
    }

    private static func separator(light: CGFloat, dark: CGFloat) -> Color {
        Color(uiColor: UIColor { traits in
            let bump: CGFloat = traits.accessibilityContrast == .high ? 0.05 : 0
            let isDark = traits.userInterfaceStyle == .dark
            return (isDark ? UIColor.white : UIColor.black)
                .withAlphaComponent((isDark ? dark : light) + bump)
        })
    }
}

/// Barre d'onglets basse du style Cloud, respectant strictement l'ordre protégé
/// (`AppTab.presentationOrder`) et un indicateur animé carmin.
struct CloudBottomTabBar: View {
    @Binding var selection: AppTab
    var onSelect: ((AppTab) -> Void)? = nil
    var onReselect: ((AppTab) -> Void)? = nil

    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var tabIndicator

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
                        Label(selection.title, systemImage: selection.symbolName(selected: true))
                        Spacer(minLength: 8)
                        Text("Onglets")
                        Image(systemName: "chevron.up.chevron.down")
                    }
                    .font(.body)
                    .foregroundStyle(CloudPalette.accent)
                    .padding(14)
                    .frame(minHeight: 44)
                    .background(CloudPalette.card, in: RoundedRectangle(cornerRadius: DS.panelRadius, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: DS.panelRadius, style: .continuous)
                            .strokeBorder(CloudPalette.control, lineWidth: 1)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
                .accessibilityLabel("Navigation, \(selection.title)")
                .accessibilityHint("Choisir un onglet")
            } else {
                barContent
            }
        }
        .background(CloudPalette.canvas)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(CloudPalette.hairline)
                .frame(height: 1)
        }
        .animation(Motion.animation(.spring(response: 0.30, dampingFraction: 0.78)), value: selection)
        .sensoryFeedback(.selection, trigger: selection) { oldValue, newValue in
            hapticFeedbackEnabled && oldValue != newValue
        }
    }

    private var barContent: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.presentationOrder) { tab in
                let isSelected = selection == tab
                Button {
                    select(tab)
                } label: {
                    VStack(spacing: 4) {
                        ZStack {
                            if isSelected {
                                Capsule()
                                    .fill(CloudPalette.accent)
                                    .frame(width: 24, height: 3)
                                    .matchedGeometryEffect(id: "cloudActiveTab", in: tabIndicator)
                            } else {
                                Color.clear
                                    .frame(width: 24, height: 3)
                            }
                        }

                        Image(systemName: tab.symbolName(selected: isSelected))
                            .font(.system(size: 19, weight: isSelected ? .semibold : .regular))
                            .scaleEffect(isSelected && !reduceMotion ? 1.06 : 1.0)
                            .symbolEffect(.bounce, value: isSelected && !reduceMotion)
                            .frame(height: 22)

                        Text(tab.title)
                            .font(.caption2.weight(isSelected ? .semibold : .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                    }
                    .foregroundStyle(isSelected ? CloudPalette.accent : Color.secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 4)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .pressable(0.95)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .frame(maxWidth: DS.maxTabBarWidth)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 8)
    }

    private func select(_ tab: AppTab) {
        if selection == tab {
            onReselect?(tab)
        } else {
            onSelect?(tab)
            withAnimation(Motion.animation(.spring(response: 0.30, dampingFraction: 0.78))) {
                selection = tab
            }
        }
    }
}

/// Habillage pilule très arrondi et animé pour les champs de recherche en mode Cloud.
private struct CloudSearchChrome: ViewModifier {
    let focused: Bool

    func body(content: Content) -> some View {
        content
            .background(CloudPalette.tray, in: Capsule())
            .overlay {
                Capsule()
                    .strokeBorder(
                        focused ? CloudPalette.accent : CloudPalette.control,
                        lineWidth: focused ? 1.5 : 1
                    )
            }
            .shadow(
                color: focused ? CloudPalette.accent.opacity(0.18) : Color.black.opacity(0.06),
                radius: focused ? 10 : 4,
                x: 0,
                y: focused ? 3 : 1
            )
            .scaleEffect(focused ? 1.01 : 1.0)
            .animation(Motion.animation(.spring(response: 0.28, dampingFraction: 0.82)), value: focused)
    }
}

/// Bouton d'ajout circulaire carmin en mode Cloud.
private struct CloudFABStyle: ViewModifier {
    let isBusy: Bool

    func body(content: Content) -> some View {
        content
            .frame(width: 54, height: 54)
            .background(CloudPalette.accent, in: Circle())
            .overlay {
                Circle()
                    .strokeBorder(.white.opacity(0.18), lineWidth: 1)
            }
            .shadow(color: CloudPalette.accent.opacity(0.32), radius: 12, x: 0, y: 5)
            .scaleEffect(isBusy ? 0.94 : 1.0)
            .opacity(isBusy ? 0.8 : 1.0)
            .animation(Motion.animation(.spring(response: 0.28, dampingFraction: 0.78)), value: isBusy)
            .pressable(0.92)
    }
}

extension View {
    /// Champ de recherche en capsule très arrondie avec anneau carmin animé au focus.
    func cloudSearchPill(focused: Bool) -> some View {
        modifier(CloudSearchChrome(focused: focused))
    }

    /// Bouton d'action flottant circulaire carmin du mode Cloud.
    func cloudCircularFAB(isBusy: Bool = false) -> some View {
        modifier(CloudFABStyle(isBusy: isBusy))
    }
}

/// Carte d'activation immédiate du mode Cloud affichée en tête des Réglages.
struct CloudInterfaceBannerCard: View {
    @Binding var isCloud: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Toggle(isOn: $isCloud) {
            HStack(spacing: 12) {
                Image(systemName: isCloud ? "square.grid.3x3.fill" : "square.grid.2x2")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isCloud ? Color.white : CloudPalette.accent)
                    .frame(width: 36, height: 36)
                    .background(
                        isCloud ? CloudPalette.accent : CloudPalette.accentSoft,
                        in: RoundedRectangle(cornerRadius: DS.chipRadius, style: .continuous)
                    )
                    .rotationEffect(.degrees(isCloud && !reduceMotion ? 0 : -4))
                    .scaleEffect(isCloud && !reduceMotion ? 1.04 : 1.0)
                    .animation(Motion.animation(.spring(response: 0.34, dampingFraction: 0.75)), value: isCloud)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 2) {
                    Text("Interface Cloud")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isCloud ? CloudPalette.accent : Color.primary)
                    Text("Barre arrondie, animations fluides et 3 colonnes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(CloudPalette.accent)
        .padding(.vertical, 4)
        .listRowBackground(isCloud ? CloudPalette.accentSoft : DS.Surface.card)
        .accessibilityLabel("Activer l'interface Cloud")
    }
}
