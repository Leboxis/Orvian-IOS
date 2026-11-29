import SwiftUI

struct AppLockSetupSheet: View {
    let onSaved: () -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var firstCode = ""
    @State private var confirmCode = ""
    @State private var step = 1
    @State private var shakeTrigger = 0
    @State private var errorMessage: String?
    @State private var isSaving = false

    private let requiredLength = PINCredential.newCodeLength

    private var activeCode: String {
        step == 1 ? firstCode : confirmCode
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: OrvianSpacing.lg) {
                    VStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(OrvianTheme.accent)
                        Text(step == 1 ? "Choisissez un code" : "Confirmez le code")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(OrvianTheme.inkPrimary)
                        Text(errorMessage ?? "Code de verrouillage à \(requiredLength) chiffres.")
                            .font(.subheadline)
                            .foregroundStyle(errorMessage != nil ? .red : OrvianTheme.inkSecondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, OrvianSpacing.sm)

                    CodeDotsRow(
                        enteredCount: activeCode.count,
                        totalCount: requiredLength,
                        shakeTrigger: shakeTrigger
                    )

                    NumericKeypadView(
                        isDisabled: isSaving,
                        onDigit: appendDigit,
                        onBackspace: deleteDigit
                    )
                }
                .padding(OrvianSpacing.lg)
                .frame(maxWidth: .infinity)
            }
            .background(OrvianTheme.groupedCanvas.ignoresSafeArea())
            .navigationTitle("Code de verrouillage")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                if step == 2 {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Recommencer") {
                            firstCode = ""
                            confirmCode = ""
                            errorMessage = nil
                            step = 1
                        }
                    }
                }
            }
        }
        .presentationSizing(.form)
        .orvianHaptic(.error, trigger: shakeTrigger)
    }

    private func appendDigit(_ digit: String) {
        guard !isSaving else { return }
        errorMessage = nil
        if step == 1 {
            guard firstCode.count < requiredLength else { return }
            firstCode.append(digit)
            if firstCode.count == requiredLength {
                step = 2
            }
        } else {
            guard confirmCode.count < requiredLength else { return }
            confirmCode.append(digit)
            if confirmCode.count == requiredLength {
                validateAndSave()
            }
        }
    }

    private func deleteDigit() {
        guard !isSaving else { return }
        if step == 1, !firstCode.isEmpty {
            firstCode.removeLast()
        } else if step == 2, !confirmCode.isEmpty {
            confirmCode.removeLast()
        }
    }

    private func validateAndSave() {
        guard confirmCode == firstCode else {
            confirmCode = ""
            shakeTrigger += 1
            errorMessage = "Les deux codes ne correspondent pas."
            return
        }
        isSaving = true
        let finalCode = confirmCode
        Task {
            do {
                try await AppLockStore.save(finalCode)
                onSaved()
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
                confirmCode = ""
                shakeTrigger += 1
            }
            isSaving = false
        }
    }
}
