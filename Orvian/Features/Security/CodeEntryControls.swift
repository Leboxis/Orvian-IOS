import SwiftUI

/// Indicateur de points PIN lumineux avec secousse douce lors d'une saisie erronée.
struct CodeDotsRow: View {
    let enteredCount: Int
    let totalCount: Int
    let shakeTrigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let disabled = reduceMotion
        HStack(spacing: 16) {
            ForEach(0..<max(1, totalCount), id: \.self) { index in
                let filled = index < enteredCount
                Circle()
                    .fill(filled ? OrvianTheme.accent : OrvianTheme.recessedSurface)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                filled ? OrvianTheme.accent : OrvianTheme.hairline,
                                lineWidth: 1.5
                            )
                    )
                    .frame(width: 15, height: 15)
                    .scaleEffect(filled ? 1.14 : 1.0)
                    .shadow(color: filled ? OrvianTheme.accent.opacity(0.42) : .clear, radius: 6)
                    .animation(reduceMotion ? nil : Motion.snappy, value: enteredCount)
            }
        }
        .keyframeAnimator(initialValue: 0.0, trigger: shakeTrigger) { content, offset in
            content.offset(x: disabled ? 0 : offset)
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(10, duration: 0.06)
                LinearKeyframe(-10, duration: 0.08)
                LinearKeyframe(7, duration: 0.07)
                LinearKeyframe(-5, duration: 0.06)
                LinearKeyframe(0, duration: 0.06)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Code saisi : \(enteredCount) sur \(totalCount) chiffres")
    }
}

/// Pavé numérique tactile en verre sculpté (cibles >= 56x56 pt).
struct NumericKeypadView: View {
    var isDisabled: Bool = false
    var showBiometricButton: Bool = false
    var biometricSymbol: String = "faceid"
    var biometricLabel: String = "Déverrouiller avec Face ID"
    var compact: Bool = false
    let onDigit: (String) -> Void
    let onBackspace: () -> Void
    var onBiometric: (() -> Void)? = nil

    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true

    private var buttonSize: CGFloat { compact ? 56 : 76 }
    private var rowSpacing: CGFloat { compact ? 10 : 16 }
    private var columnSpacing: CGFloat { compact ? 16 : 24 }

    var body: some View {
        GlassEffectContainer(spacing: 16) {
            VStack(spacing: rowSpacing) {
                keyRow(["1", "2", "3"])
                keyRow(["4", "5", "6"])
                keyRow(["7", "8", "9"])
                HStack(spacing: columnSpacing) {
                    leadingBottomButton
                    digitButton("0")
                    backspaceButton
                }
            }
        }
        .disabled(isDisabled)
    }

    private func keyRow(_ digits: [String]) -> some View {
        HStack(spacing: columnSpacing) {
            ForEach(digits, id: \.self) { digit in
                digitButton(digit)
            }
        }
    }

    private func digitButton(_ digit: String) -> some View {
        Button {
            onDigit(digit)
        } label: {
            Text(digit)
                .font(.system(size: compact ? 22 : 29, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(OrvianTheme.inkPrimary)
                .frame(width: buttonSize, height: buttonSize)
                .orvianGlass(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(OrvianPressButtonStyle(scale: 0.92))
        .hoverEffect(.highlight)
        .sensoryFeedback(.impact(weight: .light), trigger: digit) { _, _ in hapticsEnabled }
        .accessibilityLabel(digit)
    }

    @ViewBuilder
    private var leadingBottomButton: some View {
        if showBiometricButton, let onBiometric {
            Button(action: onBiometric) {
                Image(systemName: biometricSymbol)
                    .font(.system(size: compact ? 20 : 25, weight: .medium))
                    .foregroundStyle(OrvianTheme.accent)
                    .frame(width: buttonSize, height: buttonSize)
                    .contentShape(Circle())
            }
            .buttonStyle(OrvianPressButtonStyle(scale: 0.92))
            .hoverEffect(.highlight)
            .accessibilityLabel(biometricLabel)
        } else {
            Color.clear
                .frame(width: buttonSize, height: buttonSize)
                .accessibilityHidden(true)
        }
    }

    private var backspaceButton: some View {
        Button(action: onBackspace) {
            Image(systemName: "delete.left")
                .font(.system(size: compact ? 18 : 22, weight: .medium))
                .foregroundStyle(OrvianTheme.inkSecondary)
                .frame(width: buttonSize, height: buttonSize)
                .contentShape(Circle())
        }
        .buttonStyle(OrvianPressButtonStyle(scale: 0.92))
        .hoverEffect(.highlight)
        .accessibilityLabel("Effacer")
    }
}
