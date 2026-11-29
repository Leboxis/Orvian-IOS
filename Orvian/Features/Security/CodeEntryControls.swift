import SwiftUI

/// Indicateur de points PIN avec secousse douce lors d'une saisie erronée.
struct CodeDotsRow: View {
    let enteredCount: Int
    let totalCount: Int
    let shakeTrigger: Int

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 14) {
            ForEach(0..<max(1, totalCount), id: \.self) { index in
                let filled = index < enteredCount
                Circle()
                    .fill(filled ? OrvianTheme.inkPrimary : OrvianTheme.recessedSurface)
                    .overlay(
                        Circle()
                            .strokeBorder(
                                filled ? OrvianTheme.inkPrimary : OrvianTheme.hairline,
                                lineWidth: 1.5
                            )
                    )
                    .frame(width: 14, height: 14)
                    .scaleEffect(filled ? 1.08 : 1.0)
                    .animation(reduceMotion ? nil : Motion.snappy, value: enteredCount)
            }
        }
        .keyframeAnimator(initialValue: 0.0, trigger: shakeTrigger) { [reduceMotion] content, offset in
            content.offset(x: reduceMotion ? 0 : offset)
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

/// Pavé numérique tactile (cibles >= 44x44 pt, 68x68 pt en taille confortable).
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

    private var buttonSize: CGFloat { compact ? 54 : 72 }
    private var rowSpacing: CGFloat { compact ? 10 : 14 }
    private var columnSpacing: CGFloat { compact ? 16 : 24 }

    var body: some View {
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
                .font(.system(size: compact ? 22 : 28, weight: .regular, design: .rounded).monospacedDigit())
                .foregroundStyle(OrvianTheme.inkPrimary)
                .frame(width: buttonSize, height: buttonSize)
                .background(OrvianTheme.surface, in: Circle())
                .overlay(Circle().strokeBorder(OrvianTheme.hairline, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(KeypadPressStyle())
        .hoverEffect(.highlight)
        .sensoryFeedback(.impact(weight: .light), trigger: digit) { _, _ in hapticsEnabled }
        .accessibilityLabel(digit)
    }

    @ViewBuilder
    private var leadingBottomButton: some View {
        if showBiometricButton, let onBiometric {
            Button(action: onBiometric) {
                Image(systemName: biometricSymbol)
                    .font(.system(size: compact ? 20 : 24, weight: .medium))
                    .foregroundStyle(OrvianTheme.accent)
                    .frame(width: buttonSize, height: buttonSize)
                    .contentShape(Circle())
            }
            .buttonStyle(KeypadPressStyle())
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
        .buttonStyle(KeypadPressStyle())
        .hoverEffect(.highlight)
        .accessibilityLabel("Effacer")
    }
}

private struct KeypadPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1.0)
            .opacity(configuration.isPressed ? 0.72 : 1.0)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
