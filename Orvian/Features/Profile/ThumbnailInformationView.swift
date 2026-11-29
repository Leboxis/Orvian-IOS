import SwiftUI

struct ThumbnailInformationView: View {
    let driveId: Int

    @State private var entries: [DiskImageCache.ThumbnailInformation] = []
    @State private var totalBytes = 0
    @State private var isLoading = true

    var body: some View {
        List {
            Section {
                LabeledContent("Éléments en cache") {
                    Text("\(entries.count)")
                        .monospacedDigit()
                }
                LabeledContent("Espace disque") {
                    Text(ByteFormatter.format(totalBytes))
                        .monospacedDigit()
                }
                if !entries.isEmpty {
                    Button("Vider le cache des miniatures", role: .destructive) {
                        Task {
                            await ThumbnailProvider.shared.purgeDiskCache()
                            await load()
                        }
                    }
                }
            }

            if !entries.isEmpty {
                Section("Miniatures enregistrées") {
                    ForEach(entries) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Fichier #\(item.fileId)")
                                    .font(.subheadline.weight(.medium).monospacedDigit())
                                Spacer()
                                Text(ByteFormatter.format(item.byteCount))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(OrvianTheme.inkSecondary)
                            }
                            HStack(spacing: 8) {
                                Text("\(item.width)×\(item.height) px")
                                if item.isTrashed {
                                    Text("· Corbeille")
                                }
                                Spacer()
                                Text(item.cachedAt, style: .relative)
                            }
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(OrvianTheme.inkSecondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            } else if !isLoading {
                Section {
                    ContentUnavailableView(
                        "Cache vide",
                        systemImage: "photo.stack",
                        description: Text("Aucune miniature n'est stockée sur l'appareil pour ce drive.")
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Cache des miniatures")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: driveId) {
            await load()
        }
    }

    private func load() async {
        isLoading = true
        entries = await ThumbnailProvider.shared.cachedInformation(driveId: driveId)
        totalBytes = await ThumbnailProvider.shared.diskCacheSize()
        isLoading = false
    }
}
