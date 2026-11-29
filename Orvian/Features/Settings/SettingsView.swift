import SwiftUI

struct SettingsView: View {
    let session: SessionStore
    @Bindable var navState: TabNavigationState
    var drive: Drive? = nil

    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @AppStorage(AppAppearance.storageKey) private var appearance = AppAppearance.system
    @AppStorage("iPadTabBarAtBottom") private var iPadTabBarAtBottom = false
    @AppStorage("hapticFeedbackEnabled") private var hapticFeedbackEnabled = true
    @AppStorage("showFileSizes") private var showFileSizes = true
    @AppStorage("showFavoriteStars") private var showFavoriteStars = true
    @AppStorage("defaultFolderColor") private var defaultFolderColor = "#4285F5"
    @AppStorage("phoneFileGridColumns") private var phoneColumns = 3
    @AppStorage("padFileGridDensity") private var padDensity = 4
    @AppStorage("tagGridColumns") private var tagGridColumns = 2
    @AppStorage("alwaysShowSearch") private var alwaysShowSearch = false
    @AppStorage("showBreadcrumb") private var showBreadcrumb = true
    @AppStorage("searchRestrictedToFolder") private var searchRestrictedToFolder = true
    @AppStorage("foldersFirstInTags") private var foldersFirstInTags = true
    @AppStorage("favoritesReselectScrollToTop") private var favoritesReselectScrollToTop = true
    @AppStorage("prefetchThumbnails") private var prefetchThumbnails = true
    @AppStorage("prefetchVideoURLs") private var prefetchVideoURLs = false
    @AppStorage("prefetchOnWiFiOnly") private var prefetchOnWiFiOnly = true
    @AppStorage("thumbnailCacheLimitMB") private var thumbnailCacheLimitMB = 250
    @AppStorage("networkCacheLimitMB") private var networkCacheLimitMB = 100
    @AppStorage(PerfTimer.settingsKey) private var networkPerfEnabled = true

    @State private var showAppLockSetup = false
    @State private var isLockConfigured = AppLockStore.isConfigured
    @State private var thumbnailDiskSize = 0
    @State private var cacheNotice: String?

    private var usesSplitLayout: Bool {
        iPadLayout.isPad && horizontalSizeClass == .regular
    }

