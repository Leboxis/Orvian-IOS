import SwiftUI

// MARK: - Models & State

public enum ExpandableTab: String, CaseIterable, Identifiable, Hashable, Sendable {
    case settings
    case tags
    case home
    case favorites
    case profile

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .settings: "Réglages"
        case .tags: "Tags"
        case .home: "Accueil"
        case .favorites: "Favoris"
        case .profile: "Profil"
        }
    }

    public var systemImage: String {
        switch self {
        case .settings: "gearshape"
        case .tags: "tag"
        case .home: "house"
        case .favorites: "bookmark"
        case .profile: "person.circle"
        }
    }
}

public enum BarMode: Equatable, Sendable {
    case collapsed
    case settings
    case tags
    case favorites
    case profile

    var isLeftActive: Bool { self == .settings || self == .tags }
    var isRightActive: Bool { self == .favorites || self == .profile }
}

public enum PresenceStatus: String, CaseIterable, Identifiable, Sendable {
    case online
    case idle
    case busy
    case invisible

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .online: "Online"
        case .idle: "Idle"
        case .busy: "Do Not Disturb"
        case .invisible: "Invisible"
        }
    }

    func inkColor(in palette: BarPalette) -> Color {
        switch self {
        case .online: palette.onlineInk
        case .idle: palette.idleInk
        case .busy: palette.busyInk
        case .invisible: palette.offlineInk
        }
    }

    func tintColor(in palette: BarPalette) -> Color {
        switch self {
        case .online: palette.onlineTint
        case .idle: palette.idleTint
        case .busy: palette.busyTint
        case .invisible: palette.offlineTint
        }
    }
}

public struct BarAccount: Sendable {
    public let id: String
    public let name: String
    public let initials: String

    public init(id: String, name: String, initials: String) {
        self.id = id
        self.name = name
        self.initials = initials
    }
}

// MARK: - Palette (Light & Dark)

public struct BarPalette: Sendable {
    public let accent: Color
    public let background: Color
    public let busyInk: Color
    public let busyTint: Color
    public let fill: Color
    public let idleInk: Color
    public let idleTint: Color
    public let mark: Color
    public let offlineInk: Color
    public let offlineTint: Color
    public let onlineInk: Color
    public let onlineTint: Color
    public let ring: Color
    public let secondaryText: Color
    public let shadow: Color
    public let surface: Color
    public let text: Color

    public static let light = BarPalette(
        accent: Color(hex: 0x2F7CF6),
        background: Color(hex: 0xF5F5F7),
        busyInk: Color(hex: 0xC9292D),
        busyTint: Color(red: 237/255, green: 66/255, blue: 69/255, opacity: 0.14),
        fill: Color(red: 120/255, green: 120/255, blue: 128/255, opacity: 0.14),
        idleInk: Color(hex: 0xB86E00),
        idleTint: Color(red: 250/255, green: 168/255, blue: 26/255, opacity: 0.18),
        mark: Color(hex: 0xEDEDF0),
        offlineInk: Color(hex: 0x5B6470),
        offlineTint: Color(red: 116/255, green: 127/255, blue: 141/255, opacity: 0.16),
        onlineInk: Color(hex: 0x23803F),
        onlineTint: Color(red: 59/255, green: 165/255, blue: 93/255, opacity: 0.16),
        ring: Color(hex: 0xFFFFFF),
        secondaryText: Color(hex: 0x8A8A8F),
        shadow: Color.black.opacity(0.14),
        surface: Color(hex: 0xFFFFFF),
        text: Color(hex: 0x0B0B0F)
    )

    public static let dark = BarPalette(
        accent: Color(hex: 0x4C8FFF),
        background: Color(hex: 0x0B0B0D),
        busyInk: Color(hex: 0xF49A96),
        busyTint: Color(hex: 0x481716),
        fill: Color(red: 120/255, green: 120/255, blue: 128/255, opacity: 0.28),
        idleInk: Color(hex: 0xFFC870),
        idleTint: Color(hex: 0x3E2B0C),
        mark: Color(hex: 0x2A2A2E),
        offlineInk: Color(hex: 0xAEB6C2),
        offlineTint: Color(hex: 0x262A31),
        onlineInk: Color(hex: 0x8EE0A0),
        onlineTint: Color(hex: 0x16301E),
        ring: Color(hex: 0x1C1C1E),
        secondaryText: Color(hex: 0x98989F),
        shadow: Color.black.opacity(0.50),
        surface: Color(hex: 0x1C1C1E),
        text: Color(hex: 0xF5F5F7)
    )

    public static func forScheme(_ scheme: ColorScheme) -> BarPalette {
        scheme == .dark ? .dark : .light
    }
}

private extension Color {
    init(hex: UInt32, opacity: Double = 1.0) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0,
            opacity: opacity
        )
    }
}

// MARK: - Constants & Physics

private enum BarConst {
    static let barHeight: CGFloat = 62
    static let barGap: CGFloat = 10
    static let horizontalInset: CGFloat = 16
    static let safeAreaOverlap: CGFloat = 12
    static let minBottom: CGFloat = 12
    static let avatarSize: CGFloat = 46
    static let segmentInset: CGFloat = (barHeight - avatarSize) / 2 // 8
    static let accessoryPadding: CGFloat = 8
    static let accessoryGap: CGFloat = 4
    static let activeIconSize: CGFloat = 22
    static let detailGap: CGFloat = 10
    static let statusButtonSize: CGFloat = 40

    static let pulseMinScale: CGFloat = 0.9
    static let stripMinScale: CGFloat = 0.55
    static let iconMinScale: CGFloat = 0.5
    static let morphRevealDefaultMinScale: CGFloat = 0.9

    static let tabIconSize: CGFloat = 22
    static let tabCircleSize: CGFloat = 46

