import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

struct TokenSetupView: View {
    let session: SessionStore

    @State private var token = ""
    @State private var isTokenVisible = false
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var tokenFocused: Bool

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    private var trimmedToken: String {
        token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: OrvianSpacing.lg) {
                    heroHeader
                    if let signedOutMessage = session.signedOutMessage, errorMessage == nil {
                        NoticeBanner(message: signedOutMessage, isError: false)
                    }
                    tokenCard
                    stepsCard
                }
                .frame(maxWidth: horizontalSizeClass == .regular ? 520 : .infinity)
                .padding(.horizontal, OrvianSpacing.md)
                .padding(.vertical, OrvianSpacing.lg)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background {
                backdrop
                    .ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    @ViewBuilder
    private var backdrop: some View {
        if reduceTransparency || reduceMotion {
            OrvianTheme.groupedCanvas
        } else {
            ZStack {
                OrvianTheme.groupedCanvas
                MeshGradient(
                    width: 3,
                    height: 3,
                    points: [
                        [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                        [0.0, 0.5], [0.55, 0.42], [1.0, 0.5],
                        [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                    ],
                    colors: colorScheme == .dark
                        ? [
                            .black, Color(red: 0.03, green: 0.07, blue: 0.14), .black,
                            .black, Color(red: 0.04, green: 0.11, blue: 0.22), Color(red: 0.02, green: 0.05, blue: 0.10),
                            .black, .black, .black
                        ]
                        : [
                            Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 0.91, green: 0.95, blue: 1.0), Color(red: 0.96, green: 0.97, blue: 0.99),
                            Color(red: 0.97, green: 0.97, blue: 0.98), Color(red: 0.93, green: 0.96, blue: 1.0), Color(red: 0.96, green: 0.97, blue: 0.98),
                            Color(red: 0.96, green: 0.96, blue: 0.97), Color(red: 0.96, green: 0.96, blue: 0.97), Color(red: 0.96, green: 0.96, blue: 0.97)
                        ]
                )
                .opacity(colorScheme == .dark ? 0.85 : 0.9)
            }
        }
    }

    private var heroHeader: some View {
        VStack(spacing: OrvianSpacing.sm) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(OrvianTheme.accent.opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "externaldrive.fill.badge.icloud")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(OrvianTheme.accent)
            }
            .padding(.top, OrvianSpacing.sm)

            Text("Bienvenue dans Orvian")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(OrvianTheme.inkPrimary)
                .multilineTextAlignment(.center)

            Text("Parcourez vos fichiers, photos et vidéos kDrive avec un accès direct par token API.")
                .font(.body)
                .foregroundStyle(OrvianTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var tokenCard: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.md) {
            Text("Token API Infomaniak")
                .font(.headline)
                .foregroundStyle(OrvianTheme.inkPrimary)

            HStack(spacing: OrvianSpacing.xs) {
                Group {
                    if isTokenVisible {
                        TextField("Collez votre token ici", text: $token)
                    } else {
                        SecureField("Collez votre token ici", text: $token)
                    }
                }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.body.monospaced())
                .focused($tokenFocused)
                .submitLabel(.go)
                .onSubmit {
                    submit()
                }
                .accessibilityLabel("Token API Infomaniak")

                Button {
                    isTokenVisible.toggle()
                } label: {
                    Image(systemName: isTokenVisible ? "eye.slash" : "eye")
                        .foregroundStyle(OrvianTheme.inkSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isTokenVisible ? "Masquer le token" : "Afficher le token")

                #if canImport(UIKit)
                Button {
                    if let pasted = UIPasteboard.general.string {
                        token = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
                        errorMessage = nil
                    }
                } label: {
                    Image(systemName: "doc.on.clipboard")
                        .foregroundStyle(OrvianTheme.accent)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Coller depuis le presse-papiers")
                #endif
            }
            .padding(.leading, 14)
            .padding(.trailing, 4)
            .frame(minHeight: 48)
            .background(OrvianTheme.recessedSurface, in: RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))

            if let errorMessage {
                NoticeBanner(message: errorMessage, isError: true)
            }

            Button(action: submit) {
                HStack(spacing: 8) {
                    if isSubmitting {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(isSubmitting ? "Vérification…" : "Se connecter")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(trimmedToken.isEmpty || isSubmitting)
            .orvianHaptic(.impact(weight: .medium), trigger: isSubmitting)
        }
        .padding(OrvianSpacing.md)
        .orvianCard(cornerRadius: OrvianRadius.panel)
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.sm) {
            Text("Où trouver votre token ?")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(OrvianTheme.inkPrimary)

            SetupStepRow(number: "1", text: "Ouvrez le portail Infomaniak, puis Profil et Développeur.")
            SetupStepRow(number: "2", text: "Créez un token API autorisant la lecture et la gestion kDrive.")
            SetupStepRow(number: "3", text: "Collez-le ci-dessus : vos comptes et drives sont détectés automatiquement.")
        }
        .padding(OrvianSpacing.md)
        .orvianCard(cornerRadius: OrvianRadius.card)
    }

    private func submit() {
        let value = trimmedToken
        guard !value.isEmpty, !isSubmitting else { return }
        tokenFocused = false
        errorMessage = nil
        isSubmitting = true
        Task {
            do {
                try await session.signIn(token: value)
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}

private struct SetupStepRow: View {
    let number: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.weight(.bold).monospacedDigit())
                .foregroundStyle(OrvianTheme.accent)
                .frame(width: 22, height: 22)
                .background(OrvianTheme.accent.opacity(0.12), in: Circle())
            Text(text)
                .font(.subheadline)
                .foregroundStyle(OrvianTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

private struct NoticeBanner: View {
    let message: String
    let isError: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "info.circle.fill")
                .foregroundStyle(isError ? .red : OrvianTheme.accent)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(isError ? .red : OrvianTheme.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background((isError ? Color.red : OrvianTheme.accent).opacity(0.10), in: RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))
    }
}
