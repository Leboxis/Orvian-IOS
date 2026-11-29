import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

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
    @Environment(\.phoneBottomChromeHeight) private var phoneBottomChromeHeight
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

                    recentUploadsShowcase

                    toolsCard
                }
                .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                .padding(.top, OrvianSpacing.sm)
                .padding(.bottom, phoneBottomChromeHeight + OrvianSpacing.lg)
            }
            .background {
                OrvianAmbientBackdrop(grouped: true)
            }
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
                            .buttonStyle(OrvianPressButtonStyle())
                        }
                    }
                }
            }
        }
    }

    private var recentUploadsShowcase: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.sm) {
            HStack {
                Text("Imports récents")
                    .font(.headline)
                    .foregroundStyle(OrvianTheme.inkPrimary)
                Spacer()
                NavigationLink(value: ProfileRoute.recents) {
                    HStack(spacing: 4) {
                        Text("Tout voir")
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                    }
                    .font(.subheadline.weight(.semibold))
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
                .padding(.vertical, OrvianSpacing.lg)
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
                let disabled = reduceMotion
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 12) {
                        ForEach(Array(recentFiles.prefix(iPadLayout.recentPreviewLimit * 2))) { file in
                            RecentShowcaseCard(file: file, driveId: drive.id) {
                                router.open(file, siblings: recentFiles)
                            }
                            .scrollTransition(.interactive, axis: .horizontal) { view, phase in
                                view
                                    .scaleEffect(disabled || phase.isIdentity ? 1.0 : 0.94)
                                    .opacity(disabled || phase.isIdentity ? 1.0 : 0.85)
                            }
                        }
                    }
                    .scrollTargetLayout()
                    .padding(.vertical, 4)
                }
                .scrollTargetBehavior(.viewAligned)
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
                    ProfileNavRow(title: "Corbeille", systemImage: "trash.fill", tint: .red)
                }
                Divider().padding(.leading, 58)
                NavigationLink(value: ProfileRoute.thumbnails) {
                    ProfileNavRow(title: "Cache des miniatures", systemImage: "photo.stack.fill", tint: OrvianTheme.accent)
                }
                Divider().padding(.leading, 58)
                NavigationLink(value: ProfileRoute.perf) {
                    ProfileNavRow(title: "Diagnostic réseau", systemImage: "waveform.path.ecg", tint: .green)
                }
                Divider().padding(.leading, 58)
                Button(role: .destructive) {
                    showSignOutConfirm = true
                } label: {
                    HStack(spacing: 12) {
                        OrvianIconBadge(systemImage: "rectangle.portrait.and.arrow.right", tint: .red, size: 32)
                        Text("Se déconnecter")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.red)
                        Spacer()
                    }
                    .padding(.horizontal, OrvianSpacing.md)
                    .frame(minHeight: 54)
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

private struct RecentShowcaseCard: View {
    let file: DriveFile
    let driveId: Int
    let action: () -> Void

    @State private var thumbnail: UIImage?
    @AppStorage("defaultFolderColor") private var defaultFolderColor = "#4285F5"

    private var displayThumbnail: UIImage? {
        thumbnail ?? (file.fileKind.supportsThumbnail
                      ? ThumbnailProvider.shared.cachedMemoryThumbnail(driveId: driveId, fileId: file.id, isTrashed: false)
                      : nil)
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(OrvianTheme.recessedSurface)

                    if let image = displayThumbnail {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 132, height: 112)
                            .clipped()
                    } else if file.isDirectory {
                        BespokeFolderArtwork(tint: Color(hex: file.color) ?? Color(hex: defaultFolderColor) ?? FileKind.folder.tint)
                            .frame(width: 132, height: 112)
                    } else {
                        BespokeFileArtwork(
                            kind: file.fileKind,
                            fileExtension: file.fileExtension ?? (file.name as NSString).pathExtension
                        )
                    }
                }
                .frame(width: 132, height: 112)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text(file.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text(file.isDirectory ? file.fileKind.label : ByteFormatter.format(file.size))
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(OrvianTheme.inkSecondary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 4)
            }
            .padding(8)
            .frame(width: 148)
            .orvianCard(cornerRadius: OrvianRadius.card)
            .contentShape(RoundedRectangle(cornerRadius: OrvianRadius.card, style: .continuous))
        }
        .buttonStyle(OrvianPressButtonStyle())
        .hoverEffect(.lift)
        .task(id: "\(driveId)-\(file.id)") {
            guard file.fileKind.supportsThumbnail else { return }
            if thumbnail == nil,
               let loaded = await ThumbnailProvider.shared.thumbnail(driveId: driveId, fileId: file.id, isTrashed: false) {
                thumbnail = loaded
            }
        }
    }
}

private struct ProfileNavRow: View {
    let title: String
    let systemImage: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            OrvianIconBadge(systemImage: systemImage, tint: tint, size: 32)
            Text(title)
                .font(.body)
                .foregroundStyle(OrvianTheme.inkPrimary)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(OrvianTheme.inkTertiary)
        }
        .padding(.horizontal, OrvianSpacing.md)
        .frame(minHeight: 54)
        .contentShape(Rectangle())
    }
}
