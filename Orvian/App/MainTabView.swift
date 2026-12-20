import SwiftUI

extension EnvironmentValues {
    @Entry var phoneBottomChromeHeight: CGFloat = 0
}

/// Conteneur des 5 onglets + navigation native + visionneuses plein écran + transferts.
///
/// Barre, de gauche à droite : Réglages · Tag · Accueil · Favoris · Profil.
/// iPhone et iPad utilisent la barre native : elle porte le verre, la
/// sélection, la réduction au défilement et l'accessoire de transfert.
/// L'option iPad « barre en bas » garde la coque manuelle ; Accueil, Favoris
/// et Tag y restent montés d'une visite à l'autre, tandis que Réglages et
/// Profil sont recréés pour limiter la mémoire.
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
    @AppStorage("iPadTabBarAtBottom") private var iPadTabBarAtBottom = false
    @AppStorage("iPhoneFloatingTabBar") private var iPhoneFloatingTabBar = false
    @AppStorage(AppInterfaceStyle.storageKey) private var interfaceStyle: AppInterfaceStyle = .standard
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var shellWidth: CGFloat = 0
    @State private var iPadWidth: CGFloat = 0
    @State private var phoneBottomChromeHeight: CGFloat = 0
    @State private var obsidienneDock = ObsidienneDockState()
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
        // Une fenêtre iPad étroite (Slide Over, Split View) reçoit la coque
        // compacte : classe de taille et largeur mesurée, jamais l'idiome seul.
        let padShell = UIDevice.current.userInterfaceIdiom == .pad
            && (shellWidth > 0 ? shellWidth >= 700 : horizontalSizeClass == .regular)
        Group {
            if padShell {
                tabletBottomBarNavigation
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
                        if abs(iPadWidth - newWidth) > 0.5 { iPadWidth = newWidth }
                    }
                    .environment(\.iPadLayout, IPadLayout(isPad: true, width: iPadWidth,
                                                        largeText: dynamicTypeSize.isAccessibilitySize))
            } else {
                if interfaceStyle.isObsidienne || interfaceStyle.isCloud || iPhoneFloatingTabBar {
                    floatingPhoneNavigation
                } else {
                    PhoneTabView(
                        selection: phoneSelection,
                        uploadManager: uploadManager,
                        onShowUploads: { showUploadSheet = true }
                    ) { tab in
                        tabContent(tab)
                            .environment(\.isActiveTab, activeTab == tab)
                    }
                }
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { newWidth in
            if abs(shellWidth - newWidth) > 0.5 { shellWidth = newWidth }
        }
        .tint(.accentColor)
        .environment(\.mediaZoomNamespace, mediaZoomNamespace)
        .sheet(isPresented: $showUploadSheet) {
            UploadProgressSheet(manager: uploadManager)
                .environment(\.interfaceStyle, interfaceStyle)
                .tint(CloudPalette.accentColor(for: interfaceStyle))
        }
        .fullScreenCover(item: $shell.router.mediaContext) { context in
            MediaPagerView(context: context)
                .preferredColorScheme(.dark)
                .environment(\.interfaceStyle, interfaceStyle)
                .tint(CloudPalette.accentColor(for: interfaceStyle))
                .navigationTransition(.zoom(sourceID: context.sourceFileID, in: mediaZoomNamespace))
        }
        .fullScreenCover(item: $shell.router.textFile) { file in
            TextFileViewer(file: file, driveId: drive.id)
                .environment(\.interfaceStyle, interfaceStyle)
                .tint(CloudPalette.accentColor(for: interfaceStyle))
        }
        .fullScreenCover(item: $shell.router.documentPreview) { file in
            DocumentPreviewScreen(driveId: drive.id, file: file)
                .environment(\.interfaceStyle, interfaceStyle)
                .tint(CloudPalette.accentColor(for: interfaceStyle))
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

    /// Coque iPad commune aux deux styles de barre, toujours ancrée en bas.
    private var tabletBottomBarNavigation: some View {
        tabs
            .environment(\.obsidienneDock, obsidienneDock)
            .overlay {
                if interfaceStyle.isObsidienne && obsidienneDock.isExpanded {
                    Color.black.opacity(0.24)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(Motion.animation(.spring(response: 0.36, dampingFraction: 0.80))) {
                                obsidienneDock.collapse()
                            }
                        }
                        .transition(.opacity)
                }
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                bottomNavigationChrome(native: !iPadTabBarAtBottom)
            }
    }

    /// Coque iPhone à barre flottante : le contenu défile derrière le verre
    /// et réserve sa clairance par `phoneBottomChromeHeight`.
    private var floatingPhoneNavigation: some View {
        tabs
            .environment(\.obsidienneDock, obsidienneDock)
            .background {
                CloudPalette.surfaceCanvas(for: interfaceStyle)
                    .ignoresSafeArea(edges: .bottom)
            }
            .environment(\.phoneBottomChromeHeight, phoneBottomChromeHeight)
            .overlay {
                if interfaceStyle.isObsidienne && obsidienneDock.isExpanded {
                    Color.black.opacity(0.28)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(Motion.animation(.spring(response: 0.36, dampingFraction: 0.80))) {
                                obsidienneDock.collapse()
                            }
                        }
                        .transition(.opacity)
                }
            }
            .overlay(alignment: .bottom) {
                bottomNavigationChrome(native: false)
                    .padding(.top, interfaceStyle.isCloud ? 0 : 8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                        if !obsidienneDock.isExpanded {
                            phoneBottomChromeHeight = $0
                        }
                    }
            }
    }

    private func bottomNavigationChrome(native: Bool) -> some View {
        @Bindable var shell = shell
        return VStack(spacing: 0) {
            if !interfaceStyle.isObsidienne {
                TransferOverlayChrome(
                    uploadManager: uploadManager,
                    onShowUploads: { showUploadSheet = true }
                )
            }

            if interfaceStyle.isObsidienne {
                ObsidienneTabBar(
                    selection: $shell.tab,
                    driveName: drive.name,
                    uploadManager: uploadManager,
                    downloadService: downloadService,
                    dock: obsidienneDock,
                    onSelect: prepareTab,
                    onReselect: { targetTab in
                        shell.navState.reset(
                            tab: targetTab,
                            scrollFavoritesToTop: favoritesReselectScrollToTop
                        )
                    },
                    onShowUploads: { showUploadSheet = true }
                )
            } else if interfaceStyle.isCloud {
                CloudBottomTabBar(
                    selection: $shell.tab,
                    onSelect: prepareTab,
                    onReselect: { targetTab in
                        shell.navState.reset(
                            tab: targetTab,
                            scrollFavoritesToTop: favoritesReselectScrollToTop
                        )
                    }
                )
            } else if native {
                NativeBottomTabBar(
                    selection: $shell.tab,
                    onSelect: prepareTab,
                    onReselect: { targetTab in
                        shell.navState.reset(
                            tab: targetTab,
                            scrollFavoritesToTop: favoritesReselectScrollToTop
                        )
                    }
                )
                .frame(maxWidth: .infinity)
                .frame(height: 49)
            } else {
                FloatingTabBar(
                    selection: $shell.tab,
                    onSelect: prepareTab,
                    onReselect: { targetTab in
                        shell.navState.reset(
                            tab: targetTab,
                            scrollFavoritesToTop: favoritesReselectScrollToTop
                        )
                    }
                )
            }
        }
        .padding(.bottom, interfaceStyle.isCloud ? 0 : 4)
    }

    /// La barre native réécrit la sélection au toucher, y compris quand
    /// l'onglet est déjà actif : le second appui réinitialise sa pile.
    private var phoneSelection: Binding<AppTab> {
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
        // Avant la sélection : l'onglet doit pouvoir se monter
        // dans le même tour pour ne pas afficher un cadre vide.
        shell.markVisited(targetTab)
        guard targetTab == .profile else { return }
        // Démarre au clic, avant que ProfileView soit montée.
        // Sa propre tâche rejoint ensuite la même requête.
        RecentUploadsLoader.shared.prefetch(driveId: drive.id)
    }

    private var tabs: some View {
        ZStack {
            tabPane(.settings) { tabContent(.settings) }
            tabPane(.tag) { tabContent(.tag) }
            tabPane(.home) { tabContent(.home) }
            tabPane(.favorites) { tabContent(.favorites) }
            tabPane(.profile) { tabContent(.profile) }
        }
    }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        // Même pattern que `body` : bindings vers l'état persistant.
        @Bindable var shell = shell
        Group {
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
        .tint(CloudPalette.accentColor(for: interfaceStyle))
    }

    private func phonePaneReservesChrome(_ tab: AppTab) -> Bool {
        (tab == .settings || tab == .profile) && phoneBottomChromeHeight > 0
    }

    @ViewBuilder
    private func tabPane(_ target: AppTab, @ViewBuilder content: () -> some View) -> some View {
        // Coques à rétention manuelle (iPhone flottant et iPad barre basse) :
        // Accueil, Favoris et Tag restent montés une fois visités (données et
        // position de défilement conservées) ; Réglages et Profil ne sont
        // montés que lorsqu'ils sont sélectionnés.
        if target == shell.tab || (target.isKeptAlive && shell.visitedTabs.contains(target)) {
            content()
                .safeAreaPadding(.bottom, phonePaneReservesChrome(target) ? phoneBottomChromeHeight : 0)
                .environment(\.phoneBottomChromeHeight, phonePaneReservesChrome(target) ? 0 : phoneBottomChromeHeight)
                .environment(\.isActiveTab, shell.tab == target)
                .opacity(shell.tab == target ? 1 : 0)
                .allowsHitTesting(shell.tab == target)
                .accessibilityHidden(shell.tab != target)
        } else {
            Color.clear
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

/// Isole les mises à jour fréquentes de progression de la racine qui héberge
/// les onglets. Un tick de transfert ne reconstruit ainsi que ces deux pastilles.
private struct TransferOverlayChrome: View {
    let uploadManager: UploadManager
    let onShowUploads: () -> Void

    private let downloadService = FileDownloadService.shared

    var body: some View {
        VStack(spacing: 0) {
            if downloadService.isDownloading {
                DownloadProgressBanner(service: downloadService) {
                    downloadService.cancelDownload()
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .opacity.combined(with: .scale(scale: 0.9))
                ))
            }

            if uploadManager.isPillVisible {
                UploadProgressPill(manager: uploadManager) {
                    onShowUploads()
                }
                .transition(.asymmetric(
                    insertion: .move(edge: .bottom).combined(with: .opacity),
                    removal: .opacity.combined(with: .scale(scale: 0.9))
                ))
            }

            if downloadService.isDownloading || uploadManager.isPillVisible {
                Color.clear.frame(height: 8)
            }
        }
        .animation(Motion.animation(.snappy(duration: 0.28)), value: uploadManager.isPillVisible)
        .animation(Motion.animation(.snappy(duration: 0.28)), value: downloadService.isDownloading)
    }
}

/// Bannière compacte au-dessus de la barre d'onglets : progression réelle du
/// téléchargement en cours et bouton d'annulation. L'ancien comportement ne
/// fournissait aucun retour ni moyen d'arrêter un transfert, parfois long.
private struct DownloadProgressBanner: View {
    let service: FileDownloadService
    let onCancel: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            if service.progress > 0.001 {
                ProgressView(value: service.progress)
                    .tint(Color.accentColor)
            } else {
                ProgressView()
                    .controlSize(.small)
                    .tint(Color.accentColor)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text(service.downloadingFileName ?? "Téléchargement…")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if service.progress > 0.001 {
                    Text("\(Int((service.progress * 100).rounded())) %")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 8)

            Button(action: onCancel) {
                Text("Annuler")
                    .font(.footnote.weight(.semibold))
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .floatingChrome(Capsule())
        .padding(.horizontal, DS.gridMargin + 8)
        .accessibilityLabel("Téléchargement en cours")
    }
}
