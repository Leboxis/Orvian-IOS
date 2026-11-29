"""Contract and asset tests for the Expandable Liquid Glass bottom tab bar."""
from pathlib import Path
import json
import unittest

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "Orvian/Assets.xcassets/TablerIcons"

REQUIRED_ASSETS = [
    "tabler-settings",
    "tabler-settings-filled",
    "tabler-tags",
    "tabler-tags-filled",
    "tabler-home",
    "tabler-home-filled",
    "tabler-bookmarks",
    "tabler-bookmarks-filled",
    "tabler-user-circle",
]


class TablerAssetsContractTests(unittest.TestCase):
    def test_all_required_tabler_vector_imagesets_exist(self):
        for name in REQUIRED_ASSETS:
            imageset = ASSETS / f"{name}.imageset"
            contents_path = imageset / "Contents.json"
            svg_path = imageset / f"{name}.svg"
            self.assertTrue(contents_path.is_file(), f"Missing {contents_path}")
            self.assertTrue(svg_path.is_file(), f"Missing {svg_path}")
            meta = json.loads(contents_path.read_text(encoding="utf-8"))
            self.assertEqual(
                meta["properties"]["template-rendering-intent"], "template"
            )
            self.assertTrue(meta["properties"]["preserves-vector-representation"])
            self.assertEqual(meta["images"][0]["filename"], f"{name}.svg")
            svg = svg_path.read_text(encoding="utf-8")
            self.assertIn('viewBox="0 0 24 24"', svg)
            self.assertNotIn("currentColor", svg)


class ExpandableModelContractTests(unittest.TestCase):
    def test_pure_model_exists_without_swiftui_dependency(self):
        model_path = ROOT / "Orvian/UI/ExpandableTabBar/ExpandableTabBarModel.swift"
        self.assertTrue(model_path.is_file(), f"Missing {model_path}")
        source = model_path.read_text(encoding="utf-8")
        self.assertNotIn("import SwiftUI", source)
        for symbol in [
            "enum ExpandableTabBarMode",
            "enum PresenceStatus",
            "struct ExpandableTabBarState",
            "enum ExpandableTabBarAction",
            "struct ExpandableBarLayout",
            "struct GooGeometry",
            "enum ExpandableTabBarMath",
        ]:
            self.assertIn(symbol, source)


class ExpandableTabBarViewsContractTests(unittest.TestCase):
    def test_tokens_map_five_protected_tabs_to_tabler_assets(self):
        tokens_path = ROOT / "Orvian/UI/ExpandableTabBar/ExpandableTabBarTokens.swift"
        self.assertTrue(tokens_path.is_file(), f"Missing {tokens_path}")
        source = tokens_path.read_text(encoding="utf-8")
        for asset in [
            "tabler-settings",
            "tabler-settings-filled",
            "tabler-tags",
            "tabler-tags-filled",
            "tabler-home",
            "tabler-home-filled",
            "tabler-bookmarks",
            "tabler-bookmarks-filled",
            "tabler-user-circle",
        ]:
            self.assertIn(f'"{asset}"', source)

    def test_status_goo_and_menu_use_canvas_alpha_threshold_and_motion_gate(self):
        goo_path = ROOT / "Orvian/UI/ExpandableTabBar/StatusGooCanvas.swift"
        self.assertTrue(goo_path.is_file(), f"Missing {goo_path}")
        source = goo_path.read_text(encoding="utf-8")
        self.assertIn("Canvas", source)
        self.assertIn(".alphaThreshold(min: 0.5", source)
        self.assertIn(".blur(radius:", source)
        self.assertIn("reduceTransparency", source)
        self.assertIn("DragGesture", source)
        self.assertIn("ExpandableTabBarMath.resolveMenuIndex", source)
        self.assertIn("ForEach(PresenceStatus.allCases)", source)

        tokens_source = (ROOT / "Orvian/UI/ExpandableTabBar/ExpandableTabBarTokens.swift").read_text(encoding="utf-8")
        for label in ['"Online"', '"Idle"', '"Do Not Disturb"', '"Invisible"']:
            self.assertIn(label, tokens_source)


