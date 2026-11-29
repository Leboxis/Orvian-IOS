import SwiftUI

/// Visual tokens and spring curves matching `rit3zh/expandable-bottom-tabs`.
enum ExpandableBarTokens {
    static let barHeight: CGFloat = ExpandableBarLayout.barHeight
    static let barGap: CGFloat = ExpandableBarLayout.barGap
    static let horizontalInset: CGFloat = 16
    static let glassSpacing: CGFloat = 6
    static let tabStripInset: CGFloat = 4
    static let tabStripHeight: CGFloat = barHeight - tabStripInset * 2
    static let tabIconSize: CGFloat = 19
    static let tabLabelSize: CGFloat = 10
    static let tabIconLabelGap: CGFloat = 2
    static let activeIconSize: CGFloat = 22

    static let morphBlurRadius: CGFloat = 18
    static let pulseBlurRadius: CGFloat = 14
    static let pulseMinScale: CGFloat = 0.9
    static let stripMinScale: CGFloat = 0.55
    static let iconMinScale: CGFloat = 0.5

    static let presenceDotSize: CGFloat = 18
    static let presenceDotGlyphSize: CGFloat = 12
    static let presenceDotMinScale: CGFloat = 0.4
    static let presenceButtonGlyphSize: CGFloat = 18
    static let verifiedIconSize: CGFloat = 15

    static let menuOptionIconSize: CGFloat = 28
    static let menuOptionGlyphSize: CGFloat = 13
    static let menuCheckSize: CGFloat = 13
    static let menuCheckWidth: CGFloat = 18
    static let menuHighlightRadius: CGFloat = 6
    static let menuHighlightEdgeRadius: CGFloat = GooGeometry.menuRadius - GooGeometry.menuPadding
    static let menuHighlightMinScale: CGFloat = 0.96

    static let gooBlur: CGFloat = 12
    static let gooShadowOffset: CGFloat = 8
    static let gooShadowBlur: CGFloat = 18
    static let gooRevealEnd: CGFloat = 0.06
    static let gooContentStart: CGFloat = 0.55

    static let barSpring = Animation.interpolatingSpring(mass: 0.9, stiffness: 260, damping: 20)
    static let menuOpenSpring = Animation.interpolatingSpring(mass: 0.6, stiffness: 140, damping: 15)
    static let menuCloseSpring = Animation.interpolatingSpring(mass: 0.6, stiffness: 150, damping: 22)
    static let menuHighlightSpring = Animation.interpolatingSpring(mass: 0.7, stiffness: 380, damping: 26)
    static let presenceMorphSpring = Animation.interpolatingSpring(mass: 0.6, stiffness: 190, damping: 14)
    static let presenceCaptionAnimation = Animation.smooth(duration: 0.45)

    static let workspaceName = "Expo"
    static let workspaceCaption = "1.2k Members"
    static let profileName = "rit3zh"
}

/// Adaptive light/dark palette matching the reference theme tokens.
struct ExpandablePalette {
    let accent: Color
    let busyInk: Color
    let busyTint: Color
    let fill: Color
    let idleInk: Color
    let idleTint: Color
    let initials: Color
    let mark: Color
    let offlineInk: Color
    let offlineTint: Color
    let onlineInk: Color
    let onlineTint: Color
    let ring: Color
    let secondaryText: Color
    let shadow: Color
    let surface: Color
    let tabSelection: Color
    let text: Color

