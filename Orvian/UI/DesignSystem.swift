import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Design Tokens ("Orvian Lumière")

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

    /// Primary optical canvas: warm architectural alabaster in light, true OLED black in dark.
    static let canvas = dynamic(
        light: UIColor(red: 0.973, green: 0.975, blue: 0.984, alpha: 1),
        lightHighContrast: .white,
        dark: .black
    )

    /// Grouped / secondary canvas for inset lists, forms, and split sidebars.
    static let groupedCanvas = dynamic(
        light: UIColor(red: 0.953, green: 0.956, blue: 0.969, alpha: 1),
        lightHighContrast: UIColor(red: 0.925, green: 0.929, blue: 0.945, alpha: 1),
        dark: UIColor(red: 0.035, green: 0.037, blue: 0.045, alpha: 1),
        darkHighContrast: .black
    )

    /// Level-1 content surface (cards, list rows, thumbnail wells).
    static let surface = dynamic(
        light: .white,
        dark: UIColor(red: 0.075, green: 0.078, blue: 0.094, alpha: 1),
        darkHighContrast: UIColor(red: 0.114, green: 0.118, blue: 0.137, alpha: 1)
    )

    /// Level-2 elevated surface (floating panels when reduceTransparency is enabled, popovers).
    static let elevatedSurface = dynamic(
        light: .white,
        dark: UIColor(red: 0.114, green: 0.118, blue: 0.141, alpha: 1),
        darkHighContrast: UIColor(red: 0.165, green: 0.169, blue: 0.196, alpha: 1)
    )

    /// Level-3 recessed well (search fields, image/folder placeholders, progress tracks).
    static let recessedSurface = dynamic(
        light: UIColor(red: 0.922, green: 0.927, blue: 0.949, alpha: 1),
        lightHighContrast: UIColor(red: 0.878, green: 0.886, blue: 0.914, alpha: 1),
        dark: UIColor(red: 0.145, green: 0.149, blue: 0.176, alpha: 1),
        darkHighContrast: UIColor(red: 0.212, green: 0.216, blue: 0.247, alpha: 1)
    )

    /// Primary ink: deep graphite in light mode, soft pearl (#F2F2F7) in OLED dark mode.
    static let inkPrimary = dynamic(
        light: UIColor(red: 0.067, green: 0.071, blue: 0.090, alpha: 1),
        lightHighContrast: .black,
        dark: UIColor(red: 0.949, green: 0.953, blue: 0.973, alpha: 1),
        darkHighContrast: .white
    )

    /// Secondary ink: WCAG AA >= 4.5:1 against canvas and surface.
    static let inkSecondary = dynamic(
        light: UIColor(red: 0.349, green: 0.357, blue: 0.408, alpha: 1),
        lightHighContrast: UIColor(red: 0.212, green: 0.216, blue: 0.255, alpha: 1),
        dark: UIColor(red: 0.616, green: 0.624, blue: 0.667, alpha: 1),
        darkHighContrast: UIColor(red: 0.780, green: 0.788, blue: 0.824, alpha: 1)
    )

    /// Tertiary ink for subtle metadata and empty icons.
    static let inkTertiary = dynamic(
        light: UIColor(red: 0.494, green: 0.502, blue: 0.553, alpha: 1),
        lightHighContrast: UIColor(red: 0.341, green: 0.349, blue: 0.392, alpha: 1),
        dark: UIColor(red: 0.459, green: 0.467, blue: 0.514, alpha: 1),
        darkHighContrast: UIColor(red: 0.647, green: 0.655, blue: 0.698, alpha: 1)
    )

    /// 1 px hairline divider separating tonal surfaces without heavy shadows.
    static let hairline = dynamic(
        light: UIColor.black.withAlphaComponent(0.075),
        lightHighContrast: UIColor.black.withAlphaComponent(0.24),
        dark: UIColor.white.withAlphaComponent(0.11),
        darkHighContrast: UIColor.white.withAlphaComponent(0.28)
    )

    /// Cobalt brand accent: reserved for active selection, primary CTAs, and progress fills.
    static let accent = dynamic(
        light: UIColor(red: 0.000, green: 0.400, blue: 1.000, alpha: 1),
        lightHighContrast: UIColor(red: 0.000, green: 0.275, blue: 0.780, alpha: 1),
        dark: UIColor(red: 0.259, green: 0.624, blue: 1.000, alpha: 1),
        darkHighContrast: UIColor(red: 0.451, green: 0.722, blue: 1.000, alpha: 1)
    )

    /// Luminous secondary sapphire accent used in storage rings & subtle studio washes.
    static let accentCyan = dynamic(
        light: UIColor(red: 0.078, green: 0.580, blue: 0.961, alpha: 1),
        dark: UIColor(red: 0.282, green: 0.784, blue: 0.980, alpha: 1)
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
    static let tile: CGFloat = 14
    static let card: CGFloat = 18
    static let panel: CGFloat = 24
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

// MARK: - Ambient Content Layer Backdrop (Gives Liquid Glass Rich Tonal Refraction)

struct OrvianAmbientBackdrop: View {
    var tint: Color = OrvianTheme.accent
    var grouped: Bool = false

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let base = grouped ? OrvianTheme.groupedCanvas : OrvianTheme.canvas
        ZStack(alignment: .top) {
            base
            if !reduceTransparency {
                RadialGradient(
                    colors: [
                        tint.opacity(colorScheme == .dark ? 0.18 : 0.11),
                        tint.opacity(colorScheme == .dark ? 0.06 : 0.03),
                        .clear
                    ],
                    center: .top,
                    startRadius: 10,
                    endRadius: 520
                )
                .frame(height: 460)
                .allowsHitTesting(false)
            }
        }
        .ignoresSafeArea()
    }
}

