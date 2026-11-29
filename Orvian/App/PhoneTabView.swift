import SwiftUI

/// Barre d'onglets native de l'iPhone (iOS 26).
///
/// Le système fournit le verre, la sélection, la réduction au défilement et
/// la place de l'accessoire de transfert. La coque garde la propriété des
/// piles de navigation et de l'onglet sélectionné.
struct PhoneTabView<Content: View>: View {
    @Binding private var selection: AppTab
    private let uploadManager: UploadManager
    private let onShowUploads: () -> Void
    private let content: (AppTab) -> Content
    private let downloadService = FileDownloadService.shared

    init(
        selection: Binding<AppTab>,
        uploadManager: UploadManager,
        onShowUploads: @escaping () -> Void,
        @ViewBuilder content: @escaping (AppTab) -> Content
    ) {
        _selection = selection
        self.uploadManager = uploadManager
        self.onShowUploads = onShowUploads
        self.content = content
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab(AppTab.settings.title, image: AppTab.settings.tablerAssetName(selected: false), value: AppTab.settings) {
                content(.settings)
            }
            Tab(AppTab.tag.title, image: AppTab.tag.tablerAssetName(selected: false), value: AppTab.tag) {
                content(.tag)
            }
            Tab(AppTab.home.title, image: AppTab.home.tablerAssetName(selected: false), value: AppTab.home) {
                content(.home)
            }
            Tab(AppTab.favorites.title, image: AppTab.favorites.tablerAssetName(selected: false), value: AppTab.favorites) {
                content(.favorites)
            }
            Tab(AppTab.profile.title, image: AppTab.profile.tablerAssetName(selected: false), value: AppTab.profile) {
                content(.profile)
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .modifier(TransferAccessoryModifier(
            isEnabled: hasTransfer,
            uploadManager: uploadManager,
            downloadService: downloadService,
            onShowUploads: onShowUploads
        ))
    }

    private var hasTransfer: Bool {
        downloadService.isDownloading || uploadManager.isPillVisible
    }
}

/// `tabViewBottomAccessory(isEnabled:)` n'existe qu'à partir d'iOS 26.1 ;
/// sur 26.0, un contenu vide retire l'accessoire de la barre.
private struct TransferAccessoryModifier: ViewModifier {
    let isEnabled: Bool
    let uploadManager: UploadManager
    let downloadService: FileDownloadService
    let onShowUploads: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 26.1, *) {
            content.tabViewBottomAccessory(isEnabled: isEnabled) {
                accessory
            }
        } else {
            content.tabViewBottomAccessory {
                if isEnabled {
                    accessory
                }
            }
        }
    }

    @ViewBuilder
    private var accessory: some View {
        TransferBottomAccessory(
            uploadManager: uploadManager,
            downloadService: downloadService,
            onShowUploads: onShowUploads
        )
    }
}

/// Accessoire de la barre native : une seule ligne, sans matière propre, que
/// le système installe au-dessus de la barre ou en ligne quand elle se réduit.
private struct TransferBottomAccessory: View {
    let uploadManager: UploadManager
    let downloadService: FileDownloadService
    let onShowUploads: () -> Void

    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    private var isInline: Bool {
        if case .inline? = placement { return true }
        return false
    }

    var body: some View {
        Group {
            if downloadService.isDownloading {
                downloadRow
            } else {
                uploadRow
            }
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .frame(minHeight: 44)
    }

    private var downloadRow: some View {
        HStack(spacing: 10) {
            if downloadService.progress > 0.001 {
                ProgressView(value: downloadService.progress)
                    .tint(Color.accentColor)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.accentColor)
            }

            if !isInline {
                Text(downloadService.downloadingFileName ?? "Téléchargement…")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            if downloadService.progress > 0.001 {
                Text("\(Int((downloadService.progress * 100).rounded())) %")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Button {
                downloadService.cancelDownload()
            } label: {
                Text("Annuler")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var uploadRow: some View {
        Button(action: onShowUploads) {
            HStack(spacing: 10) {
                if uploadManager.activeTasksCount > 0 {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Color.accentColor)
                } else if uploadManager.hasFailures {
                    Image(systemName: "exclamationmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.orange)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 15))
                        .foregroundStyle(.green)
                }

                Text(uploadTitle)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                if uploadManager.activeTasksCount > 0 {
                    Text("\(Int(uploadManager.overallProgress * 100)) %")
                        .font(.caption2.monospacedDigit().weight(.bold))
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 8)

                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Suivi des imports")
        .accessibilityValue(uploadAccessibilityValue)
    }

    private var uploadTitle: String {
        let count = uploadManager.activeTasksCount
        if count > 0 {
            if isInline {
                return count == 1 ? "1 import" : "\(count) imports"
            }
            return count == 1 ? "1 import en cours" : "\(count) imports en cours"
        }
        return uploadManager.hasFailures ? "Erreur de transfert" : "Import terminé"
    }

    private var uploadAccessibilityValue: String {
        if uploadManager.activeTasksCount > 0 {
            return "\(Int(uploadManager.overallProgress * 100)) pour cent"
        }
        return uploadManager.hasFailures ? "Erreur de transfert" : "Import terminé"
    }
}
