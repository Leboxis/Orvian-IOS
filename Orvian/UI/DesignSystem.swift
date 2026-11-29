import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Design Tokens ("Orvian Atelier")

enum OrvianTheme {
    private static func dynamic(
        light: UIColor,
        lightHighContrast: UIColor? = nil,
        dark: UIColor,
        darkHighContrast: UIColor? = nil
    ) -> Color {
        Color(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            let isHigh = traits.accessibilityContrast == .high
            if isDark {
                return (isHigh ? darkHighContrast : nil) ?? dark
            }
            return (isHigh ? lightHighContrast : nil) ?? light
        })
    }

    /// Primary canvas: pure optical white in light mode, true OLED black in dark mode.
    static let canvas = dynamic(
        light: .white,
        dark: .black
    )

    /// Grouped / secondary canvas for inset lists, forms, and split sidebars.
    static let groupedCanvas = dynamic(
        light: UIColor(red: 0.965, green: 0.965, blue: 0.973, alpha: 1),
        lightHighContrast: UIColor(red: 0.937, green: 0.937, blue: 0.957, alpha: 1),
        dark: UIColor(red: 0.047, green: 0.047, blue: 0.055, alpha: 1),
        darkHighContrast: .black
    )

    /// Level-1 content surface (cards, list containers, thumbnail wells).
    static let surface = dynamic(
        light: .white,
        dark: UIColor(red: 0.078, green: 0.078, blue: 0.090, alpha: 1),
        darkHighContrast: UIColor(red: 0.110, green: 0.110, blue: 0.125, alpha: 1)
    )

    /// Level-2 elevated surface (floating panels when reduceTransparency is enabled, popovers).
    static let elevatedSurface = dynamic(
        light: UIColor(red: 0.988, green: 0.988, blue: 0.992, alpha: 1),
        lightHighContrast: .white,
        dark: UIColor(red: 0.118, green: 0.118, blue: 0.133, alpha: 1),
        darkHighContrast: UIColor(red: 0.165, green: 0.165, blue: 0.184, alpha: 1)
    )

    /// Level-3 recessed well (search fields, image/folder placeholders, progress tracks).
    static let recessedSurface = dynamic(
        light: UIColor(red: 0.937, green: 0.937, blue: 0.957, alpha: 1),
        lightHighContrast: UIColor(red: 0.898, green: 0.898, blue: 0.918, alpha: 1),
        dark: UIColor(red: 0.149, green: 0.149, blue: 0.169, alpha: 1),
        darkHighContrast: UIColor(red: 0.212, green: 0.212, blue: 0.235, alpha: 1)
    )

    /// Primary ink: deep charcoal in light mode, soft pearl (#F2F2F7) in OLED dark mode.
    static let inkPrimary = dynamic(
        light: UIColor(red: 0.067, green: 0.067, blue: 0.078, alpha: 1),
        lightHighContrast: .black,
        dark: UIColor(red: 0.949, green: 0.949, blue: 0.969, alpha: 1),
        darkHighContrast: .white
    )

    /// Secondary ink: WCAG AA >= 4.5:1 against canvas and surface.
    static let inkSecondary = dynamic(
        light: UIColor(red: 0.361, green: 0.361, blue: 0.400, alpha: 1),
        lightHighContrast: UIColor(red: 0.227, green: 0.227, blue: 0.259, alpha: 1),
        dark: UIColor(red: 0.604, green: 0.604, blue: 0.639, alpha: 1),
        darkHighContrast: UIColor(red: 0.769, green: 0.769, blue: 0.800, alpha: 1)
    )

    /// Tertiary ink for subtle metadata and empty icons.
    static let inkTertiary = dynamic(
        light: UIColor(red: 0.502, green: 0.502, blue: 0.545, alpha: 1),
        lightHighContrast: UIColor(red: 0.350, green: 0.350, blue: 0.388, alpha: 1),
        dark: UIColor(red: 0.447, green: 0.447, blue: 0.486, alpha: 1),
        darkHighContrast: UIColor(red: 0.635, green: 0.635, blue: 0.675, alpha: 1)
    )

    /// 1 px hairline divider separating tonal surfaces without heavy shadows.
    static let hairline = dynamic(
        light: UIColor.black.withAlphaComponent(0.08),
        lightHighContrast: UIColor.black.withAlphaComponent(0.24),
        dark: UIColor.white.withAlphaComponent(0.10),
        darkHighContrast: UIColor.white.withAlphaComponent(0.28)
    )

    /// Cobalt brand accent: reserved for active selection, primary CTAs, and progress fills.
    static let accent = dynamic(
        light: UIColor(red: 0.000, green: 0.400, blue: 1.000, alpha: 1),
        lightHighContrast: UIColor(red: 0.000, green: 0.282, blue: 0.800, alpha: 1),
        dark: UIColor(red: 0.251, green: 0.612, blue: 1.000, alpha: 1),
        darkHighContrast: UIColor(red: 0.439, green: 0.710, blue: 1.000, alpha: 1)
    )

    /// Semantic star favorite pigment.
    static let favorite = dynamic(
        light: UIColor(red: 0.945, green: 0.553, blue: 0.000, alpha: 1),
        dark: UIColor(red: 1.000, green: 0.624, blue: 0.039, alpha: 1)
    )

    /// Subtle edge scrim behind clear Liquid Glass controls over bright media.
    static let mediaScrim = Color.black.opacity(0.35)
}

