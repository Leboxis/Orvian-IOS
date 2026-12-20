import SwiftUI
import UIKit

/// Couleurs structurelles de l'application, indépendantes des sémantiques
/// iOS.
///
/// `systemGroupedBackground` rend du noir pur en mode sombre et du gris bleuté
/// en mode clair : les cartes posées dessus flottaient sur deux fonds qui
/// n'appartenaient pas à la même gamme. Ces jetons fixent l'étagement de
/// luminance (cadre → toile → plateau → carte) et les filets qui séparent les
/// surfaces sans les charger d'ombre.
extension DS {
    enum Surface {
        /// Toile principale : listes, grilles, contenu.
        static var canvas: Color { resolved(light: 0xFFFFFF, dark: 0x18181A) }
        /// Plateau en retrait : barres latérales, zones de recherche, groupes.
        static var tray: Color { resolved(light: 0xF7F7F9, dark: 0x1E1F22) }
        /// Carte élevée : lignes, panneaux, feuilles.
        static var card: Color { resolved(light: 0xFFFFFF, dark: 0x26272B) }
        /// Filet structurel : sépare deux surfaces de même teinte.
        static var hairline: Color { separator(light: 0.06, dark: 0.07) }
        /// Filet de contrôle : borde un champ, une pastille, un bouton.
        static var control: Color { separator(light: 0.10, dark: 0.12) }
        /// Accent des données (jauges, barres, arcs), distinct de la marque.
        static var dataAccent: Color { resolved(light: 0x008AFD, dark: 0x389BFF) }
    }

    enum Status {
        static var okFill: Color { resolved(light: 0xE7F6EC, dark: 0x1D2F24) }
        static var okInk: Color { resolved(light: 0x1B7F3B, dark: 0x7BD99B) }
        static var warningInk: Color { resolved(light: 0xA65A00, dark: 0xFFC466) }
        static var errorFill: Color { resolved(light: 0xFDE9E9, dark: 0x3A1D1B) }
        static var errorInk: Color { resolved(light: 0xB3261E, dark: 0xFF8A80) }
    }
}

/// Pastille d'état : fond pastel, encre saturée de la même teinte. Aucun
/// aplat vif, la teinte ne porte qu'un mot.
struct StatusPill: View {
    enum Kind {
        case queued, ok, error

        var fill: Color {
            switch self {
            case .queued: return Color.secondary.opacity(0.12)
            case .ok: return DS.Status.okFill
            case .error: return DS.Status.errorFill
            }
        }

        var ink: Color {
            switch self {
            case .queued: return Color.secondary
            case .ok: return DS.Status.okInk
            case .error: return DS.Status.errorInk
            }
        }
    }

    let text: String
    let kind: Kind

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(kind.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(kind.fill, in: Capsule())
    }
}

private extension DS {
    static func resolved(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: 1)
        })
    }

    /// Filet noir en mode clair, blanc en mode sombre, renforcé quand
    /// l'utilisateur demande plus de contraste.
    static func separator(light: CGFloat, dark: CGFloat) -> Color {
        Color(uiColor: UIColor { traits in
            let bump: CGFloat = traits.accessibilityContrast == .high ? 0.05 : 0
            let isDark = traits.userInterfaceStyle == .dark
            return (isDark ? UIColor.white : UIColor.black)
                .withAlphaComponent((isDark ? dark : light) + bump)
        })
    }
}

extension View {
    /// Fond de page de l'application, sans le fond de défilement du système.
    /// À poser sur l'écran ou sur la liste : `scrollContentBackground`
    /// s'applique aux vues défilantes contenues.
    func canvasBackground(_ surface: Color? = nil) -> some View {
        modifier(CanvasBackgroundModifier(explicitSurface: surface))
    }

    /// Détente tactile d'un déclencheur : 0,98 sur les surfaces larges,
    /// coupée quand « Réduire les animations » est actif.
    func pressable(_ scale: CGFloat = 0.98) -> some View {
        modifier(Pressable(scale: scale))
    }
}

private struct Pressable: ViewModifier {
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.buttonStyle(PressableButtonStyle(scale: reduceMotion ? 1 : scale))
    }
}

private struct PressableButtonStyle: ButtonStyle {
    let scale: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? scale : 1)
            .animation(Motion.animation(.easeOut(duration: 0.09)), value: configuration.isPressed)
    }
}

private struct CanvasBackgroundModifier: ViewModifier {
    let explicitSurface: Color?
    @Environment(\.interfaceStyle) private var interfaceStyle

    func body(content: Content) -> some View {
        let resolved = explicitSurface ?? CloudPalette.surfaceCanvas(for: interfaceStyle)
        content
            .scrollContentBackground(.hidden)
            .background(resolved.ignoresSafeArea())
    }
}