    static let presenceDotSize: CGFloat = 18
    static let presenceDotGlyphSize: CGFloat = 12
    static let presenceDotMinScale: CGFloat = 0.4
    static let presenceButtonGlyphSize: CGFloat = 18
    static let presenceCaptionSize: CGFloat = 13
    static let presenceCaptionDuration: Double = 0.22

    static let menuGap: CGFloat = 12
    static let menuWidth: CGFloat = 228
    static let menuRadius: CGFloat = 26
    static let menuPadding: CGFloat = 6
    static let menuRowHeight: CGFloat = 44
    static let menuOptionIconSize: CGFloat = 28
    static let menuOptionGlyphSize: CGFloat = 13
    static let menuCheckSize: CGFloat = 13
    static let menuCheckWidth: CGFloat = 18
    static let menuHighlightRadius: CGFloat = 6
    static let menuHighlightEdgeRadius: CGFloat = menuRadius - menuPadding // 20
    static let menuHighlightMinScale: CGFloat = 0.96

    static let gooPadding: CGFloat = 40
    static let gooRiseEnd: CGFloat = 0.55
    static let gooDetachStart: CGFloat = 0.15
    static let gooDetachEnd: CGFloat = 0.75
    static let gooSpreadStart: CGFloat = 0.20
    static let gooContentStart: CGFloat = 0.55

    static let pressScale: CGFloat = 0.84
    static let pulseScale: CGFloat = 1.18

    // Exact Reanimated spring equivalents
    static let barSpring = Animation.interpolatingSpring(mass: 0.9, stiffness: 260, damping: 20)
    static let presenceMorphSpring = Animation.interpolatingSpring(mass: 0.6, stiffness: 190, damping: 14)
    static let menuHighlightSpring = Animation.interpolatingSpring(mass: 0.7, stiffness: 380, damping: 26)
    static let menuOpenSpring = Animation.interpolatingSpring(mass: 0.6, stiffness: 140, damping: 15)
    static let menuCloseSpring = Animation.interpolatingSpring(mass: 0.6, stiffness: 150, damping: 22)

    // Exact dampingRatio + duration spring equivalents (bounce = 1 - dampingRatio)
    static let pressInSpring = Animation.spring(duration: 0.18, bounce: 0.10)
    static let pressOutSpring = Animation.spring(duration: 0.52, bounce: 0.62)
    static let pulseUpSpring = Animation.spring(duration: 0.14, bounce: 0.00)
}

// MARK: - Math & Geometry Helpers

private func lerp(
    _ value: CGFloat,
    in input: ClosedRange<CGFloat>,
    out output: (CGFloat, CGFloat),
    clampLeft: Bool = true,
    clampRight: Bool = true
) -> CGFloat {
    let span = input.upperBound - input.lowerBound
    guard span != 0 else { return output.0 }
    var t = (value - input.lowerBound) / span
    if clampLeft { t = max(0, t) }
    if clampRight { t = min(1, t) }
    return output.0 + t * (output.1 - output.0)
}

private func blurPulse(_ progress: CGFloat) -> CGFloat {
    let clamped = min(max(progress, 0), 1)
    return sin(.pi * clamped)
}

private struct BarLayoutMetrics {
    let rowWidth: CGFloat
    let bottom: CGFloat
    let tabStripWidth: CGFloat
    let tabStripCollapsedX: CGFloat
    let accessoryWidth: CGFloat
    let pillWidth: CGFloat
    let leftOuterCollapsedX: CGFloat
    let leftInnerCollapsedX: CGFloat
    let rightInnerCollapsedX: CGFloat
    let rightOuterCollapsedX: CGFloat
    let detailWidth: CGFloat
    let profileDetailWidth: CGFloat

    init(screenWidth: CGFloat, bottomInset: CGFloat) {
        let rowWidth = max(screenWidth - BarConst.horizontalInset * 2, 260)
        let accessoryWidth = BarConst.accessoryPadding * 2 + BarConst.avatarSize * 2 + BarConst.accessoryGap
        let tabStripCollapsedX = accessoryWidth + BarConst.barGap
        let tabStripWidth = max(rowWidth - accessoryWidth * 2 - BarConst.barGap * 2, BarConst.barHeight)
        let pillWidth = max(rowWidth - BarConst.barHeight * 2 - BarConst.barGap * 2, BarConst.barHeight)
        let leftOuterCollapsedX = BarConst.accessoryPadding
        let leftInnerCollapsedX = leftOuterCollapsedX + BarConst.avatarSize + BarConst.accessoryGap
        let rightInnerCollapsedX = rowWidth - accessoryWidth + BarConst.accessoryPadding
        let rightOuterCollapsedX = rightInnerCollapsedX + BarConst.avatarSize + BarConst.accessoryGap
        let detailWidth = max(pillWidth - BarConst.segmentInset * 2 - BarConst.avatarSize - BarConst.detailGap, 0)

        self.rowWidth = rowWidth
        self.bottom = max(bottomInset - BarConst.safeAreaOverlap, BarConst.minBottom)
        self.tabStripWidth = tabStripWidth
        self.tabStripCollapsedX = tabStripCollapsedX
        self.accessoryWidth = accessoryWidth
        self.pillWidth = pillWidth
        self.leftOuterCollapsedX = leftOuterCollapsedX
        self.leftInnerCollapsedX = leftInnerCollapsedX
        self.rightInnerCollapsedX = rightInnerCollapsedX
        self.rightOuterCollapsedX = rightOuterCollapsedX
        self.detailWidth = detailWidth
        self.profileDetailWidth = max(detailWidth - BarConst.statusButtonSize - BarConst.detailGap, 0)
    }
}

private struct RoundedRectMetrics {
    let x: CGFloat
    let y: CGFloat
    let w: CGFloat
    let h: CGFloat
    let r: CGFloat
}