enum OrvianRadius {
    static let tile: CGFloat = 12
    static let card: CGFloat = 16
    static let panel: CGFloat = 22
    static let pill: CGFloat = 999
}

enum OrvianSpacing {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let sm: CGFloat = 12
    static let md: CGFloat = 16
    static let lg: CGFloat = 24
    static let xl: CGFloat = 32
}

// MARK: - App Appearance & Environment Keys

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    static let storageKey = "appAppearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: return "Système"
        case .light: return "Clair"
        case .dark: return "Sombre"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

extension EnvironmentValues {
    @Entry var iPadLayout = IPadLayout()
    @Entry var fileBrowserScope = FileBrowserScope.home
    @Entry var mediaZoomNamespace: Namespace.ID? = nil
}

// MARK: - Surface & Functional Glass Modifiers

/// Content-layer card surface: tonal elevation + hairline border, never Liquid Glass.
struct OrvianSurfaceCard: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = OrvianRadius.card
    var elevated: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        content
            .background(elevated ? OrvianTheme.elevatedSurface : OrvianTheme.surface, in: shape)
            .overlay(shape.strokeBorder(OrvianTheme.hairline, lineWidth: 1))
            .shadow(
                color: colorScheme == .light ? Color.black.opacity(0.045) : .clear,
                radius: 10,
                y: 3
            )
    }
}

/// Functional-layer Liquid Glass surface with automatic Reduce Transparency fallback.
struct OrvianGlassSurface<S: InsettableShape>: ViewModifier {
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    let shape: S
    var clearOverMedia: Bool = false
    var interactive: Bool = true
    var tint: Color? = nil

    func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content
                .background(
                    clearOverMedia ? Color.black.opacity(0.84) : OrvianTheme.elevatedSurface,
                    in: shape
                )
                .overlay(
                    shape.strokeBorder(
                        clearOverMedia ? Color.white.opacity(0.22) : OrvianTheme.hairline,
                        lineWidth: 1
                    )
                )
        } else {
            let base: Glass = clearOverMedia ? .clear : .regular
            let tinted = tint.map { base.tint($0) } ?? base
            let configured = interactive ? tinted.interactive() : tinted
            content.glassEffect(configured, in: shape)
        }
    }
}

extension View {
    func orvianCard(cornerRadius: CGFloat = OrvianRadius.card, elevated: Bool = false) -> some View {
        modifier(OrvianSurfaceCard(cornerRadius: cornerRadius, elevated: elevated))
    }

    func orvianGlass<S: InsettableShape>(
        in shape: S,
        clearOverMedia: Bool = false,
        interactive: Bool = true,
        tint: Color? = nil
    ) -> some View {
        modifier(OrvianGlassSurface(
            shape: shape,
            clearOverMedia: clearOverMedia,
            interactive: interactive,
            tint: tint
        ))
    }

    func orvianHaptic<T: Equatable>(_ feedback: SensoryFeedback, trigger: T) -> some View {
        modifier(OrvianHapticModifier(feedback: feedback, trigger: trigger))
    }
}

private struct OrvianHapticModifier<T: Equatable>: ViewModifier {
    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true
    let feedback: SensoryFeedback
    let trigger: T

    func body(content: Content) -> some View {
        content.sensoryFeedback(feedback, trigger: trigger) { _, _ in
            hapticsEnabled
        }
    }
}
