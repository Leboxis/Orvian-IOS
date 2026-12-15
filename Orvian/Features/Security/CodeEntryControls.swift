import SwiftUI
import UIKit

/// Points affichant la progression de la saisie d'un code, centrés sous le titre.
struct CodeDots: View {
    let filledCount: Int
    let length: Int
    var isError = false

    @ScaledMetric(relativeTo: .body) private var scaledDotSize: CGFloat = 18
    @ScaledMetric(relativeTo: .body) private var scaledSpacing: CGFloat = 18

    init(filledCount: Int, length: Int, isError: Bool = false) {
        self.filledCount = filledCount
        self.length = length
        self.isError = isError
    }

    private var dotSize: CGFloat { min(scaledDotSize, 26) }
    private var spacing: CGFloat { min(scaledSpacing, 24) }

    var body: some View {
        HStack(spacing: spacing) {
            ForEach(0..<length, id: \.self) { index in
                let isFilled = filledCount > index
                Circle()
                    .fill(dotColor.opacity(isFilled ? 0.85 : 0.08))
                    .overlay {
                        if !isFilled {
                            Circle().strokeBorder(dotColor.opacity(0.18), lineWidth: 1)
                        }
                    }
                    .frame(width: dotSize, height: dotSize)
                    .scaleEffect(filledCount == index + 1 ? 1.12 : 1)
                    .animation(Motion.animation(.snappy(duration: 0.18)), value: filledCount)
            }
        }
    }

    private var dotColor: Color { isError ? .red : .primary }
}

/// Pavé numérique 3×4 (chiffres + effacement) partagé par l'écran de
/// verrouillage et les feuilles de configuration du code.
/// Les touches et les chiffres suivent Dynamic Type, avec un plafond pour
/// que trois colonnes tiennent encore sur l'iPhone le plus étroit.
struct CodeKeypad: View {
    var onDigit: (String) -> Void
    var onDelete: () -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title2) private var scale: CGFloat = 1

    private let rows: [[String]] = [
        ["1", "2", "3"],
        ["4", "5", "6"],
        ["7", "8", "9"],
        ["", "0", "delete"],
    ]

    init(onDigit: @escaping (String) -> Void, onDelete: @escaping () -> Void) {
        self.onDigit = onDigit
        self.onDelete = onDelete
    }

    private var keyWidth: CGFloat {
        let base: CGFloat = horizontalSizeClass == .regular ? 92 : 76
        let maximum: CGFloat = horizontalSizeClass == .regular ? 128 : 84
        return min(max(base, base * min(scale, 1.35)), maximum)
    }

    private var keyHeight: CGFloat {
        let base: CGFloat = horizontalSizeClass == .regular ? 76 : 64
        let maximum: CGFloat = horizontalSizeClass == .regular ? 112 : 88
        return min(max(base, base * min(scale, 1.35)), maximum)
    }

    private var digitSize: CGFloat { min(26 * min(scale, 1.6), 40) }
    private var deleteSize: CGFloat { min(21 * min(scale, 1.5), 32) }
    private var horizontalSpacing: CGFloat { dynamicTypeSize.isAccessibilitySize ? 12 : 24 }
    private var verticalSpacing: CGFloat { dynamicTypeSize.isAccessibilitySize ? 10 : 14 }

    var body: some View {
        VStack(spacing: verticalSpacing) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: horizontalSpacing) {
                    ForEach(row, id: \.self) { key in
                        keyButton(key)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func keyButton(_ key: String) -> some View {
        if key.isEmpty {
            Color.clear.frame(width: keyWidth, height: keyHeight)
        } else if key == "delete" {
            Button(action: onDelete) {
                Image(systemName: "delete.left")
                    .font(.system(size: deleteSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: keyWidth, height: keyHeight)
                    .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel("Supprimer le dernier chiffre")
        } else {
            Button { onDigit(key) } label: {
                Text(key)
                    .font(.system(size: digitSize, weight: .medium))
                    .foregroundStyle(.primary)
                    .frame(width: keyWidth, height: keyHeight)
                    .background(DS.Surface.card, in: RoundedRectangle(cornerRadius: DS.cardRadius, style: .continuous))
            }
            .buttonStyle(KeypadButtonStyle())
            .accessibilityLabel("Chiffre \(key)")
        }
    }
}

private struct KeypadButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.92 : 1)
            .opacity(configuration.isPressed ? 0.65 : 1)
            .animation(Motion.animation(.snappy(duration: 0.12)), value: configuration.isPressed)
    }
}

/// Oscillation horizontale signalant une saisie erronée. Anime
/// `animatableData` de n vers n+1 pour produire trois allers-retours.
struct ShakeEffect: GeometryEffect {
    var travel: CGFloat = 9
    var shakesPerUnit: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(
                translationX: travel * sin(animatableData * .pi * shakesPerUnit * 2),
                y: 0
            )
        )
    }
}

/// Retours haptiques du pavé, respectant le réglage « Retours haptiques ».
enum AppLockHaptics {
    private static var isEnabled: Bool {
        UserDefaults.standard.object(forKey: "hapticFeedbackEnabled") as? Bool ?? true
    }

    static func keyPress() {
        guard isEnabled else { return }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func failure() {
        guard isEnabled else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.error)
    }
}
