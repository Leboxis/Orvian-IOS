import LocalAuthentication
import SwiftUI

struct AppLockView: View {
    var autoPromptBiometrics: Bool = true
    var onBiometricUnlock: (() -> Void)? = nil
    let onUnlock: () -> Void

    @Environment(\.scenePhase) private var scenePhase
    @State private var enteredCode = ""
    @State private var shakeTrigger = 0
    @State private var errorMessage: String?
    @State private var retryRemaining = 0
    @State private var isVerifying = false
    @State private var activeBiometricContext: LAContext?
    @State private var viewHeight: CGFloat = 600
    @State private var biometricUnlocked = false

    private var requiredLength: Int { max(4, AppLockStore.codeLength) }
    private var isCompactHeight: Bool { viewHeight < 480 }

    private var biometricType: LABiometryType {
        let context = LAContext()
        _ = context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
        return context.biometryType
    }

    private var canUseBiometrics: Bool {
        let context = LAContext()
        return context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil)
    }

    private var biometricSymbol: String {
        biometricType == .touchID ? "touchid" : "faceid"
    }

    private var biometricTitle: String {
        biometricType == .touchID ? "Déverrouiller avec Touch ID" : "Déverrouiller avec Face ID"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: isCompactHeight ? 14 : 24) {
                Spacer(minLength: isCompactHeight ? 8 : 24)

                VStack(spacing: 10) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: isCompactHeight ? 24 : 30, weight: .semibold))
                        .foregroundStyle(OrvianTheme.accent)
                        .frame(width: isCompactHeight ? 48 : 60, height: isCompactHeight ? 48 : 60)
                        .background(OrvianTheme.accent.opacity(0.12), in: Circle())

                    Text("Orvian verrouillé")
                        .font(isCompactHeight ? .headline : .title2.weight(.bold))
                        .foregroundStyle(OrvianTheme.inkPrimary)

                    Text(statusSubtitle)
                        .font(.subheadline)
                        .foregroundStyle(errorMessage != nil || retryRemaining > 0 ? .red : OrvianTheme.inkSecondary)
                        .multilineTextAlignment(.center)
                        .contentTransition(.numericText())
                }

                CodeDotsRow(
                    enteredCount: enteredCode.count,
                    totalCount: requiredLength,
                    shakeTrigger: shakeTrigger
                )

                NumericKeypadView(
                    isDisabled: isVerifying || retryRemaining > 0,
                    showBiometricButton: canUseBiometrics,
                    biometricSymbol: biometricSymbol,
                    biometricLabel: biometricTitle,
                    compact: isCompactHeight,
                    onDigit: appendDigit,
                    onBackspace: deleteLastDigit,
                    onBiometric: promptBiometrics
                )

                Spacer(minLength: isCompactHeight ? 8 : 24)
            }
            .padding(.horizontal, OrvianSpacing.lg)
            .padding(.vertical, OrvianSpacing.md)
            .frame(maxWidth: .infinity, minHeight: max(0, viewHeight))
        }
        .background(OrvianTheme.groupedCanvas.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.height
        } action: { height in
            if abs(height - viewHeight) > 1 {
                viewHeight = height
            }
        }
        .orvianHaptic(.error, trigger: shakeTrigger)
        .orvianHaptic(.success, trigger: biometricUnlocked)
        .task {
            retryRemaining = AppLockStore.retryAfter
            if autoPromptBiometrics && canUseBiometrics && scenePhase == .active && retryRemaining == 0 {
                promptBiometrics()
            }
        }
        .task(id: retryRemaining) {
            guard retryRemaining > 0 else { return }
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            retryRemaining = max(AppLockStore.retryAfter, retryRemaining - 1)
            if retryRemaining == 0 {
                errorMessage = nil
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                cancelBiometrics()
            }
        }
        .onDisappear {
            cancelBiometrics()
        }
    }

    private var statusSubtitle: String {
        if retryRemaining > 0 {
            return "Réessayez dans \(retryRemaining) s"
        }
        if let errorMessage {
            return errorMessage
        }
        return "Saisissez votre code à \(requiredLength) chiffres"
    }

    private func appendDigit(_ digit: String) {
        guard !isVerifying, retryRemaining == 0, enteredCode.count < requiredLength else { return }
        errorMessage = nil
        enteredCode.append(digit)
        if enteredCode.count == requiredLength {
            verifyEnteredCode()
        }
    }

    private func deleteLastDigit() {
        guard !isVerifying, !enteredCode.isEmpty else { return }
        enteredCode.removeLast()
    }

    private func verifyEnteredCode() {
        let code = enteredCode
        isVerifying = true
        Task {
            do {
                let valid = try await AppLockStore.verify(code)
                if valid {
                    AppLockStore.resetAttempts()
                    enteredCode = ""
                    onUnlock()
                } else {
                    enteredCode = ""
                    shakeTrigger += 1
                    retryRemaining = AppLockStore.retryAfter
                    errorMessage = retryRemaining > 0 ? nil : "Code incorrect"
                }
            } catch {
                enteredCode = ""
                shakeTrigger += 1
                retryRemaining = AppLockStore.retryAfter
                errorMessage = error.localizedDescription
            }
            isVerifying = false
        }
    }

    private func promptBiometrics() {
        guard activeBiometricContext == nil, retryRemaining == 0 else { return }
        let context = LAContext()
        context.localizedFallbackTitle = "Utiliser le code"
        var authError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authError) else { return }
        activeBiometricContext = context
        context.evaluatePolicy(
            .deviceOwnerAuthenticationWithBiometrics,
            localizedReason: "Déverrouiller Orvian"
        ) { success, _ in
            Task { @MainActor in
                activeBiometricContext = nil
                guard success else { return }
                AppLockStore.resetAttempts()
                biometricUnlocked.toggle()
                if let onBiometricUnlock {
                    onBiometricUnlock()
                } else {
                    onUnlock()
                }
            }
        }
    }

    private func cancelBiometrics() {
        activeBiometricContext?.invalidate()
        activeBiometricContext = nil
    }
}
