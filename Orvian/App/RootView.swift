import SwiftUI

struct RootView: View {
    let session: SessionStore
    @StateObject private var privacy = AppPrivacyState()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let snapshot = privacy.snapshot
        let interactionAllowed = privacy.allowsInteraction(snapshot)

        ZStack {
            OrvianTheme.canvas.ignoresSafeArea()
            phaseContent
        }
        .tint(OrvianTheme.accent)
        .reduceMotionGate()
        .onAppear {
            privacy.contentDidAppear()
        }
        .allowsHitTesting(interactionAllowed)
        .disabled(!interactionAllowed)
        .accessibilityHidden(!interactionAllowed)
        .environment(
            \.canImportFiles,
            ImportEligibility(
                isAllowed: interactionAllowed && snapshot.phase == .active,
                driveId: session.selectedDrive?.id
            )
        )
        .background {
            AppPrivacyWindow(state: privacy)
        }
        .onReceive(NotificationCenter.default.publisher(for: .apiUnauthorized)) { notification in
            session.handleUnauthorized(credentialFingerprint: notification.object as? String)
        }
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch session.phase {
        case .bootstrapping:
            BootstrappingView()
                .transition(reduceMotion ? .identity : .opacity)

        case .signedOut:
            TokenSetupView(session: session)
                .transition(reduceMotion ? .identity : .opacity)

        case .error(let message):
            BootstrapErrorView(
                message: message,
                onRetry: {
                    Task { await session.bootstrap() }
                },
                onSignOut: {
                    session.signOut()
                }
            )
            .transition(reduceMotion ? .identity : .opacity)

        case .signedIn:
            if let drive = session.selectedDrive,
               let shell = session.mainShell,
               shell.driveId == drive.id {
                MainTabView(drive: drive, session: session, shell: shell)
                    .id(drive.id)
                    .transition(reduceMotion ? .identity : .opacity)
            } else {
                BootstrappingView()
            }
        }
    }
}

private struct BootstrappingView: View {
    var body: some View {
        VStack(spacing: OrvianSpacing.md) {
            ZStack {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(OrvianTheme.accent.opacity(0.12))
                    .frame(width: 68, height: 68)
                Image(systemName: "externaldrive.fill.badge.icloud")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(OrvianTheme.accent)
            }
            Text("Orvian")
                .font(.title2.weight(.semibold))
                .foregroundStyle(OrvianTheme.inkPrimary)
            ProgressView()
                .controlSize(.regular)
                .tint(OrvianTheme.accent)
            Text("Connexion à votre kDrive…")
                .font(.subheadline)
                .foregroundStyle(OrvianTheme.inkSecondary)
        }
        .padding(OrvianSpacing.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrvianTheme.canvas)
    }
}

private struct BootstrapErrorView: View {
    let message: String
    let onRetry: () -> Void
    let onSignOut: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Connexion impossible", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            VStack(spacing: OrvianSpacing.sm) {
                Button("Réessayer", action: onRetry)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                Button("Changer de token", role: .destructive, action: onSignOut)
                    .buttonStyle(.bordered)
                    .controlSize(.regular)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(OrvianTheme.canvas)
    }
}