private struct GooGeometry {
    let width: CGFloat
    let height: CGFloat
    let trigger: RoundedRectMetrics
    let panel: RoundedRectMetrics

    init(panelHeight: CGFloat) {
        let buttonInset = (BarConst.barHeight - BarConst.statusButtonSize) / 2
        let rowTop = BarConst.gooPadding + panelHeight + BarConst.menuGap

        self.width = BarConst.menuWidth + BarConst.gooPadding * 2
        self.height = rowTop + BarConst.barHeight + BarConst.gooPadding
        self.panel = RoundedRectMetrics(
            x: BarConst.gooPadding,
            y: BarConst.gooPadding,
            w: BarConst.menuWidth,
            h: panelHeight,
            r: BarConst.menuRadius
        )
        self.trigger = RoundedRectMetrics(
            x: BarConst.gooPadding + BarConst.menuWidth - buttonInset - BarConst.statusButtonSize,
            y: rowTop + buttonInset,
            w: BarConst.statusButtonSize,
            h: BarConst.statusButtonSize,
            r: BarConst.statusButtonSize / 2
        )
    }

    func rect(at progress: CGFloat) -> RoundedRectMetrics {
        let from = trigger
        let to = panel

        let top = lerp(progress, in: 0...BarConst.gooRiseEnd, out: (from.y, to.y))
        let bottom = lerp(progress, in: BarConst.gooDetachStart...BarConst.gooDetachEnd, out: (from.y + from.h, to.y + to.h))
        // Extrapolate right on spring overshoot for the left edge, matching GOO_SPREAD_EXTRAPOLATION
        let left = lerp(progress, in: BarConst.gooSpreadStart...1, out: (from.x, to.x), clampLeft: true, clampRight: false)
        let right = lerp(progress, in: BarConst.gooSpreadStart...1, out: (from.x + from.w, to.x + to.w))
        let spread = lerp(progress, in: BarConst.gooSpreadStart...1, out: (0, 1))

        let width = max(right - left, 0)
        let height = max(bottom - top, 0)
        let roundest = min(width, height) / 2
        let radius = min(lerp(spread, in: 0...1, out: (roundest, to.r)), roundest)

        return RoundedRectMetrics(x: left, y: top, w: width, h: height, r: radius)
    }
}

// MARK: - Main Public View

@MainActor
public struct ExpandableTabBar: View {
    public static let barHeight: CGFloat = BarConst.barHeight
    public static let minBottom: CGFloat = BarConst.minBottom

    @Binding public var selectedTab: ExpandableTab
    @Binding public var presence: PresenceStatus
    public let account: BarAccount
    public var onSelect: ((ExpandableTab) -> Void)?
    public var onReselect: ((ExpandableTab) -> Void)?

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var mode: BarMode = .collapsed
    @State private var isMenuOpen: Bool = false

    // Driven animation targets (matching useExpandableTabBar.ts)
    @State private var leftExpansion: CGFloat = 0
    @State private var rightExpansion: CGFloat = 0
    @State private var leftFocus: CGFloat = 0
    @State private var rightFocus: CGFloat = 0
    @State private var menuProgress: CGFloat = 0

    public init(
        selectedTab: Binding<ExpandableTab>,
        presence: Binding<PresenceStatus>,
        account: BarAccount,
        onSelect: ((ExpandableTab) -> Void)? = nil,
        onReselect: ((ExpandableTab) -> Void)? = nil
    ) {
        self._selectedTab = selectedTab
        self._presence = presence
        self.account = account
        self.onSelect = onSelect
        self.onReselect = onReselect
    }

    private var palette: BarPalette { BarPalette.forScheme(colorScheme) }

