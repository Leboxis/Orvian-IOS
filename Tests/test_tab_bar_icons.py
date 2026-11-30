"""Contract tests for the 5 Tabler icons across iPhone and iPad tab bars."""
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
    "tabler-star",
    "tabler-star-filled",
    "tabler-user-circle",
]


class TabBarTablerIconsTests(unittest.TestCase):
    def test_required_tabler_svg_imagesets_exist(self):
        for name in REQUIRED_ASSETS:
            imageset = ASSETS / f"{name}.imageset"
            contents_path = imageset / "Contents.json"
            svg_path = imageset / f"{name}.svg"
            self.assertTrue(contents_path.is_file(), f"Missing {contents_path}")
            self.assertTrue(svg_path.is_file(), f"Missing {svg_path}")
            meta = json.loads(contents_path.read_text(encoding="utf-8"))
            self.assertEqual(meta["properties"]["template-rendering-intent"], "template")
            self.assertTrue(meta["properties"]["preserves-vector-representation"])
            self.assertEqual(meta["images"][0]["filename"], f"{name}.svg")
            svg = svg_path.read_text(encoding="utf-8")
            self.assertIn('viewBox="0 0 24 24"', svg)
            self.assertNotIn("currentColor", svg)

    def test_all_tab_shells_use_tabler_icons_and_no_expandable_bar(self):
        self.assertFalse((ROOT / "Orvian/UI/ExpandableTabBar").exists())

        bar = (ROOT / "Orvian/UI/FloatingTabBar.swift").read_text(encoding="utf-8")
        for asset in REQUIRED_ASSETS:
            self.assertIn(f'"{asset}"', bar)
        self.assertIn("tablerAssetName(selected: isSelected)", bar)

        for path in ["Orvian/App/PhoneTabView.swift", "Orvian/App/IPadTabView.swift"]:
            source = (ROOT / path).read_text(encoding="utf-8")
            self.assertNotIn("systemImage: AppTab.", source)
            for tab in ["settings", "tag", "home", "favorites", "profile"]:
                self.assertIn(f"image: AppTab.{tab}.tablerAssetName(selected: false)", source)

        native_bottom = (ROOT / "Orvian/UI/NativeBottomTabBar.swift").read_text(encoding="utf-8")
        self.assertIn("UIImage(named: tab.tablerAssetName(selected: false))", native_bottom)
        self.assertIn("UIImage(named: tab.tablerAssetName(selected: true))", native_bottom)
        self.assertEqual(native_bottom.count("bar.tintColor = UIColor(Color.accentColor)"), 2)

    def test_checks_workflow_runs_tab_bar_icons_tests(self):
        checks = (ROOT / ".github/workflows/checks.yml").read_text(encoding="utf-8")
        self.assertIn("test_tab_bar_icons.py", checks)


if __name__ == "__main__":
    unittest.main()
