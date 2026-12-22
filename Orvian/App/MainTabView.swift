import SwiftUI

/// Conteneur des onglets natifs iOS 26 (dispositions B / C / D), visionneuses
/// plein écran, feuille de Réglages et accessoire de transfert.
///
/// Le verrouillage couvre cet arbre sans le démonter. Les présentations,
/// positions de défilement et piles survivent au passage en arrière-plan.
struct MainTabView: View {
    let drive: Drive
    let session: SessionStore

    /// Navigation possédée par la session, remplacée au changement de drive.
    let shell: MainTabShellState
    @State private var showUploadSheet = false
    @State private var showSettingsSheet = false
    @AppStorage(AppLayoutMode.storageKey) private var layoutMode: AppLayoutMode = .files
    @AppStorage("favoritesReselectScrollToTop") private var favoritesReselectScrollToTop = true
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var shellWidth: CGFloat = 0
    @Namespace private var mediaZoomNamespace

    private let uploadManager = UploadManager.shared
    private let downloadService = FileDownloadService.shared

    init(drive: Drive, session: SessionStore, shell: MainTabShellState) {
        self.drive = drive
        self.session = session
        self.shell = shell
    }

    var body: some View {
        @Bindable var shell = shell
        let activeTab = shell.tab
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let usePadShell = isPad && (shellWidth > 0 ? shellWidth >= 700 : horizontalSizeClass == .regular)
        Group {
            if usePadShell {
                IPadTabView(
                    selection: tabSelection,
                    layoutMode: layoutMode,
                    uploadManager: uploadManager,
                    onShowUploads: { showUploadSheet = true }
                ) { tab in
                    tabContent(tab)
                        .environment(\.isActiveTab, activeTab == tab)
                }
            } else {
                PhoneTabView(
                    selection: tabSelection,
                    layoutMode: layoutMode,
                    uploadManager: uploadManager,
                    onShowUploads: { showUploadSheet = true }
                ) { tab in
                    tabContent(tab)
                        .environment(\.isActiveTab, activeTab == tab)
                }
                .environment(\.iPadLayout, IPadLayout(
                    isPad: isPad,
                    width: shellWidth,
                    largeText: dynamicTypeSize.isAccessibilitySize
                ))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if abs(shellWidth - newWidth) > 0.5 { shellWidth = newWidth }
        }
        .onChange(of: layoutMode) { _, mode in
            if shell.tab == .settings || (shell.tab == .search && !mode.hasSearchTab) {
                shell.tab = .home
            }
        }
        .onAppear {
            if shell.tab == .settings || (shell.tab == .search && !layoutMode.hasSearchTab) {
                shell.tab = .home
            }
        }
        .tint(.accentColor)
        .environment(\.layoutMode, layoutMode)
        .environment(\.openSettings, { showSettingsSheet = true })
        .environment(\.mediaZoomNamespace, mediaZoomNamespace)
        .sheet(isPresented: $showUploadSheet) {
            UploadProgressSheet(manager: uploadManager)
        }
        .sheet(isPresented: $showSettingsSheet) {
            SettingsView(
                session: session,
                path: $shell.navState.settingsPath,
                selectedSpace: $shell.navState.settingsSelection,
                columnVisibility: $shell.navState.splitVisibility,
                onDismiss: { showSettingsSheet = false }
            )
            .environment(\.layoutMode, layoutMode)
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: $shell.router.mediaContext) { context in
            MediaPagerView(context: context)
                .preferredColorScheme(.dark)
                .navigationTransition(.zoom(sourceID: context.sourceFileID, in: mediaZoomNamespace))
        }
        .fullScreenCover(item: $shell.router.textFile) { file in
            TextFileViewer(file: file, driveId: drive.id)
        }
        .fullScreenCover(item: $shell.router.documentPreview) { file in
            DocumentPreviewScreen(driveId: drive.id, file: file)
        }
        .overlay(alignment: .top) {
            if let message = downloadService.errorMessage {
                ErrorBanner(title: "Téléchargement impossible", message: message) {
                    withAnimation(Motion.animation(.snappy(duration: 0.2))) {
                        downloadService.errorMessage = nil
                    }
                }
                .padding(.top, 8)
            }
        }
        .animation(Motion.animation(.snappy(duration: 0.25)), value: downloadService.errorMessage != nil)
    }

    private var tabSelection: Binding<AppTab> {
        Binding(
            get: { shell.tab },
            set: { targetTab in
                guard targetTab != shell.tab else {
                    shell.navState.reset(
                        tab: targetTab,
                        scrollFavoritesToTop: favoritesReselectScrollToTop
                    )
                    return
                }
                prepareTab(targetTab)
                shell.tab = targetTab
            }
        )
    }

    private func prepareTab(_ targetTab: AppTab) {
        shell.markVisited(targetTab)
        guard targetTab == .profile else { return }
        RecentUploadsLoader.shared.prefetch(driveId: drive.id)
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        @Bindable var shell = shell
        switch tab {
        case .settings:
            SettingsView(session: session, path: $shell.navState.settingsPath,
                         selectedSpace: $shell.navState.settingsSelection,
                         columnVisibility: $shell.navState.splitVisibility)
        case .tag:
            TagsView(
                driveId: drive.id,
                router: shell.router,
                path: $shell.navState.tagsPath,
                trail: $shell.navState.tagsTrail,
                padNavigation: $shell.navState.iPadTags,
                columnVisibility: $shell.navState.splitVisibility,
                crossState: $shell.navState.tagIntersection
            )
            .environment(\.fileBrowserScope, .tag)
        case .home:
            HomeTab(
                driveId: drive.id,
                router: shell.router,
                isSelected: shell.tab == .home,
                path: $shell.navState.homePath
            )
        case .favorites:
            FavoritesView(
                driveId: drive.id,
                router: shell.router,
                path: $shell.navState.favoritesPath,
                scrollToTopRequest: shell.navState.favoritesScrollToTopRequest
            )
            .environment(\.fileBrowserScope, .favorites)
        case .profile:
            ProfileView(
                session: session,
                router: shell.router,
                path: $shell.navState.profilePath,
                isSelected: shell.tab == .profile,
                refreshRequest: shell.navState.profileRefreshRequest
            )
        case .search:
            SearchTab(
                driveId: drive.id,
                router: shell.router,
                path: $shell.navState.searchPath,
                isSelected: shell.tab == .search
            )
        }
    }
}
