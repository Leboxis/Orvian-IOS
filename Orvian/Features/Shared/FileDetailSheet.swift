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
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage("defaultFolderColor") private var defaultFolderColor = "#4285F5"

    @State private var viewModel = FileDetailsViewModel()
    @State private var thumbnail: UIImage?
    @State private var videoInfo: MediaMetadataStore.Info?

    private var displayedFile: DriveFile { viewModel.file ?? file }

    private var folderTint: Color {
        Color(hex: displayedFile.color) ?? Color(hex: defaultFolderColor) ?? FileKind.folder.tint
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: OrvianSpacing.md) {
                heroPreviewCard
                quickFactsStrip
                metadataCard
                if displayedFile.isVideo {
                    videoMetadataCard
                }
                if !isTrashed {
                    tagsCard
                }
            }
            .padding(OrvianSpacing.md)
        }
        .background(OrvianTheme.groupedCanvas)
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

    private var heroPreviewCard: some View {
        VStack(alignment: .leading, spacing: OrvianSpacing.sm) {
            ZStack {
                if let thumbnail {
                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFill()
                        .blur(radius: 26)
                        .opacity(colorScheme == .dark ? 0.35 : 0.25)
                        .clipped()

                    Image(uiImage: thumbnail)
                        .resizable()
                        .scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .padding(12)
                        .shadow(color: Color.black.opacity(0.24), radius: 12, y: 4)
                } else if displayedFile.isDirectory {
                    folderTint.opacity(colorScheme == .dark ? 0.14 : 0.08)
                    BespokeFolderArtwork(tint: folderTint)
                        .frame(width: 112, height: 96)
                } else {
                    BespokeFileArtwork(
                        kind: displayedFile.fileKind,
                        fileExtension: displayedFile.fileExtension ?? (displayedFile.name as NSString).pathExtension
                    )
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 176)
            .clipShape(RoundedRectangle(cornerRadius: OrvianRadius.tile, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                Text(displayedFile.name)
                    .font(.headline)
                    .foregroundStyle(OrvianTheme.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                HStack(spacing: 8) {
                    Label(displayedFile.fileKind.label, systemImage: displayedFile.fileKind.symbolName)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(displayedFile.isDirectory ? folderTint : displayedFile.fileKind.tint)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(
                            (displayedFile.isDirectory ? folderTint : displayedFile.fileKind.tint).opacity(0.14),
                            in: Capsule()
                        )

                    if displayedFile.isFavorite == true {
                        Label("Favori", systemImage: "star.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(OrvianTheme.favorite)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(OrvianTheme.favorite.opacity(0.14), in: Capsule())
                    }
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 2)
        }
        .padding(OrvianSpacing.sm)
        .orvianCard(cornerRadius: OrvianRadius.card)
    }

    private var quickFactsStrip: some View {
        HStack(spacing: OrvianSpacing.xs) {
            QuickFactTile(
                title: displayedFile.isDirectory ? "Poids dossier" : "Taille",
                value: quickSizeText
            )

            if let videoInfo {
                QuickFactTile(title: "Durée", value: Self.formatDuration(videoInfo.duration))
                QuickFactTile(
                    title: "Définition",
                    value: videoInfo.is4KOrAbove ? "4K" : videoInfo.orientation.title
                )
            } else if let modified = displayedFile.updatedAt ?? displayedFile.lastModifiedAt {
                QuickFactTile(title: "Modifié", value: Self.shortDate(modified))
            }
        }
    }

    private var quickSizeText: String {
        if displayedFile.isDirectory {
            if viewModel.isLoadingFolderSize { return "Calcul…" }
            if let folderSize = viewModel.folderSize { return ByteFormatter.format(folderSize) }
            return "Indisponible"
        }
        return ByteFormatter.format(displayedFile.size)
    }

    private var metadataCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailSectionTitle("Informations")
            Divider().overlay(OrvianTheme.hairline)

            VStack(spacing: 0) {
                DetailRow(title: "Type", value: displayedFile.fileKind.label)

                if displayedFile.isDirectory {
                    Divider().padding(.leading, OrvianSpacing.md)
                    if viewModel.isLoadingFolderSize {
                        HStack {
                            Text("Taille du dossier")
                            Spacer()
                            ProgressView().controlSize(.small)
                        }
                        .padding(.horizontal, OrvianSpacing.md)
                        .frame(minHeight: 44)
                    } else if let folderSize = viewModel.folderSize {
                        DetailRow(title: "Taille du dossier", value: ByteFormatter.format(folderSize))
                    } else if let error = viewModel.folderSizeError {
                        DetailRow(title: "Taille du dossier", value: error, isMuted: true)
                    }
                } else {
                    Divider().padding(.leading, OrvianSpacing.md)
                    DetailRow(title: "Taille", value: ByteFormatter.format(displayedFile.size))
                }

                if let added = displayedFile.addedAt {
                    Divider().padding(.leading, OrvianSpacing.md)
                    DetailRow(title: "Ajouté le", value: Self.formatDate(added))
                }
                if let modified = displayedFile.updatedAt ?? displayedFile.lastModifiedAt {
                    Divider().padding(.leading, OrvianSpacing.md)
                    DetailRow(title: "Modifié le", value: Self.formatDate(modified))
                }
                if let path = displayedFile.path, !path.isEmpty {
                    Divider().padding(.leading, OrvianSpacing.md)
                    DetailRow(title: "Emplacement", value: path, monospaced: true)
                }
                if let mime = displayedFile.mimeType, !mime.isEmpty {
                    Divider().padding(.leading, OrvianSpacing.md)
                    DetailRow(title: "Format MIME", value: mime, monospaced: true)
                }
                if let infoError = viewModel.infoError {
                    Text(infoError)
                        .font(.caption)
                        .foregroundStyle(OrvianTheme.inkSecondary)
                        .padding(OrvianSpacing.md)
                }
            }
        }
        .orvianCard(cornerRadius: OrvianRadius.card)
    }

    private var videoMetadataCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailSectionTitle("Vidéo")
            Divider().overlay(OrvianTheme.hairline)

            if let videoInfo {
                VStack(spacing: 0) {
                    DetailRow(title: "Durée", value: Self.formatDuration(videoInfo.duration))
                    Divider().padding(.leading, OrvianSpacing.md)
                    DetailRow(title: "Orientation", value: videoInfo.orientation.title)
                    if videoInfo.maximumDimension > 0 {
                        Divider().padding(.leading, OrvianSpacing.md)
                        DetailRow(
                            title: "Définition max.",
                            value: "\(Int(videoInfo.maximumDimension)) px" + (videoInfo.is4KOrAbove ? " (4K+)" : "")
                        )
                    }
                }
            } else {
                HStack {
                    Text("Analyse des métadonnées…")
                        .font(.subheadline)
                        .foregroundStyle(OrvianTheme.inkSecondary)
                    Spacer()
                    ProgressView().controlSize(.small)
                }
                .padding(OrvianSpacing.md)
            }
        }
        .orvianCard(cornerRadius: OrvianRadius.card)
    }

    private var tagsCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            DetailSectionTitle("Tags")
            Divider().overlay(OrvianTheme.hairline)

            Group {
                if viewModel.isLoadingTags && viewModel.categories.isEmpty {
                    HStack {
                        Text("Chargement des tags…")
                            .font(.subheadline)
                            .foregroundStyle(OrvianTheme.inkSecondary)
                        Spacer()
                        ProgressView().controlSize(.small)
                    }
                } else if viewModel.categories.isEmpty {
                    Text(viewModel.tagsError ?? "Aucun tag associé")
                        .font(.subheadline)
                        .foregroundStyle(OrvianTheme.inkSecondary)
                } else {
                    FlowTagsList(categories: viewModel.categories)
                }
            }
            .padding(OrvianSpacing.md)
        }
        .orvianCard(cornerRadius: OrvianRadius.card)
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .none
        return formatter
    }()

    private static func formatDate(_ timestamp: Double) -> String {
        dateFormatter.string(from: Date(timeIntervalSince1970: timestamp))
    }

    private static func shortDate(_ timestamp: Double) -> String {
        shortDateFormatter.string(from: Date(timeIntervalSince1970: timestamp))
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

private struct DetailSectionTitle: View {
    let title: String
    init(_ title: String) { self.title = title }

    var body: some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(OrvianTheme.inkSecondary)
            .textCase(.uppercase)
            .padding(.horizontal, OrvianSpacing.md)
            .padding(.vertical, 10)
    }
}

private struct QuickFactTile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(OrvianTheme.inkSecondary)
                .lineLimit(1)
            Text(value)
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(OrvianTheme.inkPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .orvianCard(cornerRadius: OrvianRadius.tile)
    }
}

private struct DetailRow: View {
    let title: String
    let value: String
    var monospaced: Bool = false
    var isMuted: Bool = false

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(OrvianTheme.inkPrimary)
            Spacer(minLength: 8)
            Text(value)
                .font(monospaced ? .callout.monospaced() : .callout.monospacedDigit())
                .foregroundStyle(isMuted ? OrvianTheme.inkTertiary : OrvianTheme.inkSecondary)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
        .padding(.horizontal, OrvianSpacing.md)
        .padding(.vertical, 11)
        .frame(minHeight: 44)
    }
}

private struct FlowTagsList: View {
    let categories: [Category]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(categories) { category in
                let pigment = Color(hex: category.color) ?? OrvianTheme.accent
                HStack(spacing: 6) {
                    Circle()
                        .fill(pigment)
                        .frame(width: 9, height: 9)
                    Text(category.name)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(pigment.opacity(0.14), in: Capsule())
            }
        }
    }
}
