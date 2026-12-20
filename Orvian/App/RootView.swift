import SwiftUI

/// Point d'entrée : verrouillage (si un code est configuré) → setup →
/// session prête → onglets.
struct RootView: View {
    let session: SessionStore

    @StateObject private var privacy = AppPrivacyState()
    @AppStorage(AppInterfaceStyle.storageKey) private var interfaceStyle: AppInterfaceStyle = .standard

    var body: some View {
        let snapshot = privacy.snapshot
        let isLockRequired = privacy.requiresLock(snapshot)
        ZStack {
            CloudPalette.surfaceCanvas(for: interfaceStyle).ignoresSafeArea()
            if snapshot.hasPresentedContent || !isLockRequired {
                switch session.phase {
                case .signedOut:
                    TokenSetupView(session: session)
                case .bootstrapping:
                    BootSplash()
                case let .error(message):
                    BootstrapError(message: message) {
                        Task { await session.bootstrap() }
                    } onSignOut: {
                        session.signOut()
                    }
                case .signedIn:
                    if let drive = session.selectedDrive,
                       let shell = session.mainShell, shell.driveId == drive.id {
                        MainTabView(drive: drive, session: session, shell: shell)
                            .id(drive.id) // changer de drive reconstruit les onglets
                    } else {
                        BootSplash()
                    }
                }
            }
        }
        .environment(\.interfaceStyle, interfaceStyle)
        .preferredColorScheme(interfaceStyle.isObsidienne ? .dark : nil)
        .animation(Motion.animation(.spring(response: 0.35, dampingFraction: 0.85)), value: interfaceStyle)
        .reduceMotionGate()
        .onAppear { privacy.contentDidAppear() }
        .allowsHitTesting(privacy.allowsInteraction(snapshot))
        .disabled(!privacy.allowsInteraction(snapshot))
        .environment(\.canImportFiles, ImportEligibility(
            isAllowed: privacy.allowsInteraction(snapshot) && snapshot.phase == .active,
            driveId: session.selectedDrive?.id
        ))
        .accessibilityHidden(!privacy.allowsInteraction(snapshot))
        .background { AppPrivacyWindow(state: privacy) }
        .onReceive(NotificationCenter.default.publisher(for: .apiUnauthorized)) { notification in
            session.handleUnauthorized(credentialFingerprint: notification.object as? String)
        }

    }
}

private struct BootSplash: View {
    @Environment(\.interfaceStyle) private var interfaceStyle

    var body: some View {
        ZStack {
            CloudPalette.surfaceCanvas(for: interfaceStyle).ignoresSafeArea()
            VStack(spacing: 16) {
                AppMark()
                    .font(.system(size: 56, weight: .bold))
                ProgressView()
            }
        }
    }
}

private struct BootstrapError: View {
    let message: String
    let onRetry: () -> Void
    let onSignOut: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("Connexion impossible", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            HStack {
                Button("Réessayer", action: onRetry)
                    .buttonStyle(.borderedProminent)
                Button("Changer de token", action: onSignOut)
                    .buttonStyle(.bordered)
            }
        }
    }
}

/// Monogramme Constellation affiché pendant l'onboarding et le verrouillage.
struct AppMark: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DS.shellRadius, style: .continuous)
                .fill(Color.accentColor)
                .overlay {
                    RoundedRectangle(cornerRadius: DS.shellRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                }

            Circle()
                .stroke(.white.opacity(0.28), lineWidth: 1)
                .frame(width: 58, height: 58)

            Path { path in
                path.move(to: CGPoint(x: 27, y: 28))
                path.addLine(to: CGPoint(x: 60, y: 33))
                path.addLine(to: CGPoint(x: 51, y: 61))
                path.closeSubpath()
            }
            .stroke(.white.opacity(0.55), lineWidth: 1.6)

            Circle()
                .fill(.white.opacity(0.87))
                .frame(width: 34, height: 34)
            Circle()
                .stroke(Color(red: 0.42, green: 0.38, blue: 0.87), lineWidth: 4.5)
                .frame(width: 19, height: 19)

            Circle().fill(.white).frame(width: 9, height: 9).offset(x: -17, y: -16)
            Circle().fill(.white).frame(width: 9, height: 9).offset(x: 16, y: -11)
            Circle().fill(.white).frame(width: 9, height: 9).offset(x: 7, y: 17)
        }
        .frame(width: 88, height: 88)
        .shadow(color: DS.inlineShadow, radius: DS.inlineShadowRadius, x: 0, y: DS.inlineShadowY)
    }
}
