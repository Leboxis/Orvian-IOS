import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Centralise les animations et le réglage système « Réduire l'animation ».
enum Motion {
    nonisolated(unsafe) private static var reduceMotion = false

    static let snappy = Animation.spring(duration: 0.32, bounce: 0.16)
    static let smooth = Animation.smooth(duration: 0.28)
    static let gentle = Animation.spring(duration: 0.42, bounce: 0.08)
    static let interactive = Animation.interactiveSpring(response: 0.28, dampingFraction: 0.86)

    static func publish(reduceMotion: Bool) {
        Motion.reduceMotion = reduceMotion
    }

    static func animation(_ animation: Animation) -> Animation? {
        reduceMotion ? nil : animation
    }

    @MainActor
    static func withoutNavigationAnimation(_ action: () -> Void) {
        var transaction = Transaction()
        transaction.animation = nil
        transaction.disablesAnimations = true

        #if canImport(UIKit)
        let freezesSystemChrome = UIDevice.current.userInterfaceIdiom != .pad
        if freezesSystemChrome { UIView.setAnimationsEnabled(false) }
        withTransaction(transaction, action)
        if freezesSystemChrome {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                UIView.setAnimationsEnabled(true)
            }
        }
        #else
        withTransaction(transaction, action)
        #endif
    }
}

extension View {
    func reduceMotionGate() -> some View {
        modifier(ReduceMotionGate())
    }
}

private struct ReduceMotionGate: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .onAppear { Motion.publish(reduceMotion: reduceMotion) }
            .onChange(of: reduceMotion) { _, enabled in
                Motion.publish(reduceMotion: enabled)
            }
    }
}
