import SwiftUI

extension EnvironmentValues {
    @Entry var iPadLayout = IPadLayout()
    @Entry var fileBrowserScope = FileBrowserScope.home
    @Entry var mediaZoomNamespace: Namespace.ID?
}

/// Constantes de design partagées.
///
/// Le chrome flottant (barre d'onglets, pastilles de transfert, bouton
/// d'import, champ de recherche) répétait la même recette dans chaque vue,
/// avec des ombres allant de 0,04 à 0,15 d'opacité et sept rayons de coins
/// différents pour des surfaces comparables : les pastilles posées côte à
/// côte ne se ressemblaient donc pas. Les jetons ci-dessous sont la source
/// unique de ces valeurs ; les modificateurs `floatingChrome` /
/// `inlineChrome` / `inputChrome` en portent l'application.
enum DS {
    /// Shell safe-area insets own navigation and transfer height, not each screen.
    static let contentBottomInset: CGFloat = 12
    // MARK: - Rayons

    /// Échelle concentrique : chaque rayon vaut celui de son conteneur moins
    /// son rembourrage, d'où une seule valeur par niveau d'imbrication.
    /// Coque et grandes feuilles.
    static let shellRadius: CGFloat = 24
    /// Panneaux pleine largeur (cartes de Réglages, Profil).
    static let panelRadius: CGFloat = 16
    /// Cartes de fichiers, de tags, lignes élevées.
    static let cardRadius: CGFloat = 16
    /// Surfaces compactes : lignes de liste, champs, éléments de navigation.
    static let compactRadius: CGFloat = 12
    /// Pastilles et contrôles étroits.
    static let chipRadius: CGFloat = 10
    /// Icônes et barres fines.
    static let smallRadius: CGFloat = 8
    /// Cases à cocher.
    static let checkboxRadius: CGFloat = 4

    // MARK: - Espacements
    //
    // Grille de 4 pt : 4, 8, 12, 16, 20, 24, 32.

    /// Espacement horizontal entre cartes des grilles.
    static let gridSpacing: CGFloat = 12
    /// Marges latérales des grilles.
    static let gridMargin: CGFloat = 16
    /// Réserve haute des états vides et des squelettes.
    static let emptyTopPadding: CGFloat = 60

    // MARK: - Largeurs maximales (iPad)

    /// Largeur maximale du contenu d'une grille : au-delà, les colonnes
    /// s'étirent et la lecture se perd sur iPad. Le bloc reste centré, sans
    /// toucher au nombre de colonnes choisi par l'utilisateur.
    static let maxContentWidth: CGFloat = 900
    /// Largeur maximale de la barre d'onglets flottante : sans cette borne,
    /// ses cinq onglets occupent toute la largeur d'un iPad.
    static let maxTabBarWidth: CGFloat = 560

    // MARK: - Ombres

    /// Ombre du chrome flottant (barre d'onglets, pastilles, bouton « + »).
    static let floatingShadow = Color.black.opacity(0.10)
    static let floatingShadowRadius: CGFloat = 12
    static let floatingShadowY: CGFloat = 5
    /// Ombre très légère des pastilles d'information en ligne (fil d'Ariane,
    /// compteur d'éléments) : elles bordent le contenu sans flotter dessus.
    static let inlineShadow = Color.black.opacity(0.04)
    static let inlineShadowRadius: CGFloat = 2
    static let inlineShadowY: CGFloat = 1
    /// Ombre du champ de recherche : entre les deux, pour qu'il se détache
    /// de la grille sans rivaliser avec la barre d'onglets.
    static let inputShadow = Color.black.opacity(0.06)
    static let inputShadowRadius: CGFloat = 6
    static let inputShadowY: CGFloat = 2
}

/// Fond translucide, liseré et ombre appliqués d'un coup, avec la même
/// matière et le même liseré (0,5 pt) pour tout le chrome flottant.
private struct ChromeBackground<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    let shape: S
    let material: Material
    let shadow: Color
    let shadowRadius: CGFloat
    let shadowY: CGFloat

    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background {
                if reduceTransparency {
                    shape.fill(DS.Surface.tray)
                } else {
                    shape.fill(material)
                }
            }
            .overlay {
                // Augmenter le contraste : liseré plus marqué, lisible sur tout fond.
                shape.strokeBorder(
                    contrast == .increased
                        ? AnyShapeStyle(.secondary)
                        : AnyShapeStyle(.quaternary),
                    lineWidth: contrast == .increased ? 1 : 0.5)
            }
            .shadow(color: shadow, radius: shadowRadius, x: 0, y: shadowY)
    }
}

/// Liquid Glass pour la couche fonctionnelle (bouton « + », pastille de
/// transfert, en-tête flottant) : le verre porte sa propre profondeur, sans
/// ombre ajoutée. Réduire la transparence repasse sur un fond opaque.
private struct GlassChrome<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: S
    let interactive: Bool

    func body(content: Content) -> some View {
        Group {
            if reduceTransparency {
                content
                    .background(DS.Surface.card, in: shape)
                    .overlay {
                        shape.strokeBorder(
                            contrast == .increased
                                ? AnyShapeStyle(.secondary)
                                : AnyShapeStyle(.quaternary),
                            lineWidth: contrast == .increased ? 1 : 0.5)
                    }
                    .shadow(color: DS.floatingShadow, radius: DS.floatingShadowRadius,
                            x: 0, y: DS.floatingShadowY)
            } else {
                content.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
            }
        }
    }
}

