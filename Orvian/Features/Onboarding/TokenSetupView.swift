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
                studioBackdrop
                    .ignoresSafeArea()
            }
            .navigationBarTitleDisplayMode(.inline)
        }
    }

    @ViewBuilder
    private var studioBackdrop: some View {
        if reduceTransparency {
            OrvianTheme.groupedCanvas
        } else if reduceMotion {
            meshCanvas(phase: 0)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let phase = context.date.timeIntervalSinceReferenceDate * 0.35
                meshCanvas(phase: phase)
            }
        }
    }

    private func meshCanvas(phase: Double) -> some View {
        let dx = Float(0.08 * sin(phase))
        let dy = Float(0.06 * cos(phase * 0.8))

        return ZStack {
            OrvianTheme.groupedCanvas
            MeshGradient(
                width: 3,
                height: 3,
                points: [
                    [0.0, 0.0], [0.5, 0.0], [1.0, 0.0],
                    [0.0, 0.45], [0.52 + dx, 0.38 + dy], [1.0, 0.45],
                    [0.0, 1.0], [0.5, 1.0], [1.0, 1.0]
                ],
                colors: colorScheme == .dark
                    ? [
                        Color(red: 0.02, green: 0.04, blue: 0.09), Color(red: 0.04, green: 0.11, blue: 0.24), Color(red: 0.02, green: 0.04, blue: 0.09),
                        Color(red: 0.01, green: 0.03, blue: 0.06), Color(red: 0.06, green: 0.18, blue: 0.36), Color(red: 0.02, green: 0.07, blue: 0.15),
                        .black, .black, .black
                    ]
                    : [
                        Color(red: 0.92, green: 0.95, blue: 1.0), Color(red: 0.85, green: 0.92, blue: 1.0), Color(red: 0.93, green: 0.96, blue: 1.0),
                        Color(red: 0.96, green: 0.97, blue: 0.99), Color(red: 0.89, green: 0.94, blue: 1.0), Color(red: 0.95, green: 0.97, blue: 0.99),
                        Color(red: 0.96, green: 0.96, blue: 0.98), Color(red: 0.96, green: 0.96, blue: 0.98), Color(red: 0.96, green: 0.96, blue: 0.98)
                    ]
            )
            .opacity(colorScheme == .dark ? 0.92 : 0.95)
        }
    }

    private var heroHeader: some View {
        VStack(spacing: OrvianSpacing.sm) {
            ZStack {
                Circle()
                    .fill(OrvianTheme.accent.opacity(colorScheme == .dark ? 0.28 : 0.14))
                    .frame(width: 96, height: 96)
                    .blur(radius: 16)
                OrvianIconBadge(
                    systemImage: "externaldrive.fill.badge.icloud",
                    tint: OrvianTheme.accent,
                    size: 72
                )
            }
            .padding(.top, OrvianSpacing.sm)

            Text("Orvian")
                .font(.system(.largeTitle, design: .rounded, weight: .bold))
                .foregroundStyle(OrvianTheme.inkPrimary)

            Text("Votre galerie et vos archives kDrive, repensées pour l'immédiateté.")
                .font(.body)
                .foregroundStyle(OrvianTheme.inkSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, OrvianSpacing.sm)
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
                .onSubmit { submit() }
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
            .frame(minHeight: 50)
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
                    Text(isSubmitting ? "Connexion en cours…" : "Se connecter")
                        .fontWeight(.semibold)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(
                    LinearGradient(
                        colors: [OrvianTheme.accent, OrvianTheme.accentCyan.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    in: RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous)
                )
                .opacity(trimmedToken.isEmpty || isSubmitting ? 0.45 : 1)
            }
            .buttonStyle(OrvianPressButtonStyle())
            .disabled(trimmedToken.isEmpty || isSubmitting)
            .orvianHaptic(.impact(weight: .medium), trigger: isSubmitting)
        }
        .padding(OrvianSpacing.md)
        .orvianCard(cornerRadius: OrvianRadius.panel, elevated: true)
    }

    private var stepsCard: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.sm) {
            Text("Obtenir votre token")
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
                .frame(width: 24, height: 24)
                .background(OrvianTheme.accent.opacity(0.14), in: Circle())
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
