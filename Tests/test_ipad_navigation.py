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

    def test_ipad_uses_native_tab_view_and_adapts_layout_to_width(self):
        main = self.source("Orvian/App/MainTabView.swift")
        ipad = self.source("Orvian/App/IPadTabView.swift")
        self.assertIn("UIDevice.current.userInterfaceIdiom == .pad", main)
        self.assertIn("shellWidth >= 700", main)
        self.assertIn("onGeometryChange(for: CGFloat.self)", main)
        self.assertIn("IPadTabView(", main)
        self.assertIn("tabContent(tab)", main)
        self.assertIn(".environment(\\.iPadLayout, IPadLayout(", main)
        self.assertIn(".environment(\\.iPadLayout, IPadLayout(isPad: true", ipad)
        self.assertIn(".tabViewStyle(.tabBarOnly)", ipad)
        self.assertNotIn("FloatingTabBar(", main)
        self.assertNotIn("tabPane(", main)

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

    def test_native_tabs_keep_reselection_and_profile_prefetch(self):
        main = self.source("Orvian/App/MainTabView.swift")
        self.assertIn("PhoneTabView(", main)
        self.assertIn("selection: tabSelection", main)
        selection = main[main.index("    private var tabSelection:"):main.index(
            "    private func prepareTab(")]
        self.assertIn("targetTab != shell.tab", selection)
        self.assertIn("shell.navState.reset(", selection)
        self.assertIn("scrollFavoritesToTop: favoritesReselectScrollToTop", selection)
        self.assertLess(
            selection.index("prepareTab(targetTab)"),
            selection.index("shell.tab = targetTab"),
        )
        self.assertIn("shell.markVisited(targetTab)", main)
        self.assertIn("RecentUploadsLoader.shared.prefetch(driveId: drive.id)", main)

    def test_presentations_keep_their_shared_owners(self):
        main = self.source("Orvian/App/MainTabView.swift")
        body = main[main.index("    var body:"):main.index(
            "    private var tabSelection:")]
        # Trois présentations plein écran : pager média, éditeur de texte et
        # aperçu de document (QuickLook).
        self.assertEqual(body.count(".fullScreenCover("), 3)
        self.assertEqual(body.count(".sheet("), 1)
        self.assertIn(".tint(.accentColor)", body)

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

    def test_app_tab_keeps_protected_presentation_order(self):
        bar = self.source("Orvian/UI/FloatingTabBar.swift")
        self.assertIn("[.settings, .tag, .home, .favorites, .profile]", bar)

    def test_profile_preserves_phone_preview_without_an_extra_pad_fetch(self):
        profile = self.source("Orvian/Features/Profile/ProfileView.swift")
        self.assertIn("ForEach(recentUploads.prefix(3))", profile)
        self.assertIn("recentUploads.prefix(iPadLayout.recentPreviewLimit)", profile)
        pad = profile[profile.index("    private var padOverview:"):profile.index("    private var recentUploadsSection:")]
        self.assertNotIn("await ", pad)
        self.assertNotIn("service.page", pad)
        self.assertIn("AnyLayout", pad)


if __name__ == "__main__":
    unittest.main()
