import SwiftUI

/// Configuration du code de verrouillage depuis les réglages :
/// activation (saisie + confirmation), modification (code actuel puis
/// nouveau code + confirmation) ou désactivation (code actuel requis).
struct AppLockSetupSheet: View {
    enum Flow {
        case activate
        case change
        case disable
    }

    private enum Stage {
        case verifyCurrent
        case enterNew
        case confirmNew
    }

    let flow: Flow

    @Environment(\.dismiss) private var dismiss

    @State private var stage: Stage
    @State private var code = ""
    @State private var firstEntry = ""
    @State private var shakeTrigger = 0
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var isRecoveringError = false
    @State private var retryAfter = AppLockStore.retryAfter
    /// Minuteurs d'affichage, annulés à la fermeture de la feuille.
    @State private var codeResetTask: Task<Void, Never>?
    @State private var messageResetTask: Task<Void, Never>?

    private var codeLength: Int {
        stage == .verifyCurrent ? AppLockStore.codeLength : PINCredential.newCodeLength
    }

    init(flow: Flow) {
        self.flow = flow
        _stage = State(initialValue: flow == .activate ? .enterNew : .verifyCurrent)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 26) {
                    AppMark()
                        .font(.system(size: 34, weight: .bold))

                    VStack(spacing: 6) {
                        Text(stageTitle)
                            .font(.title3.bold())
                        Text(stageSubtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    CodeDots(filledCount: code.count, length: codeLength, isError: errorMessage != nil)
                        .modifier(ShakeEffect(animatableData: CGFloat(shakeTrigger)))
                        .animation(Motion.animation(.easeInOut(duration: 0.45)), value: shakeTrigger)

                    if let errorMessage {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    if stage == .verifyCurrent, retryAfter > 0 {
                        Text("Réessayez dans \(retryAfter) s")
                            .font(.footnote).monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    CodeKeypad(onDigit: handleDigit, onDelete: handleDelete)
                        .disabled(isWorking || isRecoveringError || (stage == .verifyCurrent && retryAfter > 0))
                        .padding(.bottom, 16)
                }
                .frame(maxWidth: 440)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 24)
                .padding(.top, 20)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                        .disabled(isWorking)
                }
            }

        }
        .interactiveDismissDisabled(isWorking || !code.isEmpty)
        .onDisappear {
            codeResetTask?.cancel()
            messageResetTask?.cancel()
        }
        .task {
            while !Task.isCancelled {
                retryAfter = AppLockStore.retryAfter
                do { try await Task.sleep(for: .seconds(1)) } catch { return }
            }
        }
    }

    private var navigationTitle: String {
        switch flow {
        case .activate: return "Nouveau code"
        case .change: return "Modifier le code"
        case .disable: return "Désactiver le code"
        }
    }

    private var stageTitle: String {
        switch stage {
        case .verifyCurrent:
            return flow == .disable ? "Désactiver le verrouillage" : "Code actuel"
        case .enterNew:
            return "Choisissez un code"
        case .confirmNew:
            return "Confirmez le code"
        }
    }

    private var stageSubtitle: String {
        switch stage {
        case .verifyCurrent:
            return flow == .disable
                ? "Saisissez votre code actuel pour désactiver le verrouillage."
                : "Saisissez votre code actuel pour continuer."
        case .enterNew:
            return "Choisissez un code à \(codeLength) chiffres."
        case .confirmNew:
            return "Saisissez à nouveau le même code."
        }
    }

    private func handleDigit(_ digit: String) {
        guard !isWorking, !isRecoveringError, code.count < codeLength,
              stage != .verifyCurrent || AppLockStore.retryAfter == 0 else { return }
        AppLockHaptics.keyPress()
        code += digit
        guard code.count == codeLength else { return }
        isWorking = true
        Task {
            defer { isWorking = false; retryAfter = AppLockStore.retryAfter }
            do { try await evaluate() }
            catch { code = ""; errorMessage = error.localizedDescription }
        }
    }

    private func handleDelete() {
        guard !isWorking, !isRecoveringError, !code.isEmpty else { return }
        code.removeLast()
    }

    private func evaluate() async throws {
        switch stage {
        case .verifyCurrent:
            let matches = try await AppLockStore.verify(code)
            if matches {
                if flow == .disable {
                    AppLockStore.clear()
                    AppLockHaptics.success()
                    dismiss()
                } else {
                    stage = .enterNew
                    code = ""
                    errorMessage = nil
                }
            } else {
                fail("Code incorrect.")
            }

        case .enterNew:
            firstEntry = code
            code = ""
            stage = .confirmNew
            errorMessage = nil

        case .confirmNew:
            if code == firstEntry {
                try await AppLockStore.save(code)
                AppLockHaptics.success()
                dismiss()
            } else {
                fail("Les codes ne correspondent pas.") {
                    stage = .enterNew
                    firstEntry = ""
                }
            }
        }
    }

    private func fail(_ message: String, then cleanup: (() -> Void)? = nil) {
        isRecoveringError = true
        AppLockHaptics.failure()
        withAnimation(Motion.animation(.snappy(duration: 0.2))) { errorMessage = message }
        shakeTrigger += 1
        codeResetTask?.cancel()
        codeResetTask = Task { @MainActor in
            // Aligné sur la secousse (0,45 s) : l'attente des touches cesse
            // avec l'animation au lieu de la dépasser de 400 ms.
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled else { return }
            withAnimation(Motion.animation(.snappy(duration: 0.2))) { code = "" }
            cleanup?()
            isRecoveringError = false
        }
        messageResetTask?.cancel()
        messageResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            if errorMessage == message { errorMessage = nil }
        }
    }
}
