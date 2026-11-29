import SwiftUI

struct SettingsView: View {
    let session: SessionStore
    @Bindable var navState: TabNavigationState
    var drive: Drive? = nil

    @Environment(\.iPadLayout) private var iPadLayout
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.phoneBottomChromeHeight) private var phoneBottomChromeHeight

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
                            HStack(spacing: 12) {
                                OrvianIconBadge(systemImage: item.symbol, tint: item.tint, size: 28)
                                Text(item.title)
                                    .font(.body)
                            }
                            .tag(item.route)
                            .frame(minHeight: 46)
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
                                    HStack(spacing: 12) {
                                        OrvianIconBadge(systemImage: item.symbol, tint: item.tint, size: 32)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.title)
                                                .font(.body.weight(.medium))
                                                .foregroundStyle(OrvianTheme.inkPrimary)
                                            if let subtitle = routeSubtitle(for: item.route) {
                                                Text(subtitle)
                                                    .font(.caption)
                                                    .foregroundStyle(OrvianTheme.inkSecondary)
                                            }
                                        }
                                    }
                                    .frame(minHeight: 48)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .contentMargins(.bottom, phoneBottomChromeHeight + 16, for: .scrollContent)
                    .background { OrvianAmbientBackdrop(grouped: true) }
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

    private static let routes: [(route: SettingsRoute, title: String, symbol: String, tint: Color)] = [
        (.appearance, "Apparence", "paintbrush.fill", .indigo),
        (.media, "Médias et affichage", "square.grid.2x2.fill", Color(red: 0.0, green: 0.40, blue: 1.0)),
        (.subtitles, "Sous-titres", "captions.bubble.fill", .teal),
        (.storage, "Stockage et cache", "internaldrive.fill", .orange),
        (.security, "Sécurité", "lock.shield.fill", .green)
    ]

    private func routeSubtitle(for route: SettingsRoute) -> String? {
        switch route {
        case .appearance: return appearance.title
        case .media: return iPadLayout.isPad ? "\(padDensity) colonnes visées" : "\(phoneColumns) colonnes"
        case .subtitles: return nil
        case .storage: return thumbnailDiskSize > 0 ? ByteFormatter.format(thumbnailDiskSize) : nil
        case .security: return isLockConfigured ? "Code PIN actif" : "Désactivé"
        }
    }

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
                HStack(spacing: 10) {
                    ForEach(AppAppearance.allCases) { mode in
                        ThemePreviewCard(
                            mode: mode,
                            isSelected: appearance == mode
                        ) {
                            withAnimation(Motion.animation(Motion.snappy)) {
                                appearance = mode
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
                .listRowInsets(EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12))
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
        .contentMargins(.bottom, phoneBottomChromeHeight + 16, for: .scrollContent)
        .navigationTitle("Apparence")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var mediaForm: some View {
        Form {
            Section("Aperçu de la grille") {
                MiniGridPreview(columns: iPadLayout.isPad ? padDensity : phoneColumns)
                    .padding(.vertical, 4)
            }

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
        .contentMargins(.bottom, phoneBottomChromeHeight + 16, for: .scrollContent)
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
        .contentMargins(.bottom, phoneBottomChromeHeight + 16, for: .scrollContent)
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
        .contentMargins(.bottom, phoneBottomChromeHeight + 16, for: .scrollContent)
        .navigationTitle("Sécurité")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Visual Theme & Grid Preview Cards

private struct ThemePreviewCard: View {
    let mode: AppAppearance
    let isSelected: Bool
    let action: () -> Void

    @AppStorage("hapticFeedbackEnabled") private var hapticsEnabled = true

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                previewSwatch
                    .frame(height: 68)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(
                                isSelected ? OrvianTheme.accent : OrvianTheme.hairline,
                                lineWidth: isSelected ? 2.5 : 1
                            )
                    )

                HStack(spacing: 4) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isSelected ? OrvianTheme.accent : OrvianTheme.inkTertiary)
                    Text(mode.title)
                        .font(.caption.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? OrvianTheme.inkPrimary : OrvianTheme.inkSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(OrvianPressButtonStyle())
        .sensoryFeedback(.selection, trigger: isSelected) { _, selected in hapticsEnabled && selected }
        .accessibilityLabel("Apparence \(mode.title)")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    @ViewBuilder
    private var previewSwatch: some View {
        switch mode {
        case .light:
            lightHalf
        case .dark:
            darkHalf
        case .system:
            HStack(spacing: 0) {
                lightHalf
                darkHalf
            }
        }
    }

    private var lightHalf: some View {
        ZStack(alignment: .topLeading) {
            Color(red: 0.96, green: 0.97, blue: 0.99)
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 0.00, green: 0.40, blue: 1.0))
                    .frame(width: 18, height: 5)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.white)
                    .frame(height: 22)
                    .shadow(color: Color.black.opacity(0.06), radius: 2, y: 1)
            }
            .padding(8)
        }
    }

    private var darkHalf: some View {
        ZStack(alignment: .topLeading) {
            Color.black
            VStack(alignment: .leading, spacing: 5) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(Color(red: 0.26, green: 0.62, blue: 1.0))
                    .frame(width: 18, height: 5)
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color(red: 0.14, green: 0.15, blue: 0.18))
                    .frame(height: 22)
            }
            .padding(8)
        }
    }
}

private struct MiniGridPreview: View {
    let columns: Int

    var body: some View {
        let clamped = max(2, min(7, columns))
        let gridCols = Array(repeating: GridItem(.flexible(), spacing: 6), count: clamped)
        LazyVGrid(columns: gridCols, spacing: 6) {
            ForEach(0..<(clamped * 2), id: \.self) { index in
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(index % 3 == 0 ? OrvianTheme.accent.opacity(0.18) : OrvianTheme.recessedSurface)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .animation(Motion.snappy, value: clamped)
        .accessibilityHidden(true)
    }
}