    public var body: some View {
        GeometryReader { proxy in
            let layout = BarLayoutMetrics(
                screenWidth: proxy.size.width,
                bottomInset: proxy.safeAreaInsets.bottom
            )

            ZStack(alignment: .bottom) {
                // Full-screen dismiss backdrop when expanded or menu open
                if mode != .collapsed {
                    Color.clear
                        .contentShape(Rectangle())
                        .ignoresSafeArea()
                        .onTapGesture { dismiss() }
                        .accessibilityLabel("Close")
                        .accessibilityAddTraits(.isButton)
                }

                // Floating bar stage
                ZStack(alignment: .bottomTrailing) {
                    StatusMenuGooView(
                        menuProgress: menuProgress,
                        presence: presence,
                        isOpen: isMenuOpen,
                        palette: palette,
                        onSelect: { next in
                            selectPresence(next)
                        }
                    )
                    .offset(x: BarConst.gooPadding, y: BarConst.gooPadding)

                    ExpandableBarStage(
                        leftExpansion: leftExpansion,
                        rightExpansion: rightExpansion,
                        leftFocus: leftFocus,
                        rightFocus: rightFocus,
                        layout: layout,
                        mode: mode,
                        selectedTab: selectedTab,
                        account: account,
                        presence: presence,
                        isMenuOpen: isMenuOpen,
                        palette: palette,
                        onSelectPrimary: { tab in
                            if selectedTab == tab {
                                onReselect?(tab)
                            } else {
                                onSelect?(tab)
                                selectedTab = tab
                            }
                        },
                        onOpenFocus: { nextMode, tab in
                            open(mode: nextMode, tab: tab)
                        },
                        onCollapse: {
                            collapse()
                        },
                        onToggleMenu: {
                            toggleMenu()
                        }
                    )
                }
                .frame(width: layout.rowWidth, height: BarConst.barHeight)
                .padding(.bottom, layout.bottom)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .onChange(of: mode) { _, newMode in
            withAnimation(Motion.animation(BarConst.barSpring)) {
                leftExpansion = newMode.isLeftActive ? 1 : 0
                rightExpansion = newMode.isRightActive ? 1 : 0
                if newMode.isLeftActive {
                    leftFocus = newMode == .settings ? 1 : 0
                }
                if newMode.isRightActive {
                    rightFocus = newMode == .profile ? 1 : 0
                }
            }
        }
        .onChange(of: isMenuOpen) { _, open in
            withAnimation(Motion.animation(open ? BarConst.menuOpenSpring : BarConst.menuCloseSpring)) {
                menuProgress = open ? 1 : 0
            }
        }
    }

    // MARK: - Reducer Actions

    private func open(mode target: BarMode, tab: ExpandableTab) {
        if selectedTab == tab && mode == target {
            onReselect?(tab)
        } else if selectedTab != tab {
            onSelect?(tab)
            selectedTab = tab
        }
        if mode != target {
            isMenuOpen = false
            mode = target
        }
    }

    private func collapse() {
        isMenuOpen = false
        mode = .collapsed
        if selectedTab == .home {
            onReselect?(.home)
        } else {
            onSelect?(.home)
            selectedTab = .home
        }
    }

    private func dismiss() {
        if isMenuOpen {
            isMenuOpen = false
        } else {
            mode = .collapsed
        }
    }

    private func toggleMenu() {
        isMenuOpen.toggle()
    }

    private func selectPresence(_ next: PresenceStatus) {
        isMenuOpen = false
        presence = next
    }
}

// MARK: - Animatable Bar Stage (60/120Hz frame-accurate interpolation)

private struct ExpandableBarStage: View, Animatable {
    var leftExpansion: CGFloat
    var rightExpansion: CGFloat
    var leftFocus: CGFloat
    var rightFocus: CGFloat

    let layout: BarLayoutMetrics
    let mode: BarMode
    let selectedTab: ExpandableTab
    let account: BarAccount
    let presence: PresenceStatus
    let isMenuOpen: Bool
    let palette: BarPalette

    let onSelectPrimary: (ExpandableTab) -> Void
    let onOpenFocus: (BarMode, ExpandableTab) -> Void
    let onCollapse: () -> Void
    let onToggleMenu: () -> Void

    nonisolated var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(leftExpansion, rightExpansion),
                AnimatablePair(leftFocus, rightFocus)
            )
        }
        set {
            leftExpansion = newValue.first.first
            rightExpansion = newValue.first.second
            leftFocus = newValue.second.first
            rightFocus = newValue.second.second
        }
    }

    private var clarity: CGFloat {
        1 - max(
            blurPulse(leftExpansion),
            blurPulse(rightExpansion),
            blurPulse(leftFocus),
            blurPulse(rightFocus)
        )
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // 1. Left Accessory Glass
            accessoryGlass(
                sideIsLeft: true,
                label: "Open settings",
                action: { onOpenFocus(.settings, .settings) }
            )

            // 2. Settings (Left Outer)
            accessoryTabSegment(
                sideIsLeft: true,
                isOuter: true,
                isFocused: mode == .settings,
                tab: .settings,
                action: { onOpenFocus(.settings, .settings) }
            )

            // 3. Tags (Left Inner)
            accessoryTabSegment(
                sideIsLeft: true,
                isOuter: false,
                isFocused: mode == .tags,
                tab: .tags,
                action: { onOpenFocus(.tags, .tags) }
            )

            // 4. Center Navigation Segment
            navigationSegment

            // 5. Right Accessory Glass
            accessoryGlass(
                sideIsLeft: false,
                label: "Open favorites",
                action: { onOpenFocus(.favorites, .favorites) }
            )

            // 6. Favorites (Right Inner)
            accessoryTabSegment(
                sideIsLeft: false,
                isOuter: false,
                isFocused: mode == .favorites,
                tab: .favorites,
                action: { onOpenFocus(.favorites, .favorites) }
            )

            // 7. Profile (Right Outer)
            profileSegment
        }
        .frame(width: layout.rowWidth, height: BarConst.barHeight, alignment: .topLeading)
    }

    // MARK: AccessoryGlass

    @ViewBuilder
    private func accessoryGlass(sideIsLeft: Bool, label: String, action: @escaping () -> Void) -> some View {
        let isCollapsed = mode == .collapsed
        let ownExp = sideIsLeft ? leftExpansion : rightExpansion
        let oppExp = sideIsLeft ? rightExpansion : leftExpansion
        let collapsedLeft: CGFloat = sideIsLeft ? 0 : layout.rowWidth - layout.accessoryWidth
        let expandedLeft: CGFloat = sideIsLeft ? 0 : BarConst.barHeight + BarConst.barGap

        let x = lerp(ownExp, in: 0...1, out: (collapsedLeft, expandedLeft), clampLeft: false, clampRight: false)
        let width = max(lerp(ownExp, in: 0...1, out: (layout.accessoryWidth, layout.rowWidth - BarConst.barHeight - BarConst.barGap), clampLeft: false, clampRight: false), 0)

        GlassCapsule(isVisible: isCollapsed) {
            Button(action: action) {
                Color.clear
            }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
        }
        .frame(width: width, height: BarConst.barHeight)
        .offset(x: x, y: 0)
        .opacity(Double(max(0, 1 - oppExp)))
        .allowsHitTesting(isCollapsed)
    }

    // MARK: AccessoryTabSegment

    @ViewBuilder
    private func accessoryTabSegment(
        sideIsLeft: Bool,
        isOuter: Bool,
        isFocused: Bool,
        tab: ExpandableTab,
        action: @escaping () -> Void
    ) -> some View {
        let isOwnSideActive = sideIsLeft ? mode.isLeftActive : mode.isRightActive
        let ownExp = sideIsLeft ? leftExpansion : rightExpansion
        let oppExp = sideIsLeft ? rightExpansion : leftExpansion
        let ownFoc = sideIsLeft ? leftFocus : rightFocus

        let collapsedLeft: CGFloat = sideIsLeft
            ? (isOuter ? layout.leftOuterCollapsedX : layout.leftInnerCollapsedX)
            : (isOuter ? layout.rightOuterCollapsedX : layout.rightInnerCollapsedX)

        let expandedLeftAt0: CGFloat = sideIsLeft
            ? (isOuter ? 0 : BarConst.barHeight + BarConst.barGap)
            : (isOuter ? layout.rowWidth - BarConst.barHeight : BarConst.barHeight + BarConst.barGap)

        let expandedLeftAt1: CGFloat = sideIsLeft
            ? (isOuter ? 0 : layout.pillWidth + BarConst.barGap)
            : (isOuter ? BarConst.barHeight * 2 + BarConst.barGap * 2 : BarConst.barHeight + BarConst.barGap)

        let expandedLeft = lerp(ownFoc, in: 0...1, out: (expandedLeftAt0, expandedLeftAt1), clampLeft: false, clampRight: false)
        let expandedWidth = lerp(
            ownFoc,
            in: 0...1,
            out: isOuter ? (BarConst.barHeight, layout.pillWidth) : (layout.pillWidth, BarConst.barHeight),
            clampLeft: false,
            clampRight: false
        )

        let x = lerp(ownExp, in: 0...1, out: (collapsedLeft, expandedLeft), clampLeft: false, clampRight: false)
        let width = max(lerp(ownExp, in: 0...1, out: (BarConst.avatarSize, expandedWidth), clampLeft: false, clampRight: false), 0)
        let avatarX = lerp(ownExp, in: 0...1, out: (0, BarConst.segmentInset), clampLeft: false, clampRight: false)
        let detailVisibility = ownExp * (isOuter ? ownFoc : (1 - ownFoc))

        GlassCapsule(isVisible: isOwnSideActive) {
            Button(action: action) {
                ZStack(alignment: .topLeading) {
                    // Detail title
                    Text(tab.title)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .tracking(-0.2)
                        .foregroundStyle(palette.text)
                        .lineLimit(1)
                        .frame(width: layout.detailWidth, height: BarConst.barHeight, alignment: .leading)
                        .morphReveal(visibility: detailVisibility)
                        .offset(x: BarConst.segmentInset + BarConst.avatarSize + BarConst.detailGap, y: 0)

                    // Avatar icon circle
                    Circle()
                        .fill(palette.mark)
                        .frame(width: BarConst.avatarSize, height: BarConst.avatarSize)
                        .overlay {
                            Image(systemName: tab.systemImage)
                                .font(.system(size: 20, weight: .medium))
                                .foregroundStyle(palette.text)
                        }
                        .morphReveal(visibility: clarity, isFading: false, minScale: BarConst.pulseMinScale)
                        .offset(x: avatarX, y: BarConst.segmentInset)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tab.title)
            .accessibilityAddTraits(isFocused ? [.isSelected] : [])
        }
        .frame(width: width, height: BarConst.barHeight)
        .offset(x: x, y: 0)
        .opacity(Double(max(0, 1 - oppExp)))
        .allowsHitTesting(mode == .collapsed || isOwnSideActive)
    }

    // MARK: NavigationSegment (Center Pill)

    private var navigationSegment: some View {
        let isCollapsed = mode == .collapsed
        let totalExp = min(leftExpansion + rightExpansion, 1)
        let stripVisibility = 1 - totalExp

        let x = layout.tabStripCollapsedX
            + leftExpansion * (layout.rowWidth - BarConst.barHeight - layout.tabStripCollapsedX)
            - rightExpansion * layout.tabStripCollapsedX
        let width = max(lerp(totalExp, in: 0...1, out: (layout.tabStripWidth, BarConst.barHeight), clampLeft: false, clampRight: false), BarConst.barHeight)

        return GlassCapsule(isVisible: true) {
            ZStack(alignment: .topLeading) {
                // Collapsed tab strip (primary tab(s))
                HStack(spacing: 0) {
                    Button {
                        onSelectPrimary(.home)
                    } label: {
                        Circle()
                            .fill(palette.mark)
                            .frame(width: BarConst.tabCircleSize, height: BarConst.tabCircleSize)
                            .overlay {
                                Image(systemName: ExpandableTab.home.systemImage)
                                    .font(.system(size: BarConst.tabIconSize, weight: .medium))
                                    .foregroundStyle(selectedTab == .home ? palette.accent : palette.text)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(ExpandableTab.home.title)
                    .accessibilityAddTraits(selectedTab == .home ? [.isSelected] : [])
                }
                .frame(width: layout.tabStripWidth, height: BarConst.barHeight)
                .morphReveal(visibility: stripVisibility, minScale: BarConst.stripMinScale)
                .allowsHitTesting(isCollapsed)

                // Expanded collapse button (single active icon)
                Button(action: onCollapse) {
                    Image(systemName: ExpandableTab.home.systemImage)
                        .font(.system(size: BarConst.activeIconSize, weight: .semibold))
                        .foregroundStyle(palette.text)
                        .frame(width: BarConst.barHeight, height: BarConst.barHeight)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Show tabs")
                .morphReveal(visibility: totalExp, minScale: BarConst.iconMinScale)
                .allowsHitTesting(!isCollapsed)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipShape(Capsule())
        }
        .frame(width: width, height: BarConst.barHeight)
        .offset(x: x, y: 0)
    }

    // MARK: ProfileSegment (Right Outer)

    private var profileSegment: some View {
        let isFocused = mode == .profile
        let isRightActive = mode.isRightActive
        let detailVisibility = rightExpansion * rightFocus
        let dotVisibility = 1 - detailVisibility

        let expandedLeft = lerp(
            rightFocus,
            in: 0...1,
            out: (layout.rowWidth - BarConst.barHeight, BarConst.barHeight * 2 + BarConst.barGap * 2),
            clampLeft: false,
            clampRight: false
        )
        let expandedWidth = lerp(rightFocus, in: 0...1, out: (BarConst.barHeight, layout.pillWidth), clampLeft: false, clampRight: false)

        let x = lerp(rightExpansion, in: 0...1, out: (layout.rightOuterCollapsedX, expandedLeft), clampLeft: false, clampRight: false)
        let width = max(lerp(rightExpansion, in: 0...1, out: (BarConst.avatarSize, expandedWidth), clampLeft: false, clampRight: false), 0)
        let avatarX = lerp(rightExpansion, in: 0...1, out: (0, BarConst.segmentInset), clampLeft: false, clampRight: false)

        return GlassCapsule(isVisible: isRightActive) {
            ZStack(alignment: .topLeading) {
                Button {
                    onOpenFocus(.profile, .profile)
                } label: {
                    ZStack(alignment: .topLeading) {
                        // Account name + animated presence caption
                        VStack(alignment: .leading, spacing: 1) {
                            Text(account.name)
                                .font(.system(size: 16, weight: .semibold, design: .rounded))
                                .tracking(-0.2)
                                .foregroundStyle(palette.text)
                                .lineLimit(1)

                            Text(presence.label)
                                .id(presence)
                                .font(.system(size: BarConst.presenceCaptionSize, weight: .medium, design: .rounded))
                                .foregroundStyle(palette.secondaryText)
                                .lineLimit(1)
                                .transition(.opacity)
                                .animation(Motion.animation(.easeInOut(duration: BarConst.presenceCaptionDuration)), value: presence)
                        }
                        .frame(width: layout.profileDetailWidth, height: BarConst.barHeight, alignment: .leading)
                        .morphReveal(visibility: detailVisibility)
                        .offset(x: BarConst.segmentInset + BarConst.avatarSize + BarConst.detailGap, y: 0)

                        // Avatar + PresenceDot badge
                        ZStack(alignment: .bottomTrailing) {
                            Circle()
                                .fill(palette.mark)
                                .frame(width: BarConst.avatarSize, height: BarConst.avatarSize)
                                .overlay {
                                    Image(systemName: ExpandableTab.profile.systemImage)
                                        .font(.system(size: 20, weight: .medium))
                                        .foregroundStyle(isFocused ? palette.accent : palette.text)
                                }

                            PresenceDotView(
                                visibility: dotVisibility,
                                presence: presence,
                                palette: palette
                            )
                            .offset(x: 2, y: 2)
                        }
                        .morphReveal(visibility: clarity, isFading: false, minScale: BarConst.pulseMinScale)
                        .offset(x: avatarX, y: BarConst.segmentInset)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(ExpandableTab.profile.title)
                .accessibilityAddTraits(isFocused ? [.isSelected] : [])

                // Status menu trigger button (right edge inside expanded profile pill)
                let statusInset = (BarConst.barHeight - BarConst.statusButtonSize) / 2
                StatusTriggerButton(
                    presence: presence,
                    isActive: isMenuOpen,
                    palette: palette,
                    action: onToggleMenu
                )
                .morphReveal(visibility: detailVisibility, minScale: BarConst.iconMinScale)
                .offset(x: max(width - BarConst.statusButtonSize - statusInset, 0), y: statusInset)
                .allowsHitTesting(isFocused)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .clipShape(Capsule())
        }
        .frame(width: width, height: BarConst.barHeight)
        .offset(x: x, y: 0)
        .opacity(Double(max(0, 1 - leftExpansion)))
        .allowsHitTesting(mode == .collapsed || isRightActive)
    }
}

// MARK: - Gooey Status Menu (Animatable + Drag-to-Select Highlight)

private struct StatusMenuGooView: View, Animatable {
    var menuProgress: CGFloat
    let presence: PresenceStatus
    let isOpen: Bool
    let palette: BarPalette
    let onSelect: (PresenceStatus) -> Void

    nonisolated var animatableData: CGFloat {
        get { menuProgress }
        set { menuProgress = newValue }
    }

    @State private var highlightIndex: Int = -1
    @State private var highlightOffset: CGFloat = BarConst.menuPadding
    @State private var highlightRadius: CGFloat = BarConst.menuHighlightRadius
    @State private var highlightOpacity: CGFloat = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var options: [PresenceStatus] { PresenceStatus.allCases }

    private var panelHeight: CGFloat {
        CGFloat(options.count) * BarConst.menuRowHeight + BarConst.menuPadding * 2
    }

    var body: some View {
        let geometry = GooGeometry(panelHeight: panelHeight)
        let shape = geometry.rect(at: menuProgress)
        let containerOpacity = lerp(menuProgress, in: 0...0.08, out: (0, 1))
        let contentVisibility = lerp(menuProgress, in: BarConst.gooContentStart...1, out: (0, 1))

        ZStack(alignment: .topLeading) {
            ZStack(alignment: .topLeading) {
                // Inner menu content anchored at (panel.x - shape.x, panel.y - shape.y)
                ZStack(alignment: .topLeading) {
                    // Sliding highlight pill
                    let hlScale = lerp(highlightOpacity, in: 0...1, out: (BarConst.menuHighlightMinScale, 1))
                    RoundedRectangle(cornerRadius: highlightRadius, style: .continuous)
                        .fill(palette.fill)
                        .frame(width: BarConst.menuWidth - BarConst.menuPadding * 2, height: BarConst.menuRowHeight)
                        .scaleEffect(hlScale)
                        .opacity(Double(highlightOpacity))
                        .offset(x: BarConst.menuPadding, y: highlightOffset)

                    VStack(spacing: 0) {
                        ForEach(options) { option in
                            StatusOptionRow(
                                presence: option,
                                isSelected: option == presence,
                                palette: palette
                            )
                            .accessibilityAction {
                                onSelect(option)
                            }
                        }
                    }
                    .padding(BarConst.menuPadding)
                }
                .frame(width: BarConst.menuWidth, height: panelHeight, alignment: .topLeading)
                .morphReveal(visibility: contentVisibility)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let idx = resolveMenuIndex(at: value.location)
                            moveHighlight(to: idx)
                        }
                        .onEnded { value in
                            let idx = resolveMenuIndex(at: value.location)
                            moveHighlight(to: -1)
                            if idx >= 0, idx < options.count {
                                onSelect(options[idx])
                            }
                        }
                )
                .offset(x: geometry.panel.x - shape.x, y: geometry.panel.y - shape.y)
            }
            .frame(width: shape.w, height: shape.h, alignment: .topLeading)
            .background(palette.surface)
            .clipShape(RoundedRectangle(cornerRadius: shape.r, style: .continuous))
            .shadow(color: palette.shadow, radius: 18, x: 0, y: 8)
            .opacity(Double(containerOpacity))
            .offset(x: shape.x, y: shape.y)
            .allowsHitTesting(isOpen)
        }
        .frame(width: geometry.width, height: geometry.height, alignment: .topLeading)
    }

    private func resolveMenuIndex(at point: CGPoint) -> Int {
        guard point.x >= 0, point.x <= BarConst.menuWidth else { return -1 }
        let idx = Int(floor((point.y - BarConst.menuPadding) / BarConst.menuRowHeight))
        return (0..<options.count).contains(idx) ? idx : -1
    }

    private func moveHighlight(to index: Int) {
        if index < 0 {
            highlightIndex = -1
            withAnimation(Motion.animation(BarConst.menuHighlightSpring)) {
                highlightOpacity = 0
            }
            return
        }

        let isEdge = index == 0 || index == options.count - 1
        let targetOffset = BarConst.menuPadding + CGFloat(index) * BarConst.menuRowHeight
        let targetRadius = isEdge ? BarConst.menuHighlightEdgeRadius : BarConst.menuHighlightRadius

        if highlightIndex < 0 {
            // Snap position/radius immediately on first touch
            highlightOffset = targetOffset
            highlightRadius = targetRadius
        } else if highlightIndex != index {
            withAnimation(Motion.animation(BarConst.menuHighlightSpring)) {
                highlightOffset = targetOffset
                highlightRadius = targetRadius
            }
        }

        highlightIndex = index
        withAnimation(Motion.animation(BarConst.menuHighlightSpring)) {
            highlightOpacity = 1
        }
    }
}

private struct StatusOptionRow: View {
    let presence: PresenceStatus
    let isSelected: Bool
    let palette: BarPalette

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                if isSelected {
                    Image(systemName: "checkmark")
                        .font(.system(size: BarConst.menuCheckSize, weight: .bold))
                        .foregroundStyle(palette.text)
                        .transition(.opacity)
                }
            }
            .frame(width: BarConst.menuCheckWidth)
            .animation(Motion.animation(.easeInOut(duration: 0.18)), value: isSelected)

            Text(presence.label)
                .font(.system(size: 17, weight: .medium, design: .rounded))
                .tracking(-0.41)
                .foregroundStyle(palette.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)

            Circle()
                .fill(presence.tintColor(in: palette))
                .frame(width: BarConst.menuOptionIconSize, height: BarConst.menuOptionIconSize)
                .overlay {
                    PresenceGlyphView(
                        presence: presence,
                        size: BarConst.menuOptionGlyphSize,
                        color: presence.inkColor(in: palette)
                    )
                }
        }
        .padding(.leading, 6)
        .padding(.trailing, 8)
        .frame(height: BarConst.menuRowHeight)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(presence.label)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : [.isButton])
    }
}

// MARK: - Status Trigger Button (SpringPressable + PresenceMorph)

private struct StatusTriggerButton: View {
    let presence: PresenceStatus
    let isActive: Bool
    let palette: BarPalette
    let action: () -> Void

    @State private var pulseScale: CGFloat = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(presence.tintColor(in: palette))
                .frame(width: BarConst.statusButtonSize, height: BarConst.statusButtonSize)
                .overlay {
                    PresenceMorphView(
                        presence: presence,
                        size: BarConst.presenceButtonGlyphSize,
                        color: presence.inkColor(in: palette)
                    )
                }
                .animation(Motion.animation(.easeInOut(duration: 0.26)), value: presence)
        }
        .buttonStyle(SpringPressableButtonStyle(reduceMotion: reduceMotion))
        .scaleEffect(pulseScale)
        .onChange(of: presence) { _, _ in
            guard !reduceMotion else { return }
            withAnimation(Motion.animation(BarConst.pulseUpSpring), completionCriteria: .logicallyComplete) {
                pulseScale = BarConst.pulseScale
            } completion: {
                withAnimation(Motion.animation(BarConst.pressOutSpring)) {
                    pulseScale = 1.0
                }
            }
        }
        .accessibilityLabel("Change status")
        .accessibilityValue(presence.label)
    }
}