// MARK: - Surface Cards, Specular Rims & Icon Badges

/// Content-layer card surface: tonal elevation + specular rim in dark mode, whisper studio shadow in light mode.
struct OrvianSurfaceCard: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var cornerRadius: CGFloat = OrvianRadius.card
    var elevated: Bool = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        let strokeGradient = LinearGradient(
            colors: colorScheme == .dark
                ? [Color.white.opacity(0.16), Color.white.opacity(0.05)]
                : [Color.white.opacity(0.95), Color.black.opacity(0.07)],
            startPoint: .top,
            endPoint: .bottom
        )

        content
            .background(elevated ? OrvianTheme.elevatedSurface : OrvianTheme.surface, in: shape)
            .overlay(shape.strokeBorder(strokeGradient, lineWidth: 1))
            .shadow(
                color: colorScheme == .light ? Color.black.opacity(0.055) : .clear,
                radius: 14,
                y: 4
            )
    }
}

/// Cupertino squircle gradient badge for Settings, Profile, and section icons.
struct OrvianIconBadge: View {
    let systemImage: String
    let tint: Color
    var size: CGFloat = 32

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
        ZStack {
            shape
                .fill(
                    LinearGradient(
                        colors: [tint.opacity(0.92), tint],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.45), .clear],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 0.75
                )
            Image(systemName: systemImage)
                .font(.system(size: size * 0.48, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: tint.opacity(0.26), radius: 4, y: 2)
        .accessibilityHidden(true)
    }
}

// MARK: - Functional-Layer Liquid Glass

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
                        clearOverMedia ? Color.white.opacity(0.24) : OrvianTheme.hairline,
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

// MARK: - Tactile Interaction Styles & Scroll Depth

struct OrvianPressButtonStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var scale: CGFloat = 0.965

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.90 : 1.0)
            .animation(reduceMotion ? nil : .spring(duration: 0.22, bounce: 0.15), value: configuration.isPressed)
    }
}

private struct OrvianScrollCardTransitionModifier: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let disabled = reduceMotion
        content.scrollTransition(.interactive, axis: .vertical) { view, phase in
            view
                .scaleEffect(disabled || phase.isIdentity ? 1.0 : 0.965)
                .opacity(disabled || phase.isIdentity ? 1.0 : 0.88)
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

    func orvianScrollDepth() -> some View {
        modifier(OrvianScrollCardTransitionModifier())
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
