"""Source contracts for the iPad shell; runtime checks live in IPadNavigationTests."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


class IPadNavigationWiringChecks(unittest.TestCase):
    def source(self, name):
        path = ROOT / name
        self.assertTrue(path.is_file(), f"Missing implementation: {name}")
        return path.read_text(encoding="utf-8")

    def test_native_ipad_toolbar_fixture_runs_only_on_the_ipad_destination(self):
        tests = self.source("Tests/iOS/BrowserPresentationTests.swift")
        fixture = tests.split("func testCardTitleUsesNinetyFivePercentAndPadSummarySharesTopToolbar()", 1)[1]
        self.assertIn("XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad", fixture)
        self.assertLess(fixture.index("XCTSkipIf("), fixture.index("IPadTabView("))
        self.assertIn("XCTAssertEqual(frames.title.width, 228", fixture)
        self.assertIn("XCTAssertEqual(frames.header.midY, command.midY", fixture)
        self.assertIn("frames.commandView = view", fixture)
        self.assertIn("frames.headerView = view", fixture)
        self.assertIn("frames.areAttached(to: window)", fixture)
        self.assertIn("window.layoutIfNeeded()", fixture)
        self.assertIn("sample == previousSample", fixture)
        self.assertIn("Toolbar probe frames:", fixture)
        self.assertIn("XCTAssertGreaterThanOrEqual(frames.cards.minY, frames.header.maxY", fixture)
        self.assertNotIn("func commandFrame()", fixture)
        self.assertIn("host.rootView = AnyView(EmptyView())", fixture)
        workflow = self.source(".github/workflows/checks.yml")
        pad = workflow.split("- name: Verify native iPad details presentations", 1)[1]
        self.assertIn("platform=iOS Simulator,id=$IPAD_ID", pad)
        self.assertIn("-only-testing:OrvianTests/BrowserPresentationTests", pad)
        self.assertNotIn("-skip-testing:OrvianTests/BrowserPresentationTests", workflow)

    def test_ipad_summary_uses_the_native_command_row_not_a_second_title_row(self):
        header = self.source("Orvian/UI/FileBrowserHeader.swift")
        pad = header.split("if layout.isPad {", 1)[1].split("        } else {", 1)[0]
        self.assertIn("ToolbarItem(placement: .topBarLeading)", pad)
        self.assertNotIn("ToolbarItem(placement: .principal)", pad)

    def test_toolbar_fixture_samples_live_window_coordinates_not_layout_callback_snapshots(self):
        tests = self.source("Tests/iOS/BrowserPresentationTests.swift")
        probes = tests.split("struct WindowFrameProbe:", 1)[1].split(
            "func testActualGridDetailsActionInEachBrowserScope", 1)[0]
        self.assertIn("weak var commandView: UIView?", probes)
        self.assertIn("weak var headerView: UIView?", probes)
        self.assertIn("view.convert(view.bounds, to: window)", probes)
        self.assertNotIn("override func layoutSubviews", probes)
        self.assertNotIn("override func didMoveToWindow", probes)
        self.assertIn("testWindowFrameProbeFollowsAncestorMovementWithoutChildRelayout", probes)
        self.assertIn("toolbarRoot.frame.origin.y += 54", probes)
        self.assertIn("initial.midY + 54", probes)

    def test_ipad_uses_native_tabs_instead_of_the_phone_stack_overlay(self):
        main = self.source("Orvian/App/MainTabView.swift")
        self.assertIn("private var tabletBottomBarNavigation:", main)
        body = main[main.index("    var body:"):main.index(
            "    private var tabletBottomBarNavigation:")]
        self.assertIn("UIDevice.current.userInterfaceIdiom == .pad", body)
        self.assertIn("shellWidth >= 700", body)
        self.assertIn("onGeometryChange(for: CGFloat.self)", body)
        self.assertIn("tabletBottomBarNavigation", body)
        self.assertIn("tabContent(tab)", body)
        self.assertIn("bottomNavigationChrome(native: !iPadTabBarAtBottom)", main)
        self.assertIn("NativeBottomTabBar", main)
        self.assertIn("FloatingTabBar", main)
        self.assertNotIn("tabPane(", body)

    def test_native_container_declares_five_distinct_tabs_without_hidden_stacks(self):
        native = self.source("Orvian/App/IPadTabView.swift")
        self.assertIn("TabView(selection: $selection)", native)
        self.assertIn(".tabViewStyle(.tabBarOnly)", native)
        self.assertEqual(
            re.findall(r"value: AppTab\.(\w+)", native),
            ["settings", "tag", "home", "favorites", "profile"],
        )
        for forbidden in ["NavigationSplitView", "NavigationStack", "ZStack", ".opacity(", "tabPane("]:
            self.assertNotIn(forbidden, native)
        for tab in ["home", "favorites", "tag", "profile", "settings"]:
            self.assertEqual(native.count(f"content(.{tab})"), 1)
        for forbidden in ["Color(", ".tint(", "colorScheme", ".background("]:
            self.assertNotIn(forbidden, native)

    def test_phone_can_switch_bar_styles_and_keeps_reselection(self):
        main = self.source("Orvian/App/MainTabView.swift")
        body = main[main.index("    var body:"):main.index(
            "    private var tabletBottomBarNavigation:")]
        self.assertIn("PhoneTabView(", body)
        self.assertIn("selection: phoneSelection", body)
        self.assertIn("iPhoneFloatingTabBar", body)
        self.assertIn("floatingPhoneNavigation", body)
        self.assertNotIn("FloatingTabBar(", body)
        selection = main[main.index("    private var phoneSelection:"):main.index(
            "    private func prepareTab(")]
        self.assertIn("targetTab != shell.tab", selection)
        self.assertIn("shell.navState.reset(", selection)
        self.assertIn("scrollFavoritesToTop: favoritesReselectScrollToTop", selection)
        self.assertLess(
            selection.index("prepareTab(targetTab)"),
            selection.index("shell.tab = targetTab"),
        )
        # La coque iPad à barre basse garde la rétention manuelle.
        self.assertIn(
            "target == shell.tab || (target.isKeptAlive && shell.visitedTabs.contains(target))",
            main,
        )

    def test_presentations_and_profile_prefetch_keep_their_shared_owners(self):
        main = self.source("Orvian/App/MainTabView.swift")
        self.assertIn("private var tabletBottomBarNavigation:", main)
        body = main[main.index("    var body:"):main.index(
            "    private var tabletBottomBarNavigation:")]
        # Trois présentations plein écran : pager média, éditeur de texte et
        # aperçu de document (QuickLook).
        self.assertEqual(body.count(".fullScreenCover("), 3)
        self.assertEqual(body.count(".sheet("), 1)
        self.assertIn(".tint(.accentColor)", body)
        self.assertIn("shell.markVisited(targetTab)", main)
        self.assertIn("RecentUploadsLoader.shared.prefetch(driveId: drive.id)", main)
        self.assertEqual(main.count(".safeAreaInset(edge: .bottom, spacing: 0)"), 1)

    def test_ipad_bottom_bar_is_optional_and_does_not_replace_native_tab_state(self):
        main = self.source("Orvian/App/MainTabView.swift")
        settings = self.source("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn('@AppStorage("iPadTabBarAtBottom") private var iPadTabBarAtBottom = false', main)
        self.assertIn('@AppStorage("iPadTabBarAtBottom")', settings)
        self.assertIn('bottomNavigationChrome(native: !iPadTabBarAtBottom)', main)
        self.assertIn("NativeBottomTabBar", main)
        self.assertIn('.environment(\\.iPadLayout, IPadLayout(isPad: true', main)
        self.assertIn('Picker("Barre de navigation", selection: $iPadTabBarAtBottom)', settings)
        self.assertIn('Text("Native").tag(false)', settings)
        self.assertIn('Text("Flottante en verre").tag(true)', settings)
        self.assertIn('if iPadLayout.isPad', settings)

    def test_tag_details_and_settings_use_owned_navigation_state(self):
        tags = self.source("Orvian/Features/Tag/TagsView.swift")
        self.assertIn("NavigationStack(path: $padNavigation.folders)", tags)
        self.assertIn(".id(category.id)", tags)
        self.assertIn("List(selection: categorySelection)", tags)
        self.assertIn("padNavigation.select($0)", tags)
        self.assertNotIn("preferredCompactColumn", tags)
        settings = self.source("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn("List(selection: $selectedSpace)", settings)
        self.assertIn("NavigationStack(path: $path)", settings)
        self.assertNotIn("stackPath", settings)
        state = self.source("Orvian/App/TabNavigationState.swift")
        self.assertIn("var settingsSelection: SettingsRoute? = .appearance", state)
        self.assertIn("var iPadTags = IPadTagNavigation()", state)

    def test_sidebar_content_respects_the_status_bar_safe_area(self):
        for name in ["Tag/TagsView", "Settings/SettingsView"]:
            with self.subTest(view=name):
                source = self.source(f"Orvian/Features/{name}.swift")
                self.assertNotIn(".ignoresSafeArea(.container, edges: .top)", source)

    def test_sidebar_header_has_readable_title_and_toolbar_sized_controls(self):
        header = self.source("Orvian/UI/PadSidebarHeader.swift")
        tags = self.source("Orvian/Features/Tag/TagsView.swift")
        self.assertIn(".font(.title2.weight(.semibold))", header)
        self.assertIn(".frame(width: 44, height: 44)", header)
        self.assertIn(".buttonStyle(.plain)", header)
        self.assertIn(".font(.body)", header)
        self.assertNotIn(".buttonStyle(.glass)", header)
        menu = tags[tags.index("PadSidebarHeader("):tags.index("if categories.isEmpty", tags.index("PadSidebarHeader("))]
        self.assertIn(".frame(width: 44, height: 44)", menu)

    def test_bar_order_matches_native_tabs_and_retains_accessible_text(self):
        bar = self.source("Orvian/UI/FloatingTabBar.swift")
        # L'ordre protégé reste Réglages — Tags — Accueil — Favoris — Profil
        # sur les deux plateformes ; la barre lit une seule liste groupée et
        # n'a plus besoin de distinguer iPad et iPhone pour l'ordre.
        self.assertIn("[.settings, .tag, .home, .favorites, .profile]", bar)
        self.assertIn("ForEach(AppTab.presentationOrder)", bar)
        self.assertNotIn("dynamicTypeSize < .accessibility1", bar)
        self.assertIn("if dynamicTypeSize.isAccessibilitySize {", bar)

    def test_profile_preserves_phone_preview_without_an_extra_pad_fetch(self):
        profile = self.source("Orvian/Features/Profile/ProfileView.swift")
        self.assertIn("ForEach(recentUploads.prefix(3))", profile)
        self.assertIn("recentUploads.prefix(iPadLayout.recentPreviewLimit)", profile)
        pad = profile[profile.index("    private var padOverview:"):profile.index("    private var recentUploadsSection:")]
        self.assertNotIn("await ", pad)
        self.assertNotIn("service.page", pad)
        self.assertIn("AnyLayout", pad)

    def test_ipad_shell_isolates_phone_bottom_chrome_and_uses_live_shell_width(self):
        main = self.source("Orvian/App/MainTabView.swift")
        self.assertIn("tabs(bottomChromeHeight: 0)", main)
        self.assertIn("tabs(bottomChromeHeight: phoneBottomChromeHeight)", main)
        self.assertIn("IPadLayout(isPad: true, width: shellWidth", main)
        self.assertNotIn("iPadWidth", main)

    def test_settings_density_copy_matches_ipad_and_iphone_scales(self):
        settings = self.source("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn('return "Densité \\(fileGridColumns - 1) / 6"', settings)
        self.assertIn('"2 ou 3 colonnes. Le nombre de colonnes est limité pour conserver des cartes lisibles."', settings)

    def test_ipad_navigation_bars_are_scaled_by_1_3x(self):
        main = self.source("Orvian/App/MainTabView.swift")
        self.assertIn(".frame(height: 64)", main)
        native = self.source("Orvian/UI/NativeBottomTabBar.swift")
        self.assertIn("UIFont.systemFont(ofSize: 13, weight: .medium)", native)
        self.assertIn("CGSize(width: 31, height: 31)", native)
        floating = self.source("Orvian/UI/FloatingTabBar.swift")
        self.assertIn("private var padScale: CGFloat { iPadLayout.isPad ? 1.3 : 1 }", floating)
        self.assertIn("DS.maxTabBarWidth * padScale", floating)

    def test_animation_and_performance_regressions_stay_fixed(self):
        pager = self.source("Orvian/Features/Viewer/MediaPagerView.swift")
        self.assertIn("if wasActive && !isNowActive {", pager)
        self.assertIn(".frame(maxWidth: screenSize.width, maxHeight: screenSize.height)", pager)
        chrome = self.source("Orvian/UI/MediaChrome.swift")
        self.assertIn(".symbolEffectsRemoved(reduceMotion)", chrome)
        card = self.source("Orvian/Features/Shared/FileCardView.swift")
        self.assertIn("lastCustomActionTitles", card)
        self.assertIn(".symbolEffectsRemoved(reduceMotion)", card)
        grid = self.source("Orvian/Features/Shared/FileGridView.swift")
        self.assertIn("if abs(containerWidth - size.width) > 0.5", grid)
        recent = self.source("Orvian/Features/Profile/RecentFilesView.swift")
        self.assertIn("private let path: Binding<NavigationPath>?", recent)


if __name__ == "__main__":
    unittest.main()
