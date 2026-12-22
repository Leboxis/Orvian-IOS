import SwiftUI

/// Barre d'onglets native de l'iPad (iOS 26), alignée sur la disposition
/// active (B, C ou D) tout en adaptant les grilles à la largeur d'écran.
struct IPadTabView<Content: View>: View {
    @Binding private var selection: AppTab
    private let layoutMode: AppLayoutMode
    private let uploadManager: UploadManager
    private let onShowUploads: () -> Void
    private let content: (AppTab) -> Content
    private let downloadService = FileDownloadService.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var width: CGFloat = 0

    init(
        selection: Binding<AppTab>,
        layoutMode: AppLayoutMode = .files,
        uploadManager: UploadManager = .shared,
        onShowUploads: @escaping () -> Void = {},
        @ViewBuilder content: @escaping (AppTab) -> Content
    ) {
        self._selection = selection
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
