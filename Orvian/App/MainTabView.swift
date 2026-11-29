import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

extension EnvironmentValues {
    @Entry var phoneBottomChromeHeight: CGFloat = 0
}

struct MainTabView: View {
    let drive: Drive
    let session: SessionStore
    @Bindable var shell: MainTabShellState

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var mediaZoomNamespace

    @State private var paneWidth: CGFloat = 0
    @State private var phoneChromeHeight: CGFloat = 86
    @State private var showUploadSheet = false
    @State private var uploadManager = UploadManager.shared
    @State private var downloadService = FileDownloadService.shared

    private var isPadIdiom: Bool {
        #if canImport(UIKit)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        horizontalSizeClass == .regular
        #endif
    }

    private var computedLayout: IPadLayout {
        IPadLayout(
            isPad: isPadIdiom,
            width: paneWidth,
            largeText: dynamicTypeSize.isAccessibilitySize
        )
    }

    private var tabSelectionBinding: Binding<AppTab> {
        Binding(
            get: { shell.tab },
            set: { newTab in
                if newTab == shell.tab {
                    handleReselect(newTab)
                } else {
                    if newTab == .profile {
                        RecentUploadsLoader.shared.prefetch(driveId: drive.id)
                    }
                    shell.markVisited(newTab)
                    shell.tab = newTab
                }
            }
        )
    }

    var body: some View {
        Group {
            if isPadIdiom {
                iPadShell
            } else {
                iPhoneShell
            }
        }
        .background(OrvianTheme.canvas)
        .onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { newWidth in
            if abs(newWidth - paneWidth) > 0.5 {
                paneWidth = newWidth
            }
        }
        .environment(\.iPadLayout, computedLayout)
        .environment(\.mediaZoomNamespace, mediaZoomNamespace)
        .environment(\.phoneBottomChromeHeight, isPadIdiom ? 0 : phoneChromeHeight)
        .overlay(alignment: .top) {
            downloadStatusOverlay
        }
        .overlay(alignment: .bottomTrailing) {
            if uploadManager.isPillVisible {
                UploadProgressPill(manager: uploadManager) {
                    showUploadSheet = true
                }
                .padding(.trailing, OrvianSpacing.md)
                .padding(.bottom, isPadIdiom ? OrvianSpacing.lg : phoneChromeHeight + OrvianSpacing.xs)
                .transition(reduceMotion ? .identity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
        .fullScreenCover(item: $shell.router.mediaContext) { context in
            let pager = MediaPagerView(context: context, router: shell.router)
            if !reduceMotion, context.files.indices.contains(context.startIndex) {
                pager.navigationTransition(
                    .zoom(sourceID: context.files[context.startIndex].id, in: mediaZoomNamespace)
                )
            } else {
                pager
            }
        }
        .sheet(item: $shell.router.textFile) { file in
            TextFileViewer(driveId: drive.id, file: file)
        }
        .sheet(item: $shell.router.documentPreview) { file in
            DocumentPreviewView(driveId: drive.id, file: file)
        }
        .sheet(isPresented: $showUploadSheet) {
            UploadProgressSheet(manager: uploadManager)
        }
        .alert(
            "Téléchargement impossible",
            isPresented: Binding(
                get: { downloadService.errorMessage != nil },
                set: { if !$0 { downloadService.errorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) {
                downloadService.errorMessage = nil
            }
        } message: {
            Text(downloadService.errorMessage ?? "")
        }
    }

    // MARK: - iPadOS Shell

    private var iPadShell: some View {
        IPadTabView(selection: tabSelectionBinding, drive: drive) { tab in
            tabContent(for: tab)
                .environment(\.isActiveTab, shell.tab == tab)
        }
    }

    // MARK: - iPhone Edge-to-Edge Floating Glass Shell

    private var iPhoneShell: some View {
        ZStack(alignment: .bottom) {
            ZStack {
                ForEach(AppTab.presentationOrder) { tab in
                    if shouldMountOnPhone(tab) {
                        let isSelected = shell.tab == tab
                        tabContent(for: tab)
                            .environment(\.isActiveTab, isSelected)
                            .opacity(isSelected ? 1 : 0)
                            .allowsHitTesting(isSelected)
                            .accessibilityHidden(!isSelected)
                            .zIndex(isSelected ? 1 : 0)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            FloatingTabBar(selection: tabSelectionBinding, onReselect: handleReselect)
                .onGeometryChange(for: CGFloat.self) { proxy in
                    proxy.size.height
                } action: { height in
                    if abs(height - phoneChromeHeight) > 0.5 {
                        phoneChromeHeight = height
                    }
                }
                .zIndex(10)
        }
    }

    private func shouldMountOnPhone(_ tab: AppTab) -> Bool {
        if tab.isKeptAlive {
            return shell.visitedTabs.contains(tab)
        }
        return shell.tab == tab
    }

    // MARK: - Tab Destinations

    @ViewBuilder
    private func tabContent(for tab: AppTab) -> some View {
        switch tab {
        case .settings:
            SettingsView(session: session, navState: shell.navState, drive: drive)
        case .tag:
            TagsView(drive: drive, router: shell.router, navState: shell.navState)
        case .home:
            HomeTab(drive: drive, router: shell.router, navState: shell.navState)
        case .favorites:
            FavoritesView(drive: drive, router: shell.router, navState: shell.navState)
        case .profile:
            ProfileView(drive: drive, session: session, router: shell.router, navState: shell.navState)
        }
    }

    private func handleReselect(_ tab: AppTab) {
        if tab == .profile {
            RecentUploadsLoader.shared.prefetch(driveId: drive.id)
        }
        let scrollFavorites = UserDefaults.standard.object(forKey: "favoritesReselectScrollToTop") as? Bool ?? true
        withAnimation(Motion.animation(Motion.smooth)) {
            shell.navState.reset(tab: tab, scrollFavoritesToTop: scrollFavorites)
        }
    }

    // MARK: - Download Status Banner

    @ViewBuilder
    private var downloadStatusOverlay: some View {
        if downloadService.isDownloading {
            HStack(spacing: 12) {
                ProgressView(value: downloadService.progress)
                    .progressViewStyle(.circular)
                    .controlSize(.small)
                    .tint(OrvianTheme.accent)
                VStack(alignment: .leading, spacing: 1) {
                    Text(downloadService.downloadingFileName ?? "Préparation du fichier…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(OrvianTheme.inkPrimary)
                        .lineLimit(1)
                    Text("\(Int((downloadService.progress * 100).rounded())) %")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(OrvianTheme.inkSecondary)
                        .contentTransition(.numericText())
                }
                Spacer(minLength: 4)
                Button("Annuler") {
                    downloadService.cancelDownload()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.red)
                .frame(minHeight: 36)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .orvianGlass(in: Capsule())
            .padding(.horizontal, OrvianSpacing.md)
            .padding(.top, OrvianSpacing.xs)
            .transition(reduceMotion ? .identity : .move(edge: .top).combined(with: .opacity))
        }
    }
}
