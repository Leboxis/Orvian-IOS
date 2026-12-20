import SwiftUI

/// Premier lancement : collage du token API Infomaniak.
struct TokenSetupView: View {
    let session: SessionStore
    @Environment(\.interfaceStyle) private var interfaceStyle

    @State private var token = ""
    @State private var isWorking = false
    @State private var errorMessage: String?
    @State private var showHelp = false
    @FocusState private var tokenFocused: Bool

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                Spacer(minLength: 60)

                AppMark()
                    .font(.system(size: 40, weight: .bold))

                VStack(spacing: 8) {
                    Text("Orvian")
                        .font(.largeTitle.bold())
                    Text("Vos fichiers, en natif.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 10) {
                    Text("Token API")
                        .font(.subheadline.weight(.semibold))
                    Group {
                        if interfaceStyle.isCloud {
                            SecureField("Coller le token…", text: $token)
                                .focused($tokenFocused)
                                .padding(.horizontal, 16)
                                .frame(minHeight: 46)
                                .cloudSearchPill(focused: tokenFocused)
                        } else {
                            SecureField("Coller le token…", text: $token)
                                .frame(minHeight: 44)
                                .textFieldStyle(.roundedBorder)
                        }
                    }
                    .accessibilityLabel("Token API")
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(isWorking)
                    .onSubmit(connect)

                    Text("Le token est conservé sur cet appareil et utilisé uniquement pour accéder à votre service de fichiers.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 4)

                Button(action: connect) {
                    HStack {
                        if isWorking {
                            ProgressView()
                                .tint(.white)
                        }
                        Text(isWorking ? "Connexion…" : "Se connecter")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(CloudPalette.accentColor(for: interfaceStyle))
                .buttonBorderShape(interfaceStyle.isCloud ? .capsule : .automatic)
                .disabled(token.trimmingCharacters(in: .whitespacesAndNewlines).count < 20 || isWorking)

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(DS.Status.errorInk)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                if let signedOutMessage = session.signedOutMessage {
                    Label(signedOutMessage, systemImage: "key.slash.fill")
                        .font(.footnote)
                        .foregroundStyle(DS.Status.warningInk)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Button("Où trouver mon token ?") {
                    showHelp = true
                }
                .font(.footnote)
                .frame(minHeight: 44)
                .buttonStyle(.borderless)

                Spacer(minLength: 40)
            }
            .padding(.horizontal, 24)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(CloudPalette.surfaceCanvas(for: interfaceStyle))
        .sheet(isPresented: $showHelp) {
            TokenHelpSheet()
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }

    private func connect() {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 20, !isWorking else { return }
        isWorking = true
        errorMessage = nil
        Task {
            defer { isWorking = false }
            do {
                try await session.signIn(token: trimmed)
            } catch {
                errorMessage = (error as? APIError)?.errorDescription ?? error.localizedDescription
            }
        }
    }
}

private struct TokenHelpSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Label("Créer un token API", systemImage: "key.fill")
                        .font(.headline)
                    steps
                    Link("Ouvrir le portail développeur", destination: URL(string: "https://developer.infomaniak.com")!)
                        .font(.footnote.weight(.semibold))
                        .frame(minHeight: 44)
                }
                .padding(24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .navigationTitle("Aide à la connexion")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("1. Connectez-vous au portail de gestion de votre service.")
            Text("2. Ouvrez Profil → Développeur → Tokens API.")
            Text("3. Créez un token autorisant l’accès à vos fichiers.")
            Text("4. Copiez-le et collez-le ici.")
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}
