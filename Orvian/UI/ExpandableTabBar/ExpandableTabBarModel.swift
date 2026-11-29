import CoreGraphics
import Foundation

/// Active focus state of the expandable bottom tab bar.
enum ExpandableTabBarMode: Equatable, Sendable {
    case collapsed
    case workspace
    case profile
}

/// Presence status options shown in the profile badge and gooey menu.
enum PresenceStatus: String, CaseIterable, Identifiable, Sendable {
    case online
    case idle
    case busy
    case invisible

    var id: String { rawValue }
}

/// Actions driving transitions of `ExpandableTabBarState`.
enum ExpandableTabBarAction: Equatable, Sendable {
    case open(ExpandableTabBarMode)
    case collapse
    case dismiss
    case toggleMenu
    case selectPresence(PresenceStatus)
}

/// State machine mirroring the reference expandable bar reducer.
struct ExpandableTabBarState: Equatable, Sendable {
    var mode: ExpandableTabBarMode = .collapsed
    var presence: PresenceStatus = .invisible
    var isMenuOpen = false

    mutating func apply(_ action: ExpandableTabBarAction) {
        switch action {
        case let .open(target):
            guard target != .collapsed else {
                isMenuOpen = false
                mode = .collapsed
                return
            }
            if mode != target {
                isMenuOpen = false
                mode = target
            }
        case .collapse:
            isMenuOpen = false
            mode = .collapsed
        case .dismiss:
            if isMenuOpen {
                isMenuOpen = false
            } else {
                mode = .collapsed
            }
        case .toggleMenu:
            isMenuOpen.toggle()
        case let .selectPresence(next):
            presence = next
            isMenuOpen = false
        }
    }
}

/// Precomputed horizontal geometry for a given bar row width.
struct ExpandableBarLayout: Equatable, Sendable {
    static let barHeight: CGFloat = 62
    static let barGap: CGFloat = 10
    static let avatarSize: CGFloat = 44
    static let segmentInset: CGFloat = (barHeight - avatarSize) / 2
    static let accessoryPadding: CGFloat = 6
    static let accessoryGap: CGFloat = 4
    static let detailGap: CGFloat = 10
    static let statusButtonSize: CGFloat = 40
    static let compactLabelThreshold: CGFloat = 330

    let rowWidth: CGFloat
    let accessoryWidth: CGFloat
    let tabStripWidth: CGFloat
    let pillWidth: CGFloat
    let workspaceCollapsedX: CGFloat
    let profileCollapsedX: CGFloat
    let detailWidth: CGFloat
    let profileDetailWidth: CGFloat
    let showsTabLabels: Bool
    let avatarSize: CGFloat
    let accessoryPadding: CGFloat

    static func resolve(rowWidth: CGFloat) -> ExpandableBarLayout {
        let clampedWidth = max(rowWidth, barHeight * 2 + barGap * 2 + 40)
        let accessoryWidth = accessoryPadding * 2 + avatarSize * 2 + accessoryGap
        let tabStripWidth = max(clampedWidth - barGap - accessoryWidth, barHeight)
        let pillWidth = max(clampedWidth - barHeight * 2 - barGap * 2, barHeight)
        let workspaceCollapsedX = tabStripWidth + barGap + accessoryPadding
        let profileCollapsedX = workspaceCollapsedX + avatarSize + accessoryGap
        let detailWidth = max(pillWidth - segmentInset * 2 - avatarSize - detailGap, 0)
        let profileDetailWidth = max(detailWidth - statusButtonSize - detailGap, 0)

        return ExpandableBarLayout(
            rowWidth: clampedWidth,
            accessoryWidth: accessoryWidth,
            tabStripWidth: tabStripWidth,
            pillWidth: pillWidth,
            workspaceCollapsedX: workspaceCollapsedX,
            profileCollapsedX: profileCollapsedX,
            detailWidth: detailWidth,
            profileDetailWidth: profileDetailWidth,
            showsTabLabels: clampedWidth >= compactLabelThreshold,
            avatarSize: avatarSize,
            accessoryPadding: accessoryPadding
        )
    }
}

/// Axis-aligned rounded rectangle used by gooey menu interpolation.
struct GooRect: Equatable, Sendable {
    var x: CGFloat
    var y: CGFloat
    var w: CGFloat
    var h: CGFloat
    var r: CGFloat

    var cgRect: CGRect {
        CGRect(x: x, y: y, width: w, height: h)
    }
}

/// Container and anchor geometry for the Canvas gooey status menu.
struct GooGeometry: Equatable, Sendable {
    static let menuWidth: CGFloat = 228
    static let menuRadius: CGFloat = 26
    static let menuPadding: CGFloat = 6
    static let menuRowHeight: CGFloat = 44
    static let menuGap: CGFloat = 12
    static let gooPadding: CGFloat = 40

    let width: CGFloat
    let height: CGFloat
    let panel: GooRect
    let trigger: GooRect

