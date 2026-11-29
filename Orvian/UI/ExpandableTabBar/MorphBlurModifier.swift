import SwiftUI

/// Animates opacity, scale, and Gaussian blur cleanly across a 0...1 visibility curve.
struct AnimatableMorphBlur: ViewModifier, Animatable {
    var visibility: CGFloat
    let isFading: Bool
    let minScale: CGFloat
    let maxRadius: CGFloat

    var animatableData: CGFloat {
        get { visibility }
        set { visibility = newValue }
    }

    func body(content: Content) -> some View {
        let clamped = min(max(visibility, 0), 1)
        let scale = minScale + (1 - minScale) * clamped
        let radius = maxRadius * (1 - clamped)
        return content
            .opacity(isFading ? clamped : 1)
            .scaleEffect(scale)
            .blur(radius: radius)
    }
}

/// Pulses blur and scale momentarily at mid-transition (`sin(π * progress)`).
struct AnimatableBlurPulse: ViewModifier, Animatable {
    var progress: CGFloat
    let maxRadius: CGFloat
    let minScale: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let pulse = ExpandableTabBarMath.resolveBlurPulse(progress)
        let scale = 1 - (1 - minScale) * pulse
        let radius = maxRadius * pulse
        return content
            .scaleEffect(scale)
            .blur(radius: radius)
    }
}

extension View {
    func morphBlur(
        visibility: CGFloat,
        isFading: Bool = true,
        minScale: CGFloat = 0.9,
        maxRadius: CGFloat = ExpandableBarTokens.morphBlurRadius
    ) -> some View {
        modifier(AnimatableMorphBlur(
            visibility: visibility,
            isFading: isFading,
            minScale: minScale,
            maxRadius: maxRadius
        ))
    }

    func blurPulse(
        progress: CGFloat,
        maxRadius: CGFloat = ExpandableBarTokens.pulseBlurRadius,
        minScale: CGFloat = ExpandableBarTokens.pulseMinScale
    ) -> some View {
        modifier(AnimatableBlurPulse(
            progress: progress,
            maxRadius: maxRadius,
            minScale: minScale
        ))
    }
}