    var body: some View {
        Group {
            if usesSplitLayout {
                NavigationSplitView(columnVisibility: $navState.splitVisibility) {
                    List(selection: $navState.settingsSelection) {
                        ForEach(Self.routes, id: \.route) { item in
                            Label(item.title, systemImage: item.symbol)
                                .tag(item.route)
                                .frame(minHeight: 44)
                        }
                    }
                    .listStyle(.sidebar)
                    .navigationTitle("Réglages")
                } detail: {
                    NavigationStack {
                        detailView(for: navState.settingsSelection ?? .appearance)
                    }
                }
            } else {
                NavigationStack(path: $navState.settingsPath) {
                    List {
                        Section {
                            ForEach(Self.routes, id: \.route) { item in
                                NavigationLink(value: item.route) {
                                    Label(item.title, systemImage: item.symbol)
                                        .frame(minHeight: 44)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .navigationTitle("Réglages")
                    .navigationDestination(for: SettingsRoute.self) { route in
                        detailView(for: route)
                    }
                }
            }
        }
        .sheet(isPresented: $showAppLockSetup) {
            AppLockSetupSheet {
                isLockConfigured = AppLockStore.isConfigured
            }
        }
        .task {
            isLockConfigured = AppLockStore.isConfigured
            thumbnailDiskSize = await ThumbnailProvider.shared.diskCacheSize()
        }
        .alert(
            "Cache nettoyé",
            isPresented: Binding(
                get: { cacheNotice != nil },
                set: { if !$0 { cacheNotice = nil } }
            )
        ) {
            Button("OK", role: .cancel) { cacheNotice = nil }
        } message: {
            Text(cacheNotice ?? "")
        }
    }

    private static let routes: [(route: SettingsRoute, title: String, symbol: String)] = [
        (.appearance, "Apparence", "paintbrush"),
        (.media, "Médias et affichage", "square.grid.2x2"),
        (.subtitles, "Sous-titres", "captions.bubble"),
        (.storage, "Stockage et cache", "internaldrive"),
        (.security, "Sécurité", "lock.shield")
    ]

    @ViewBuilder
    private func detailView(for route: SettingsRoute) -> some View {
        switch route {
        case .appearance:
            appearanceForm
        case .media:
            mediaForm
        case .subtitles:
            SubtitleSettingsView()
        case .storage:
            storageForm
        case .security:
            securityForm
        }
    }

    private var appearanceForm: some View {
        Form {
            Section("Thème") {
                Picker("Apparence", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
            }

            if iPadLayout.isPad {
                Section("Disposition iPad") {
                    Toggle("Barre d'onglets compacte (sans barre latérale)", isOn: $iPadTabBarAtBottom)
                }
            }

            Section("Retours tactiles") {
                Toggle("Vibrations haptiques", isOn: $hapticFeedbackEnabled)
            }

            Section("Dossiers") {
                ColorPicker(
                    "Couleur par défaut des dossiers",
                    selection: Binding(
                        get: { Color(hex: defaultFolderColor) ?? FileKind.folder.tint },
                        set: { defaultFolderColor = $0.toHex() ?? "#4285F5" }
                    ),
                    supportsOpacity: false
                )
            }
        }
        .navigationTitle("Apparence")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var mediaForm: some View {
        Form {
            Section("Grilles de fichiers") {
                if iPadLayout.isPad {
                    Stepper("Densité iPad : \(padDensity) colonnes visées", value: $padDensity, in: 2...7)
                } else {
                    Stepper("Colonnes iPhone : \(phoneColumns)", value: $phoneColumns, in: 2...3)
                }
                Stepper("Colonnes des tags : \(tagGridColumns)", value: $tagGridColumns, in: 1...3)
                Toggle("Afficher la taille des fichiers", isOn: $showFileSizes)
                Toggle("Afficher l'étoile des favoris", isOn: $showFavoriteStars)
            }

            Section("Navigation et recherche") {
                Toggle("Afficher toujours la barre de recherche", isOn: $alwaysShowSearch)
                Toggle("Afficher le fil d'Ariane", isOn: $showBreadcrumb)
                Toggle("Limiter la recherche au dossier ouvert", isOn: $searchRestrictedToFolder)
                Toggle("Placer les dossiers en tête dans les tags", isOn: $foldersFirstInTags)
                Toggle("Revenir en haut des favoris au second appui", isOn: $favoritesReselectScrollToTop)
            }
        }
        .navigationTitle("Médias et affichage")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var storageForm: some View {
        Form {
            Section("Préchargement") {
                Toggle("Précharger les miniatures", isOn: $prefetchThumbnails)
                Toggle("Précharger les liens vidéo", isOn: $prefetchVideoURLs)
                Toggle("Préchargement uniquement en Wi-Fi", isOn: $prefetchOnWiFiOnly)
            }

            Section("Limites de cache") {
                Picker("Cache miniatures", selection: $thumbnailCacheLimitMB) {
                    Text("100 Mo").tag(100)
                    Text("250 Mo").tag(250)
                    Text("500 Mo").tag(500)
                    Text("1 Go").tag(1000)
                }
                .onChange(of: thumbnailCacheLimitMB) { _, _ in
                    Task { await ThumbnailProvider.shared.enforceDiskLimit() }
                }

                Picker("Cache réseau HTTP", selection: $networkCacheLimitMB) {
                    Text("50 Mo").tag(50)
                    Text("100 Mo").tag(100)
                    Text("250 Mo").tag(250)
                }
                .onChange(of: networkCacheLimitMB) { _, _ in
                    Task { await APIClient.shared.applyCacheSettings() }
                }

                LabeledContent("Taille actuelle des miniatures") {
                    Text(ByteFormatter.format(thumbnailDiskSize))
                        .monospacedDigit()
                }
            }

            Section("Maintenance") {
                Button("Purger le cache des miniatures", role: .destructive) {
                    Task {
                        await ThumbnailProvider.shared.purgeDiskCache()
                        await HiresImageStore.shared.purgeCache()
                        await GIFImageStore.shared.purgeCache()
                        thumbnailDiskSize = await ThumbnailProvider.shared.diskCacheSize()
                        cacheNotice = "Le cache des images et miniatures a été vidé."
                    }
                }

                Button("Vider le cache réseau et les listes", role: .destructive) {
                    Task {
                        await APIClient.shared.clearHTTPCache()
                        DirectoryListStore.shared.clear()
                        FavoritesDiskCache.shared.clear()
                        cacheNotice = "Les caches de listes et réponses HTTP ont été vidés."
                    }
                }
            }

            Section("Diagnostic") {
                Toggle("Mesurer les performances réseau", isOn: $networkPerfEnabled)
            }
        }
        .navigationTitle("Stockage et cache")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var securityForm: some View {
        Form {
            Section("Verrouillage de l'application") {
                if isLockConfigured {
                    Button("Modifier le code PIN") {
                        showAppLockSetup = true
                    }
                    Button("Désactiver le verrouillage", role: .destructive) {
                        AppLockStore.clear()
                        isLockConfigured = false
                    }
                } else {
                    Button("Activer un code PIN / Face ID") {
                        showAppLockSetup = true
                    }
                }
            }

            Section("Session") {
                if let drive {
                    LabeledContent("Drive sélectionné", value: drive.name)
                }
                LabeledContent(
                    "Stockage du token",
                    value: session.usesTemporaryCredentials ? "Stockage local (LiveContainer)" : "Trousseau iOS"
                )
            }
        }
        .navigationTitle("Sécurité")
        .navigationBarTitleDisplayMode(.inline)
    }
}