    static func resolve(_ colorScheme: ColorScheme) -> ExpandablePalette {
        if colorScheme == .dark {
            return ExpandablePalette(
                accent: Color(hex: "#4C8FFF") ?? .accentColor,
                busyInk: Color(hex: "#F49A96") ?? .red,
                busyTint: Color(hex: "#481716") ?? .red.opacity(0.25),
                fill: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.28),
                idleInk: Color(hex: "#FFC870") ?? .orange,
                idleTint: Color(hex: "#3E2B0C") ?? .orange.opacity(0.25),
                initials: Color(hex: "#7C89FF") ?? .indigo,
                mark: Color(hex: "#2A2A2E") ?? Color(uiColor: .secondarySystemFill),
                offlineInk: Color(hex: "#AEB6C2") ?? .gray,
                offlineTint: Color(hex: "#262A31") ?? .gray.opacity(0.25),
                onlineInk: Color(hex: "#8EE0A0") ?? .green,
                onlineTint: Color(hex: "#16301E") ?? .green.opacity(0.25),
                ring: Color(hex: "#1C1C1E") ?? Color(uiColor: .systemBackground),
                secondaryText: Color(hex: "#98989F") ?? .secondary,
                shadow: .black.opacity(0.5),
                surface: Color(hex: "#1C1C1E") ?? Color(uiColor: .secondarySystemBackground),
                tabSelection: .white.opacity(0.12),
                text: Color(hex: "#F5F5F7") ?? .primary
            )
        }
        return ExpandablePalette(
            accent: Color(hex: "#2F7CF6") ?? .accentColor,
            busyInk: Color(hex: "#C9292D") ?? .red,
            busyTint: Color(red: 237 / 255, green: 66 / 255, blue: 69 / 255, opacity: 0.14),
            fill: Color(red: 120 / 255, green: 120 / 255, blue: 128 / 255, opacity: 0.14),
            idleInk: Color(hex: "#B86E00") ?? .orange,
            idleTint: Color(red: 250 / 255, green: 168 / 255, blue: 26 / 255, opacity: 0.18),
            initials: Color(hex: "#7381F0") ?? .indigo,
            mark: Color(hex: "#EDEDF0") ?? Color(uiColor: .secondarySystemFill),
            offlineInk: Color(hex: "#5B6470") ?? .gray,
            offlineTint: Color(red: 116 / 255, green: 127 / 255, blue: 141 / 255, opacity: 0.16),
            onlineInk: Color(hex: "#23803F") ?? .green,
            onlineTint: Color(red: 59 / 255, green: 165 / 255, blue: 93 / 255, opacity: 0.16),
            ring: .white,
            secondaryText: Color(hex: "#8A8A8F") ?? .secondary,
            shadow: .black.opacity(0.14),
            surface: .white,
            tabSelection: .black.opacity(0.06),
            text: Color(hex: "#0B0B0F") ?? .primary
        )
    }
}

extension PresenceStatus {
    var title: String {
        switch self {
        case .online: return "Online"
        case .idle: return "Idle"
        case .busy: return "Do Not Disturb"
        case .invisible: return "Invisible"
        }
    }

    func ink(in palette: ExpandablePalette) -> Color {
        switch self {
        case .online: return palette.onlineInk
        case .idle: return palette.idleInk
        case .busy: return palette.busyInk
        case .invisible: return palette.offlineInk
        }
    }

    func tint(in palette: ExpandablePalette) -> Color {
        switch self {
        case .online: return palette.onlineTint
        case .idle: return palette.idleTint
        case .busy: return palette.busyTint
        case .invisible: return palette.offlineTint
        }
    }

    /// Cutout rectangle in the 16×16 glyph coordinate space for morphing shapes.
    var cutoutRect: GooRect {
        switch self {
        case .online: return GooRect(x: 8, y: 8, w: 0, h: 0, r: 0)
        case .idle: return GooRect(x: -4, y: -4, w: 16, h: 16, r: 8)
        case .busy: return GooRect(x: 2, y: 6, w: 12, h: 4, r: 2)
        case .invisible: return GooRect(x: 4, y: 4, w: 8, h: 8, r: 4)
        }
    }
}

extension AppTab {
    /// Tabler SVG template asset name for each protected tab.
    func tablerAssetName(selected: Bool) -> String {
        switch self {
        case .settings:
            return selected ? "tabler-settings-filled" : "tabler-settings"
        case .tag:
            return selected ? "tabler-tags-filled" : "tabler-tags"
        case .home:
            return selected ? "tabler-home-filled" : "tabler-home"
        case .favorites:
            return selected ? "tabler-bookmarks-filled" : "tabler-bookmarks"
        case .profile:
            return "tabler-user-circle"
        }
    }
}