private struct SpringPressableButtonStyle: ButtonStyle {
    let reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? BarConst.pressScale : 1.0)
            .animation(Motion.animation(configuration.isPressed ? BarConst.pressInSpring : BarConst.pressOutSpring), value: configuration.isPressed)
    }
}

// MARK: - Presence Dot, Morph & Vector Glyph

private struct PresenceDotView: View {
    let visibility: CGFloat
    let presence: PresenceStatus
    let palette: BarPalette

    var body: some View {
        let clamped = min(max(visibility, 0), 1)
        let scale = lerp(clamped, in: 0...1, out: (BarConst.presenceDotMinScale, 1))

        Circle()
            .fill(palette.ring)
            .frame(width: BarConst.presenceDotSize, height: BarConst.presenceDotSize)
            .overlay {
                PresenceMorphView(
                    presence: presence,
                    size: BarConst.presenceDotGlyphSize,
                    color: presence.inkColor(in: palette)
                )
            }
            .opacity(Double(clamped))
            .scaleEffect(scale)
            .allowsHitTesting(false)
    }
}

private struct PresenceMorphView: View {
    let presence: PresenceStatus
    let size: CGFloat
    let color: Color

    @State private var scale: CGFloat = 1.0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        PresenceGlyphView(presence: presence, size: size, color: color)
            .scaleEffect(scale)
            .onChange(of: presence) { _, _ in
                guard !reduceMotion else { return }
                withAnimation(Motion.animation(BarConst.presenceMorphSpring), completionCriteria: .logicallyComplete) {
                    scale = 0.78
                } completion: {
                    withAnimation(Motion.animation(BarConst.presenceMorphSpring)) {
                        scale = 1.0
                    }
                }
            }
            .allowsHitTesting(false)
    }
}

