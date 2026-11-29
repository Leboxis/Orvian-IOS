import SwiftUI

private enum ProfileRoute: Hashable {
    case recents
    case trash
    case thumbnails
    case perf
}

struct ProfileView: View {
    let drive: Drive
    let session: SessionStore
    let router: ViewerRouter
    @Bindable var navState: TabNavigationState

    @Environment(\.iPadLayout) private var iPadLayout
    @State private var driveCount: DirectoryCount?
    @State private var recentFiles: [DriveFile] = []
    @State private var isLoadingRecents = false
    @State private var showSignOutConfirm = false

    private let service = KDriveService()

    var body: some View {
        NavigationStack(path: $navState.profilePath) {
            ScrollView {
                VStack(alignment: .leading, spacing: OrvianSpacing.lg) {
                    driveSelectorIfNeeded
                    ProfileDriveStorageCard(drive: drive, itemCount: driveCount)

                    if iPadLayout.usesTwoColumns {
                        HStack(alignment: .top, spacing: OrvianSpacing.lg) {
                            recentUploadsCard
                                .frame(maxWidth: .infinity)
                            toolsCard
                                .frame(maxWidth: .infinity)
                        }
                    } else {
                        recentUploadsCard
                        toolsCard
                    }
                }
                .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                .padding(.vertical, OrvianSpacing.md)
            }
            .background(OrvianTheme.groupedCanvas)
            .navigationTitle("Profil")
            .refreshable {
                await refreshAll(forceNetwork: true)
            }
            .navigationDestination(for: ProfileRoute.self) { route in
                switch route {
                case .recents:
                    RecentFilesView(drive: drive, router: router)
                case .trash:
                    TrashView(drive: drive, router: router)
                case .thumbnails:
                    ThumbnailInformationView(driveId: drive.id)
                case .perf:
                    PerfView()
                }
            }
        }
        .task(id: "\(drive.id)-\(navState.profileRefreshRequest)") {
            await refreshAll(forceNetwork: false)
        }
        .alert("Se déconnecter ?", isPresented: $showSignOutConfirm) {
            Button("Annuler", role: .cancel) {}
            Button("Déconnexion", role: .destructive) {
                session.signOut()
            }
        } message: {
            Text("Votre token API et les caches locaux liés à cette session seront effacés de l'appareil.")
        }
    }

    @ViewBuilder
    private var driveSelectorIfNeeded: some View {
        if session.drives.count > 1 {
            VStack(alignment: .leading, spacing: OrvianSpacing.xs) {
                Text("Drive actif")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(OrvianTheme.inkSecondary)
                    .textCase(.uppercase)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: OrvianSpacing.xs) {
                        ForEach(session.drives) { candidate in
                            let selected = candidate.id == drive.id
                            Button {
                                session.selectDrive(candidate)
                            } label: {
                                Label(candidate.name, systemImage: selected ? "checkmark.circle.fill" : "externaldrive")
                                    .font(.subheadline.weight(selected ? .semibold : .regular))
                                    .foregroundStyle(selected ? OrvianTheme.accent : OrvianTheme.inkPrimary)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .background(
                                        selected ? OrvianTheme.accent.opacity(0.14) : OrvianTheme.surface,
                                        in: Capsule()
                                    )
                                    .overlay(
                                        Capsule().strokeBorder(
                                            selected ? OrvianTheme.accent.opacity(0.5) : OrvianTheme.hairline,
                                            lineWidth: 1
                                        )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    private var recentUploadsCard: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.sm) {
            HStack {
                Text("Récents")
                    .font(.headline)
                    .foregroundStyle(OrvianTheme.inkPrimary)
                Spacer()
                NavigationLink(value: ProfileRoute.recents) {
                    Text("Tout voir")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(OrvianTheme.accent)
                        .frame(minHeight: 44)
                }
            }

            if isLoadingRecents && recentFiles.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                    Spacer()
                }
                .padding(.vertical, OrvianSpacing.md)
                .orvianCard(cornerRadius: OrvianRadius.card)
            } else if recentFiles.isEmpty {
                ContentUnavailableView(
                    "Aucun ajout récent",
                    systemImage: "clock",
                    description: Text("Les fichiers récemment ajoutés s'afficheront ici.")
                )
                .padding(.vertical, OrvianSpacing.sm)
                .orvianCard(cornerRadius: OrvianRadius.card)
            } else {
                VStack(spacing: 8) {
                    ForEach(Array(recentFiles.prefix(iPadLayout.recentPreviewLimit))) { file in
                        FileListRowView(
                            file: file,
                            driveId: drive.id,
                            onPresent: { action in
                                if action == .download {
                                    Task { await FileDownloadService.shared.downloadAndShare(driveId: drive.id, file: file) }
                                }
                            },
                            action: {
                                router.open(file, siblings: recentFiles)
                            }
                        )
                    }
                }
            }
        }
    }

    private var toolsCard: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.sm) {
            Text("Outils et compte")
                .font(.headline)
                .foregroundStyle(OrvianTheme.inkPrimary)

            VStack(spacing: 0) {
                NavigationLink(value: ProfileRoute.trash) {
                    ProfileNavRow(title: "Corbeille", systemImage: "trash", tint: .red)
                }
                Divider().padding(.leading, 52)
                NavigationLink(value: ProfileRoute.thumbnails) {
                    ProfileNavRow(title: "Cache des miniatures", systemImage: "photo.stack", tint: OrvianTheme.accent)
                }
                Divider().padding(.leading, 52)
                NavigationLink(value: ProfileRoute.perf) {
                    ProfileNavRow(title: "Diagnostic réseau", systemImage: "waveform.path.ecg", tint: .green)
                }
                Divider().padding(.leading, 52)
                Button(role: .destructive) {
                    showSignOutConfirm = true
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "rectangle.portrait.and.arrow.right")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.red)
                            .frame(width: 28)
                        Text("Se déconnecter")
                            .font(.body)
                            .foregroundStyle(.red)
                        Spacer()
                    }
                    .padding(.horizontal, OrvianSpacing.md)
                    .frame(minHeight: 50)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            .orvianCard(cornerRadius: OrvianRadius.card)
        }
    }

    private func refreshAll(forceNetwork: Bool) async {
        isLoadingRecents = true
        if let cached = RecentUploadsLoader.shared.cachedMemorySnapshot(driveId: drive.id) {
            recentFiles = cached.items
        }
        async let countTask = try? service.driveCount(driveId: drive.id)
        async let recentTask = RecentUploadsLoader.shared.profileRefreshOutcome(
            driveId: drive.id,
            forceNetwork: forceNetwork
        )
        if let count = await countTask {
            driveCount = count
        }
        if let outcome = await recentTask, let snapshot = outcome.snapshot {
            recentFiles = snapshot.items
        }
        isLoadingRecents = false
    }
}

private struct ProfileNavRow: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 28)
            Text(title)
                .font(.body)
                .foregroundStyle(OrvianTheme.inkPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(OrvianTheme.inkTertiary)
        }
        .padding(.horizontal, OrvianSpacing.md)
        .frame(minHeight: 50)
        .contentShape(Rectangle())
    }
}
