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


if __name__ == "__main__":
    unittest.main()
