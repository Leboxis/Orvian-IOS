import SwiftUI

/// Couleurs structurelles de l'application : uniquement les couleurs
/// sémantiques d'iOS, pour suivre clair/sombre, le contraste renforcé et le
/// Liquid Glass du système sans palette maison.
extension DS {
    enum Surface {
        /// Toile principale : listes, grilles, contenu.
        static var canvas: Color { Color(.systemBackground) }
        /// Plateau en retrait : zones de recherche, groupes, vignettes vides.
        static var tray: Color { Color(.secondarySystemBackground) }
        /// Carte élevée : lignes et panneaux posés sur un fond groupé.
        static var card: Color { Color(.secondarySystemGroupedBackground) }
        /// Filet structurel : sépare deux surfaces de même teinte.
        static var hairline: Color { Color(.separator) }
        /// Filet de contrôle : borde un champ, une pastille, un bouton.
        static var control: Color { Color(.opaqueSeparator) }
        /// Accent des données (jauges, barres, arcs).
        static var dataAccent: Color { Color.accentColor }
    }

    enum Status {
        static var okFill: Color { Color(.systemGreen).opacity(0.15) }
        static var okInk: Color { Color(.systemGreen) }
        static var warningInk: Color { Color(.systemOrange) }
        static var errorFill: Color { Color(.systemRed).opacity(0.15) }
        static var errorInk: Color { Color(.systemRed) }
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
            .font(AppFont.archivo(11, weight: .semibold, relativeTo: .caption2))
            .foregroundStyle(kind.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(kind.fill, in: Capsule())
    }
}

extension View {
    /// Fond de page : celui du système par défaut (listes groupées, grilles).
    /// Une surface explicite remplace le fond de défilement du système.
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

    func body(content: Content) -> some View {
        if let explicitSurface {
            content
                .scrollContentBackground(.hidden)
                .background(explicitSurface.ignoresSafeArea())
        } else {
            content
        }
    }
}
