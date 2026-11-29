import SwiftUI

/// Morphs a 16×16 circular presence glyph by subtracting an animatable rounded cutout.
struct PresenceGlyphShape: Shape {
    var cutoutX: CGFloat
    var cutoutY: CGFloat
    var cutoutWidth: CGFloat
    var cutoutHeight: CGFloat
    var cutoutRadius: CGFloat

    init(cutout: GooRect) {
        self.cutoutX = cutout.x
        self.cutoutY = cutout.y
        self.cutoutWidth = cutout.w
        self.cutoutHeight = cutout.h
        self.cutoutRadius = cutout.r
    }

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, CGFloat>> {
        get {
            AnimatablePair(
                AnimatablePair(cutoutX, cutoutY),
                AnimatablePair(AnimatablePair(cutoutWidth, cutoutHeight), cutoutRadius)
            )
        }
        set {
            cutoutX = newValue.first.first
            cutoutY = newValue.first.second
            cutoutWidth = newValue.second.first.first
            cutoutHeight = newValue.second.first.second
            cutoutRadius = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let scaleX = rect.width / 16
        let scaleY = rect.height / 16
        var path = Path()
        path.addEllipse(in: rect)
        if cutoutWidth > 0.01 && cutoutHeight > 0.01 {
            let hole = CGRect(
                x: rect.minX + cutoutX * scaleX,
                y: rect.minY + cutoutY * scaleY,
                width: cutoutWidth * scaleX,
                height: cutoutHeight * scaleY
            )
            let radius = min(cutoutRadius * min(scaleX, scaleY), min(hole.width, hole.height) / 2)
            path.addRoundedRect(in: hole, cornerSize: CGSize(width: radius, height: radius))
        }
        return path
    }
}

struct PresenceGlyph: View {
    let presence: PresenceStatus
    let size: CGFloat
    let color: Color

    var body: some View {
        PresenceGlyphShape(cutout: presence.cutoutRect)
            .fill(color, style: FillStyle(eoFill: true))
            .frame(width: size, height: size)
            .clipShape(Circle())
            .animation(Motion.animation(ExpandableBarTokens.presenceMorphSpring), value: presence)
    }
}

struct PresenceDot: View {
    let isVisible: Bool
    let presence: PresenceStatus
    let palette: ExpandablePalette

    var body: some View {
        ZStack {
            Circle()
                .fill(palette.ring)
            PresenceGlyph(
                presence: presence,
                size: ExpandableBarTokens.presenceDotGlyphSize,
                color: presence.ink(in: palette)
            )
        }
        .frame(width: ExpandableBarTokens.presenceDotSize, height: ExpandableBarTokens.presenceDotSize)
        .scaleEffect(isVisible ? 1 : ExpandableBarTokens.presenceDotMinScale)
        .opacity(isVisible ? 1 : 0)
        .accessibilityHidden(true)
    }
}

struct PresenceCaption: View {
    let presence: PresenceStatus
    let color: Color

    var body: some View {
        Text(presence.title)
            .font(.system(size: 13, weight: .regular, design: .rounded))
            .foregroundStyle(color)
            .lineLimit(1)
            .id(presence)
            .transition(.opacity.combined(with: .scale(scale: 0.96)))
            .animation(Motion.animation(ExpandableBarTokens.presenceCaptionAnimation), value: presence)
    }
}

struct StatusButton: View {
    let presence: PresenceStatus
    let isActive: Bool
    let palette: ExpandablePalette
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(presence.tint(in: palette))
                PresenceGlyph(
                    presence: presence,
                    size: ExpandableBarTokens.presenceButtonGlyphSize,
                    color: presence.ink(in: palette)
                )
            }
            .frame(width: ExpandableBarLayout.statusButtonSize, height: ExpandableBarLayout.statusButtonSize)
            .scaleEffect(isActive ? 0.94 : 1)
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Changer le statut")
        .accessibilityValue(presence.title)
    }
}

struct VerifiedTitle: View {
    let title: String
    let palette: ExpandablePalette

    var body: some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(palette.text)
                .lineLimit(1)
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: ExpandableBarTokens.verifiedIconSize))
                .foregroundStyle(palette.accent)
                .accessibilityHidden(true)
        }
    }
}

/// Local vector chevron emblem for the Workspace card, matching the Expo mark.
struct ExpoMarkView: View {
    let size: CGFloat
    let palette: ExpandablePalette

    var body: some View {
        ZStack {
            Circle()
                .fill(palette.mark)
            ExpoChevronShape()
                .stroke(palette.text, style: StrokeStyle(lineWidth: size * 0.11, lineCap: .round, lineJoin: .round))
                .frame(width: size * 0.48, height: size * 0.44)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct ExpoChevronShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.maxY - rect.height * 0.08))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.1))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.12, y: rect.maxY - rect.height * 0.08))
        return path
    }
}

/// Local monogram avatar for the Profile card with zero network dependency.
struct ProfileAvatarView: View {
    let size: CGFloat
    let initials: String
    let palette: ExpandablePalette

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [palette.initials, palette.accent],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Text(initials)
                .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