private struct PanelSurfaceModifier: ViewModifier {
    let radius: CGFloat
    @Environment(\.interfaceStyle) private var interfaceStyle

    func body(content: Content) -> some View {
        content
            .background(
                CloudPalette.surfaceCard(for: interfaceStyle),
                in: RoundedRectangle(cornerRadius: radius, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(CloudPalette.surfaceHairline(for: interfaceStyle), lineWidth: 1)
            }
    }
}

extension View {
    /// Chrome flottant : Liquid Glass, repli opaque si la transparence est réduite.
    func floatingChrome<S: InsettableShape>(_ shape: S, interactive: Bool = true) -> some View {
        modifier(GlassChrome(shape: shape, interactive: interactive))
    }

    /// Surface de panneau dans la couche de contenu (cartes de Profil,
    /// détails) : fond groupé opaque, jamais de verre (HIG › Materials).
    func panelSurface(radius: CGFloat = DS.panelRadius) -> some View {
        modifier(PanelSurfaceModifier(radius: radius))
    }

    /// Pastille d'information discrète : même matière et même liseré, ombre
    /// réduite au minimum pour ne pas concurrencer le chrome flottant.
    func inlineChrome<S: InsettableShape>(_ shape: S) -> some View {
        modifier(ChromeBackground(
            shape: shape,
            material: .regularMaterial,
            shadow: DS.inlineShadow,
            shadowRadius: DS.inlineShadowRadius,
            shadowY: DS.inlineShadowY
        ))
    }

    /// Champ de saisie : matière `.bar`, plus opaque, pour que le texte reste
    /// lisible par-dessus un contenu qui défile.
    func inputChrome<S: InsettableShape>(_ shape: S) -> some View {
        modifier(ChromeBackground(
            shape: shape,
            material: .bar,
            shadow: DS.inputShadow,
            shadowRadius: DS.inputShadowRadius,
            shadowY: DS.inputShadowY
        ))
    }
}

extension View {
    /// Titre de page des onglets : 26 pt semi-gras, interlettrage resserré.
    /// Le dessin arrondi sortait de la famille typographique de l'app ; la
    /// hiérarchie tient désormais au corps et à l'interlettrage.
    func pageTitleStyle() -> some View {
        font(.system(size: 26, weight: .semibold))
            .tracking(-0.025)
    }
}

/// Sur-titre de groupe : 11 pt capitales, interlettrage ouvert, encre
/// atténuée. Un titre de section ne concurrence pas les noms de fichiers.
struct SectionHeader: View {
    let title: String

    var body: some View {
        Text(title.uppercased())
            .font(.system(size: 11, weight: .semibold))
            .tracking(0.06)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
            .padding(.leading, 2)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Vue d'état vide réutilisable.
struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        }
        .padding(.top, DS.emptyTopPadding)
    }
}

/// Bannière d'erreur non bloquante (HIG › Feedback) : informe sans interrompre
/// la navigation comme une alerte modale, avec fermeture directe et retour haptique.
struct ErrorBanner: View {
    let title: String
    let message: String
    var onRetry: (() -> Void)?
    let onDismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.callout.weight(.semibold))
                .foregroundStyle(DS.Status.errorInk)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                if !message.isEmpty {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }

            Spacer(minLength: 4)

            if let onRetry {
                Button("Réessayer", action: onRetry)
                    .font(.footnote.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Fermer")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .floatingChrome(RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous), interactive: true)
        .padding(.horizontal, DS.gridMargin)
        .transition(.move(edge: .top).combined(with: .opacity))
        .accessibilityElement(children: .contain)
        .sensoryFeedback(.error, trigger: message)
    }
}

/// Respiration douce sur les squelettes de chargement, désactivée si
/// « Réduire les animations » est actif.
private struct SkeletonPulse: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dimmed = false

    func body(content: Content) -> some View {
        content
            .opacity(reduceMotion ? 1 : (dimmed ? 0.45 : 1))
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(Motion.animation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true))) {
                    dimmed = true
                }
            }
    }
}

extension View {
    func skeletonPulse() -> some View {
        modifier(SkeletonPulse())
    }

    /// Marque une vignette comme origine de la transition zoom vers la visionneuse,
    /// uniquement sur l'onglet actif pour garantir l'unicité de l'identifiant.
    func mediaZoomSource(id: Int, enabled: Bool) -> some View {
        modifier(MediaZoomSource(id: id, enabled: enabled))
    }
}

private struct MediaZoomSource: ViewModifier {
    let id: Int
    let enabled: Bool
    @Environment(\.mediaZoomNamespace) private var namespace
    @Environment(\.isActiveTab) private var isActiveTab

    func body(content: Content) -> some View {
        Group {
            if enabled, isActiveTab, let namespace {
                content.matchedTransitionSource(id: id, in: namespace)
            } else {
                content
            }
        }
    }
}
