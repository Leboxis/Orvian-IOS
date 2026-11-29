import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Fiche Détails strictement en lecture seule (inspecteur iPad / feuille iPhone).
/// Contrat protégé (`test_protected_navigation.py`) : aucune mutation, et
/// publication de `@State private var videoInfo:`.
struct FileDetailSheet: View {
    let file: DriveFile
    let driveId: Int
    var isTrashed: Bool = false

    @Environment(\.dismiss) private var dismiss
    @State private var viewModel = FileDetailsViewModel()
    @State private var thumbnail: UIImage?
    @State private var videoInfo: MediaMetadataStore.Info?

    private var displayedFile: DriveFile { viewModel.file ?? file }

    var body: some View {
        List {
            previewHeaderSection
            generalInformationSection
            if displayedFile.isVideo {
                videoMetadataSection
            }
            if !isTrashed {
                tagsSection
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Détails")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Fermer") { dismiss() }
            }
        }
        .task(id: "\(driveId)-\(file.id)-\(isTrashed)") {
            thumbnail = ThumbnailProvider.shared.cachedMemoryThumbnail(
                driveId: driveId,
                fileId: file.id,
                isTrashed: isTrashed
            )
            async let detailsLoad: Void = viewModel.loadIfNeeded(file: file, driveId: driveId, isTrashed: isTrashed)
            async let thumbLoad: UIImage? = thumbnail == nil && file.fileKind.supportsThumbnail
                ? ThumbnailProvider.shared.thumbnail(driveId: driveId, fileId: file.id, isTrashed: isTrashed)
                : thumbnail
            async let mediaLoad: MediaMetadataStore.Info? = file.isVideo
                ? MediaMetadataStore.shared.cachedInfo(driveId: driveId, file: file)
                : nil

            _ = await detailsLoad
            if let loadedThumb = await thumbLoad {
                thumbnail = loadedThumb
            }
            if let resolvedVideo = await mediaLoad {
                videoInfo = resolvedVideo
            } else if file.isVideo {
                await MediaMetadataStore.shared.resolveAll(driveId: driveId, items: [file])
                videoInfo = MediaMetadataStore.shared.info(driveId: driveId, for: file.id)
            }
        }
    }

    private var previewHeaderSection: some View {
        Section {
            HStack(spacing: OrvianSpacing.md) {
                ZStack {
                    RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous)
                        .fill(displayedFile.fileKind.tint.opacity(0.12))
                    if let thumbnail {
                        Image(uiImage: thumbnail)
                            .resizable()
                            .scaledToFill()
                            .clipShape(RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))
                    } else {
                        Image(systemName: displayedFile.fileKind.symbolName)
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(folderOrKindTint)
                    }
                }
                .frame(width: 68, height: 68)

                VStack(alignment: .leading, spacing: 4) {
                    Text(displayedFile.name)
                        .font(.headline)
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(displayedFile.fileKind.label)
                            .font(.subheadline)
                            .foregroundStyle(OrvianTheme.inkSecondary)
                        if displayedFile.isFavorite == true {
                            Image(systemName: "star.fill")
                                .font(.caption)
                                .foregroundStyle(OrvianTheme.favorite)
                                .accessibilityLabel("Favori")
                        }
                    }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var generalInformationSection: some View {
        Section("Informations") {
            DetailRow(title: "Type", value: displayedFile.fileKind.label)

            if displayedFile.isDirectory {
                if viewModel.isLoadingFolderSize {
                    HStack {
                        Text("Taille du dossier")
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                } else if let folderSize = viewModel.folderSize {
                    DetailRow(title: "Taille du dossier", value: ByteFormatter.format(folderSize))
                } else if let error = viewModel.folderSizeError {
                    DetailRow(title: "Taille du dossier", value: error, isMuted: true)
                }
            } else {
                DetailRow(title: "Taille", value: ByteFormatter.format(displayedFile.size))
            }

            if let added = displayedFile.addedAt {
                DetailRow(title: "Ajouté le", value: Self.formatDate(added))
            }
            if let modified = displayedFile.updatedAt ?? displayedFile.lastModifiedAt {
                DetailRow(title: "Modifié le", value: Self.formatDate(modified))
            }
            if let path = displayedFile.path, !path.isEmpty {
                DetailRow(title: "Emplacement", value: path, monospaced: true)
            }
            if let mime = displayedFile.mimeType, !mime.isEmpty {
                DetailRow(title: "Format MIME", value: mime, monospaced: true)
            }
            if let infoError = viewModel.infoError {
                Text(infoError)
                    .font(.caption)
                    .foregroundStyle(OrvianTheme.inkSecondary)
            }
        }
    }

    private var videoMetadataSection: some View {
        Section("Vidéo") {
            if let videoInfo {
                DetailRow(title: "Durée", value: Self.formatDuration(videoInfo.duration))
                DetailRow(title: "Orientation", value: videoInfo.orientation.title)
                if videoInfo.maximumDimension > 0 {
                    DetailRow(
                        title: "Définition max.",
                        value: "\(Int(videoInfo.maximumDimension)) px" + (videoInfo.is4KOrAbove ? " (4K+)" : "")
                    )
                }
            } else {
                HStack {
                    Text("Analyse des métadonnées…")
                        .foregroundStyle(OrvianTheme.inkSecondary)
                    Spacer()
                    ProgressView().controlSize(.small)
                }
            }
        }
    }

    private var tagsSection: some View {
        Section("Tags") {
            if viewModel.isLoadingTags && viewModel.categories.isEmpty {
                HStack {
                    Text("Chargement des tags…")
                        .foregroundStyle(OrvianTheme.inkSecondary)
                    Spacer()
                    ProgressView().controlSize(.small)
                }
            } else if viewModel.categories.isEmpty {
                Text(viewModel.tagsError ?? "Aucun tag associé")
                    .foregroundStyle(OrvianTheme.inkSecondary)
            } else {
                FlowTagsList(categories: viewModel.categories)
            }
        }
    }

    private var folderOrKindTint: Color {
        if displayedFile.isDirectory, let hex = displayedFile.color, let custom = Color(hex: hex) {
            return custom
        }
        return displayedFile.fileKind.tint
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private static func formatDate(_ timestamp: Double) -> String {
        dateFormatter.string(from: Date(timeIntervalSince1970: timestamp))
    }

    private static func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        }
        return String(format: "%d:%02d", minutes, secs)
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    var monospaced: Bool = false
    var isMuted: Bool = false

    var body: some View {
        LabeledContent {
            Text(value)
                .font(monospaced ? .callout.monospaced() : .callout.monospacedDigit())
                .foregroundStyle(isMuted ? OrvianTheme.inkTertiary : OrvianTheme.inkSecondary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        } label: {
            Text(title)
                .foregroundStyle(OrvianTheme.inkPrimary)
        }
    }
}

private struct FlowTagsList: View {
    let categories: [Category]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(categories) { category in
                HStack(spacing: 6) {
                    Circle()
                        .fill(Color(hex: category.color) ?? OrvianTheme.accent)
                        .frame(width: 9, height: 9)
                    Text(category.name)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(OrvianTheme.recessedSurface, in: Capsule())
            }
        }
        .padding(.vertical, 4)
    }
}