private struct PresenceGlyphView: View {
    let presence: PresenceStatus
    let size: CGFloat
    let color: Color

    var body: some View {
        PresenceGlyphShape(presence: presence)
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
    }
}

/// Exact 16x16 even-odd vector paths matching PRESENCE_APPEARANCES in TypeScript.
private struct PresenceGlyphShape: Shape {
    let presence: PresenceStatus

    func path(in rect: CGRect) -> Path {
        let sx = rect.width / 16.0
        let sy = rect.height / 16.0
        var path = Path()

        // Outer circle (0, 0, 16, 16)
        let outer = CGRect(x: 0, y: 0, width: 16 * sx, height: 16 * sy)

        switch presence {
        case .online:
            path.addEllipse(in: outer)

        case .busy:
            path.addEllipse(in: outer)
            let pill = CGRect(x: 2 * sx, y: 6 * sy, width: 12 * sx, height: 4 * sy)
            path.addRoundedRect(in: pill, cornerSize: CGSize(width: 2 * sx, height: 2 * sy))

        case .invisible:
            path.addEllipse(in: outer)
            let inner = CGRect(x: 4 * sx, y: 4 * sy, width: 8 * sx, height: 8 * sy)
            path.addEllipse(in: inner)

        case .idle:
            // Crescent: circle at (8,8) r=8 clipped by subtracting circle at (4,4) r=8
            // Using exact arc intersection of the two circles
            let center = CGPoint(x: 8 * sx, y: 8 * sy)
            let r = 8 * min(sx, sy)
            let cutoutCenter = CGPoint(x: 4 * sx, y: 4 * sy)

            // Exact intersection angles between (8,8,r=8) and (4,4,r=8)
            // cos(θ) = d / (2r) = (4√2) / 16 = √2 / 4 ≈ 0.353553 -> α ≈ 69.295°
            // Base angle from (8,8) to (4,4) is -135° (225°)
            let alpha = acos(sqrt(2.0) / 4.0)
            let baseOuter = -3.0 * .pi / 4.0
            let startOuter = baseOuter + alpha
            let endOuter = baseOuter - alpha + 2.0 * .pi

            let baseInner = .pi / 4.0
            let startInner = baseInner + alpha
            let endInner = baseInner - alpha

            path.addArc(center: center, radius: r, startAngle: .radians(startOuter), endAngle: .radians(endOuter), clockwise: false)
            path.addArc(center: cutoutCenter, radius: r, startAngle: .radians(startInner), endAngle: .radians(endInner), clockwise: true)
            path.closeSubpath()
        }

        return path
    }
}

