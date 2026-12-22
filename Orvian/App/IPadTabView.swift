import SwiftUI

/// Barre d'onglets native de l'iPad (iOS 26) : barre flottante en verre en
/// haut de l'écran, comme les apps système. Chaque onglet isole sa pile et
/// ses commandes ; l'accessoire de transfert est partagé avec l'iPhone.
struct IPadTabView<Content: View>: View {
    @Binding private var selection: AppTab
    private let uploadManager: UploadManager
    private let onShowUploads: () -> Void
    private let content: (AppTab) -> Content
    private let downloadService = FileDownloadService.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var width: CGFloat = 0

    init(
        selection: Binding<AppTab>,
        uploadManager: UploadManager = .shared,
        onShowUploads: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (AppTab) -> Content
    ) {
        self._selection = selection
        self.uploadManager = uploadManager
        self.onShowUploads = onShowUploads
        self.content = content
    }

    var body: some View {
        TabView(selection: $selection) {
            Tab(AppTab.settings.title, systemImage: AppTab.settings.symbol, value: AppTab.settings) {
                content(.settings)
            }
            Tab(AppTab.tag.title, systemImage: AppTab.tag.symbol, value: AppTab.tag) {
                content(.tag)
            }
            Tab(AppTab.home.title, systemImage: AppTab.home.symbol, value: AppTab.home) {
                content(.home)
            }
            Tab(AppTab.favorites.title, systemImage: AppTab.favorites.symbol, value: AppTab.favorites) {
                content(.favorites)
            }
            Tab(AppTab.profile.title, systemImage: AppTab.profile.symbol, value: AppTab.profile) {
                content(.profile)
            }
        }
        .tabViewStyle(.tabBarOnly)
        .modifier(TransferAccessoryModifier(
            isEnabled: downloadService.isDownloading || uploadManager.isPillVisible,
            uploadManager: uploadManager,
            downloadService: downloadService,
            onShowUploads: onShowUploads
        ))
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if abs(width - newWidth) > 0.5 { width = newWidth }
        }
        .environment(\.iPadLayout, IPadLayout(isPad: true, width: width, largeText: dynamicTypeSize.isAccessibilitySize))
    }
}
