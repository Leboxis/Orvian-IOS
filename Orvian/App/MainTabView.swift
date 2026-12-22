import SwiftUI

/// Conteneur des 5 onglets + navigation native + visionneuses plein écran + transferts.
///
/// Barre, de gauche à droite : Réglages · Tag · Accueil · Favoris · Profil.
/// iPhone et iPad utilisent la `TabView` système d'iOS 26 : elle porte le
/// Liquid Glass, la sélection, la réduction au défilement et l'accessoire
/// de transfert. Un second appui sur l'onglet actif ramène sa pile à la racine.
///
/// Le verrouillage couvre cet arbre sans le démonter. Les présentations,
/// positions de défilement et piles survivent au passage en arrière-plan.
struct MainTabView: View {
    let drive: Drive
    let session: SessionStore

    /// Navigation possédée par la session, remplacée au changement de drive.
    let shell: MainTabShellState
    @State private var showUploadSheet = false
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
        // Pattern @Observable : donne accès aux bindings `$shell.tab`,
        // `$shell.router.mediaContext`, `$shell.navState.homePath`…
        @Bindable var shell = shell
        let activeTab = shell.tab
        let isPad = UIDevice.current.userInterfaceIdiom == .pad
        let usePadShell = isPad && (shellWidth > 0 ? shellWidth >= 700 : horizontalSizeClass == .regular)
        Group {
            if usePadShell {
                IPadTabView(
                    selection: tabSelection,
                    uploadManager: uploadManager,
                    onShowUploads: { showUploadSheet = true }
                ) { tab in
                    tabContent(tab)
                        .environment(\.isActiveTab, activeTab == tab)
                }
            } else {
                PhoneTabView(
                    selection: tabSelection,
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
        .tint(.accentColor)
        .environment(\.mediaZoomNamespace, mediaZoomNamespace)
        .sheet(isPresented: $showUploadSheet) {
            UploadProgressSheet(manager: uploadManager)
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

    /// La barre native réécrit la sélection au toucher, y compris quand
    /// l'onglet est déjà actif : le second appui réinitialise sa pile.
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
        // Démarre au clic, avant que ProfileView soit montée.
        // Sa propre tâche rejoint ensuite la même requête.
        RecentUploadsLoader.shared.prefetch(driveId: drive.id)
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        // Même pattern que `body` : bindings vers l'état persistant.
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
        }
    }
}