class ExpandableSegmentsAndHostContractTests(unittest.TestCase):
    def test_segments_render_tabler_icons_and_reference_cards(self):
        seg_path = ROOT / "Orvian/UI/ExpandableTabBar/TabSegments.swift"
        self.assertTrue(seg_path.is_file(), f"Missing {seg_path}")
        source = seg_path.read_text(encoding="utf-8")
        for symbol in [
            "struct NavigationSegment",
            "struct AccessoryGlass",
            "struct WorkspaceSegment",
            "struct ProfileSegment",
            "tablerAssetName(",
            "showsTitle",
            "ExpandableBarTokens.workspaceName",
            "ExpandableBarTokens.workspaceCaption",
            "ExpandableBarTokens.profileName",
        ]:
            self.assertIn(symbol, source)

    def test_floating_tab_bar_hosts_expandable_bar_with_overlay_menu_and_backdrop(self):
        bar = (ROOT / "Orvian/UI/FloatingTabBar.swift").read_text(encoding="utf-8")
        for symbol in [
            "ExpandableTabBarState",
            "layout.showsTabLabels",
            "NavigationSegment(",
            "AccessoryGlass(",
            "WorkspaceSegment(",
            "ProfileSegment(",
            "StatusMenuPanel(",
            "ForEach(AppTab.presentationOrder)",
            ".overlay(alignment: .bottomTrailing)",
            "height: ExpandableBarTokens.barHeight",
        ]:
            self.assertIn(symbol, bar)

    def test_iphone_floating_tab_bar_defaults_to_true(self):
        for path in [
            "Orvian/App/MainTabView.swift",
            "Orvian/Features/Settings/SettingsView.swift",
        ]:
            source = (ROOT / path).read_text(encoding="utf-8")
            self.assertIn(
                '@AppStorage("iPhoneFloatingTabBar") private var iPhoneFloatingTabBar = true',
                source,
                f"Expected iPhoneFloatingTabBar to default to true in {path}",
            )


class ExpandableReviewFixesContractTests(unittest.TestCase):
    def test_status_goo_renders_behind_bar_while_menu_panel_overlays_above(self):
        goo = (ROOT / "Orvian/UI/ExpandableTabBar/StatusGooCanvas.swift").read_text(encoding="utf-8")
        bar = (ROOT / "Orvian/UI/FloatingTabBar.swift").read_text(encoding="utf-8")
        self.assertIn("struct StatusGooLayer", goo)
        self.assertIn("struct StatusMenuPanel", goo)
        self.assertIn("StatusGooLayer(", bar)
        self.assertIn("StatusMenuPanel(", bar)
        self.assertIn(".background(alignment: .bottomTrailing)", bar)
        self.assertIn(".overlay(alignment: .bottomTrailing)", bar)

    def test_presence_glyph_clips_idle_crescent_to_circle(self):
        presence = (ROOT / "Orvian/UI/ExpandableTabBar/PresenceViews.swift").read_text(encoding="utf-8")
        glyph_block = presence.split("struct PresenceGlyph:", 1)[1].split("struct PresenceDot:", 1)[0]
        self.assertIn(".clipShape(Circle())", glyph_block)

    def test_profile_segment_does_not_clip_presence_dot_when_collapsed(self):
        seg = (ROOT / "Orvian/UI/ExpandableTabBar/TabSegments.swift").read_text(encoding="utf-8")
        profile_block = seg.split("struct ProfileSegment:", 1)[1]
        self.assertNotIn(".clipShape(Capsule())\n        .modifier(TabGlassSurface(", profile_block)
        self.assertIn("ConditionalCapsuleClip(isClipped: !isCollapsed)", profile_block)

    def test_tab_strip_avoids_double_horizontal_padding(self):
        bar = (ROOT / "Orvian/UI/FloatingTabBar.swift").read_text(encoding="utf-8")
        strip_block = bar.split("private func tabStrip(", 1)[1].split("private func selectionBubble(", 1)[0]
        self.assertNotIn(".padding(.horizontal, ExpandableBarTokens.tabStripInset)", strip_block)

    def test_status_menu_suppresses_row_tap_after_drag(self):
        goo = (ROOT / "Orvian/UI/ExpandableTabBar/StatusGooCanvas.swift").read_text(encoding="utf-8")
        self.assertIn("lastDragAt", goo)
        self.assertIn("isDragging", goo)

    def test_accessibility_labels_and_value_on_segments(self):
        seg = (ROOT / "Orvian/UI/ExpandableTabBar/TabSegments.swift").read_text(encoding="utf-8")
        acc_block = seg.split("struct AccessoryGlass:", 1)[1].split("struct WorkspaceSegment:", 1)[0]
        self.assertIn(".accessibilityLabel(", acc_block)
        profile_block = seg.split("struct ProfileSegment:", 1)[1]
        self.assertIn(".accessibilityValue(presence.title)", profile_block)
        bar = (ROOT / "Orvian/UI/FloatingTabBar.swift").read_text(encoding="utf-8")
        self.assertIn(".accessibilityAction(.escape)", bar)

    def test_checks_workflow_runs_expandable_tab_bar_tests(self):
        checks = (ROOT / ".github/workflows/checks.yml").read_text(encoding="utf-8")
        self.assertIn("test_expandable_tab_bar.py", checks)


if __name__ == "__main__":
    unittest.main()