// MARK: - GlassSurface & MorphReveal Helpers

private struct GlassCapsule<Content: View>: View {
    let isVisible: Bool
    @ViewBuilder let content: () -> Content

    var body: some View {
        ZStack {
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
                .opacity(isVisible ? 1 : 0)
            content()
        }
        .clipShape(Capsule(style: .continuous))
    }
}

private extension View {
    func morphReveal(
        visibility: CGFloat,
        isFading: Bool = true,
        minScale: CGFloat = BarConst.morphRevealDefaultMinScale
    ) -> some View {
        let clamped = min(max(visibility, 0), 1)
        let scale = lerp(clamped, in: 0...1, out: (minScale, 1))
        return self
            .opacity(isFading ? Double(clamped) : 1.0)
            .scaleEffect(scale)
    }
}

// MARK: - Example Usage & Preview

public struct ExpandableTabBarDemoView: View {
    @State private var selectedTab: ExpandableTab = .home
    @State private var presence: PresenceStatus = .invisible

    private let account = BarAccount(id: "kedi", name: "Kedi", initials: "KA")

    public init() {}

    public var body: some View {
        ZStack {
            // Replace with your app's screens / NavigationStacks
            Group {
                switch selectedTab {
                case .settings:
                    Color.blue.opacity(0.08).overlay(Text("Réglages").font(.largeTitle.bold()))
                case .tags:
                    Color.purple.opacity(0.08).overlay(Text("Tags").font(.largeTitle.bold()))
                case .home:
                    Color.green.opacity(0.08).overlay(Text("Accueil").font(.largeTitle.bold()))
                case .favorites:
                    Color.orange.opacity(0.08).overlay(Text("Favoris").font(.largeTitle.bold()))
                case .profile:
                    Color.pink.opacity(0.08).overlay(Text("Profil — \(presence.label)").font(.largeTitle.bold()))
                }
            }
            .ignoresSafeArea()

            ExpandableTabBar(
                selectedTab: $selectedTab,
                presence: $presence,
                account: account
            )
        }
    }
}

#Preview {
    ExpandableTabBarDemoView()
}