    static func resolve(panelHeight: CGFloat) -> GooGeometry {
        let barHeight = ExpandableBarLayout.barHeight
        let statusSize = ExpandableBarLayout.statusButtonSize
        let buttonInset = (barHeight - statusSize) / 2
        let rowTop = gooPadding + panelHeight + menuGap

        return GooGeometry(
            width: menuWidth + gooPadding * 2,
            height: rowTop + barHeight + gooPadding,
            panel: GooRect(x: gooPadding, y: gooPadding, w: menuWidth, h: panelHeight, r: menuRadius),
            trigger: GooRect(
                x: gooPadding + menuWidth - buttonInset - statusSize,
                y: rowTop + buttonInset,
                w: statusSize,
                h: statusSize,
                r: statusSize / 2
            )
        )
    }
}

/// Pure interpolation helpers for blur pulses, gooey metaballs, and menu hit-testing.
enum ExpandableTabBarMath {
    private static let gooRiseEnd: CGFloat = 0.55
    private static let gooDetachStart: CGFloat = 0.15
    private static let gooDetachEnd: CGFloat = 0.75
    private static let gooSpreadStart: CGFloat = 0.2
    private static let gooNeckOverlap: CGFloat = 14
    private static let gooSwell: CGFloat = 0.14

    static func resolveBlurPulse(_ progress: CGFloat) -> CGFloat {
        let clamped = min(max(progress, 0), 1)
        return sin(.pi * clamped)
    }

    static func resolveGooRect(geometry: GooGeometry, progress: CGFloat) -> GooRect {
        let from = geometry.trigger
        let to = geometry.panel

        let top = interpolate(progress, in: 0...gooRiseEnd, out: from.y...to.y, clamp: true)
        let bottom = interpolate(
            progress,
            in: gooDetachStart...gooDetachEnd,
            out: (from.y + from.h)...(to.y + to.h),
            clamp: true
        )
        let left = interpolate(
            progress,
            in: gooSpreadStart...1,
            out: from.x...to.x,
            clampLeft: true,
            clampRight: false
        )
        let right = interpolate(
            progress,
            in: gooSpreadStart...1,
            out: (from.x + from.w)...(to.x + to.w),
            clamp: true
        )
        let spread = interpolate(progress, in: gooSpreadStart...1, out: 0...1, clamp: true)

        let width = max(right - left, 0)
        let height = max(bottom - top, 0)
        let roundest = min(width, height) / 2
        let radius = min(interpolate(spread, in: 0...1, out: roundest...to.r, clamp: false), roundest)

        return GooRect(x: left, y: top, w: width, h: height, r: radius)
    }

    static func resolveGooNeck(geometry: GooGeometry, blob: GooRect, progress: CGFloat) -> GooRect {
        let trigger = geometry.trigger
        let factor = piecewiseLinear(progress, steps: [0, 0.45, 0.85], values: [1, 0.55, 0])
        let width = trigger.w * factor
        let top = blob.y + blob.h - gooNeckOverlap
        let bottom = trigger.y + trigger.h / 2

        return GooRect(
            x: trigger.x + (trigger.w - width) / 2,
            y: top,
            w: width,
            h: max(bottom - top, 0),
            r: width / 2
        )
    }

    static func resolveGooSwell(trigger: GooRect, progress: CGFloat) -> GooRect {
        let pull = resolveBlurPulse(progress)
        let scale = 1 + gooSwell * pull
        let width = trigger.w * scale
        let height = trigger.h * scale

        return GooRect(
            x: trigger.x - (width - trigger.w) / 2,
            y: trigger.y - (height - trigger.h) / 2,
            w: width,
            h: height,
            r: trigger.r * scale
        )
    }

    static func resolveMenuIndex(y: CGFloat, rowHeight: CGFloat, padding: CGFloat, count: Int) -> Int? {
        guard count > 0, rowHeight > 0 else { return nil }
        let raw = floor((y - padding) / rowHeight)
        let index = Int(raw)
        return (0..<count).contains(index) ? index : nil
    }

    static func interpolate(
        _ value: CGFloat,
        in domain: ClosedRange<CGFloat>,
        out range: ClosedRange<CGFloat>,
        clamp: Bool
    ) -> CGFloat {
        interpolate(value, in: domain, out: range, clampLeft: clamp, clampRight: clamp)
    }

    static func interpolate(
        _ value: CGFloat,
        in domain: ClosedRange<CGFloat>,
        out range: ClosedRange<CGFloat>,
        clampLeft: Bool,
        clampRight: Bool
    ) -> CGFloat {
        let span = domain.upperBound - domain.lowerBound
        guard abs(span) > .ulpOfOne else { return range.lowerBound }
        var t = (value - domain.lowerBound) / span
        if clampLeft { t = max(t, 0) }
        if clampRight { t = min(t, 1) }
        return range.lowerBound + (range.upperBound - range.lowerBound) * t
    }

    private static func piecewiseLinear(_ value: CGFloat, steps: [CGFloat], values: [CGFloat]) -> CGFloat {
        guard let firstStep = steps.first, let firstVal = values.first, steps.count == values.count else {
            return 0
        }
        if value <= firstStep { return firstVal }
        for index in 1..<steps.count {
            if value <= steps[index] {
                return interpolate(
                    value,
                    in: steps[index - 1]...steps[index],
                    out: values[index - 1]...values[index],
                    clamp: true
                )
            }
        }
        return values.last ?? 0
    }
}
