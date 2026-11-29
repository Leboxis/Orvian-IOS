import SwiftUI

struct RecentFilesView: View {
    let drive: Drive
    let router: ViewerRouter

    @Environment(\.iPadLayout) private var iPadLayout
    @AppStorage("homeFilePresentation") private var presentation = FilePresentation.list

    @State private var items: [DriveFile] = []
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if isLoading && items.isEmpty {
                ProgressView("Chargement des fichiers récents…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage, items.isEmpty {
                ContentUnavailableView {
                    Label("Historique indisponible", systemImage: "clock.badge.exclamationmark")
                } description: {
                    Text(errorMessage)
                } actions: {
                    Button("Réessayer") {
                        Task { await load(force: true) }
                    }
                    .buttonStyle(.borderedProminent)
                }
            } else if items.isEmpty {
                ContentUnavailableView(
                    "Aucun fichier récent",
                    systemImage: "clock",
                    description: Text("Vos derniers imports et ajouts apparaîtront ici.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(items) { file in
                            FileListRowView(
                                file: file,
                                driveId: drive.id,
                                onPresent: { action in
                                    if action == .download {
                                        Task { await FileDownloadService.shared.downloadAndShare(driveId: drive.id, file: file) }
                                    }
                                },
                                action: {
                                    router.open(file, siblings: items)
                                }
                            )
                        }
                    }
                    .padding(.horizontal, iPadLayout.horizontalInset(base: OrvianSpacing.md))
                    .padding(.vertical, OrvianSpacing.sm)
                }
                .refreshable {
                    await load(force: true)
                }
            }
        }
        .background(OrvianTheme.canvas)
        .navigationTitle("Imports récents")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: drive.id) {
            await load(force: false)
        }
    }

    private func load(force: Bool) async {
        isLoading = true
        errorMessage = nil
        if !force, let cached = await RecentUploadsLoader.shared.cachedSnapshot(driveId: drive.id) {
            items = cached.items
        }
        if let outcome = await RecentUploadsLoader.shared.refreshOutcome(driveId: drive.id, forceNetwork: force) {
            if let snapshot = outcome.snapshot {
                items = snapshot.items
            }
            if let error = outcome.error, items.isEmpty {
                errorMessage = error.localizedDescription
            }
        }
        isLoading = false
    }
}
