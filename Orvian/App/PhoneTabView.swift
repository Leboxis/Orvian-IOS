import SwiftUI

/// Barre d'onglets native de l'iPhone (iOS 26), adaptée à la disposition
/// active :
/// - B (App Fichiers) : Accueil · Favoris · Tags · Profil + bouton Recherche séparé
/// - C (Une main)     : Accueil · Tags · Favoris · Compte
/// - D (Photos)       : Tags · Favoris · Accueil · Profil
struct PhoneTabView<Content: View>: View {
    @Binding private var selection: AppTab
    private let layoutMode: AppLayoutMode
    private let uploadManager: UploadManager
    private let onShowUploads: () -> Void
    private let content: (AppTab) -> Content
    private let downloadService = FileDownloadService.shared

    init(
        selection: Binding<AppTab>,
        layoutMode: AppLayoutMode = .files,
        uploadManager: UploadManager,
        onShowUploads: @escaping () -> Void,
        @ViewBuilder content: @escaping (AppTab) -> Content
    ) {
        _selection = selection
        self.layoutMode = layoutMode
        self.uploadManager = uploadManager
        self.onShowUploads = onShowUploads
        self.content = content
    }

    var body: some View {
        TabView(selection: $selection) {
            switch layoutMode {
            case .files:
                Tab(AppTab.home.title, systemImage: AppTab.home.symbol, value: AppTab.home) {
                    content(.home)
                }
                Tab(AppTab.favorites.title, systemImage: AppTab.favorites.symbol, value: AppTab.favorites) {
                    content(.favorites)
                }
                Tab(AppTab.tag.title, systemImage: AppTab.tag.symbol, value: AppTab.tag) {
                    content(.tag)
                }
                Tab(AppTab.profile.title, systemImage: AppTab.profile.symbol, value: AppTab.profile) {
                    content(.profile)
                }
                Tab(value: AppTab.search, role: .search) {
                    content(.search)
                }
            case .thumb:
                Tab(AppTab.home.title, systemImage: AppTab.home.symbol, value: AppTab.home) {
                    content(.home)
                }
                Tab(AppTab.tag.title, systemImage: AppTab.tag.symbol, value: AppTab.tag) {
                    content(.tag)
                }
                Tab(AppTab.favorites.title, systemImage: AppTab.favorites.symbol, value: AppTab.favorites) {
                    content(.favorites)
                }
                Tab("Compte", systemImage: AppTab.profile.symbol, value: AppTab.profile) {
                    content(.profile)
                }
            case .photos:
                Tab(AppTab.tag.title, systemImage: AppTab.tag.symbol, value: AppTab.tag) {
                    content(.tag)
                }
                Tab(AppTab.favorites.title, systemImage: AppTab.favorites.symbol, value: AppTab.favorites) {
                    content(.favorites)
                }
                Tab(AppTab.home.title, systemImage: AppTab.home.symbol, value: AppTab.home) {
                    content(.home)
                }
                Tab(AppTab.profile.title, systemImage: AppTab.profile.symbol, value: AppTab.profile) {
                    content(.profile)
                }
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
/// Partagé par les barres iPhone et iPad.
struct TransferAccessoryModifier: ViewModifier {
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
            .pressable(0.98)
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
                        .font(.subheadline)
                        .foregroundStyle(DS.Status.warningInk)
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.subheadline)
                        .foregroundStyle(DS.Status.okInk)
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
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .pressable(0.98)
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
