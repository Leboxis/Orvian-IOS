"""Contract tests for the 5 tab symbols across iPhone, iPad and floating bars.

The tab bars used to draw PNG-rendered Tabler assets while every other control
in the app used SF Symbols. The contract now pins a single icon family so the
tab shell and the toolbars above it cannot drift apart again.
"""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]

EXPECTED_SYMBOLS = {
    "settings": ("slider.horizontal.3", "slider.horizontal.3"),
    "tag": ("tag", "tag.fill"),
    "home": ("house", "house.fill"),
    "favorites": ("star", "star.fill"),
    "profile": ("person.crop.circle", "person.crop.circle.fill"),
}


class TabBarSymbolTests(unittest.TestCase):
    def setUp(self):
        self.bar = (ROOT / "Orvian/UI/FloatingTabBar.swift").read_text(encoding="utf-8")

    def test_app_tab_declares_outline_and_filled_symbols(self):
        for tab, (outline, filled) in EXPECTED_SYMBOLS.items():
            switch = re.search(
                rf"case \.{tab}: return \"({re.escape(outline)}|{re.escape(filled)})\"",
                self.bar,
            )
            self.assertIsNotNone(switch, f"Missing symbol for {tab}")

        self.assertIn("func symbolName(selected: Bool) -> String", self.bar)
        self.assertIn("selected ? symbolFilled : symbol", self.bar)

    def test_floating_bar_reinforces_the_active_tab_with_a_filled_glyph(self):
        self.assertIn("Image(systemName: isSelected ? tab.symbolFilled : tab.symbol)", self.bar)
        self.assertIn("isSelected ? Color.primary : Color.secondary", self.bar)

    def test_all_tab_shells_use_system_symbols(self):
        self.assertFalse((ROOT / "Orvian/UI/ExpandableTabBar").exists())
        self.assertFalse((ROOT / "Orvian/Assets.xcassets/TablerIcons").exists())

        for path in ["Orvian/App/PhoneTabView.swift", "Orvian/App/IPadTabView.swift"]:
            source = (ROOT / path).read_text(encoding="utf-8")
            self.assertNotIn("image: AppTab.", source)
            for tab in EXPECTED_SYMBOLS:
                self.assertIn(f"systemImage: AppTab.{tab}.symbol", source)

    def test_no_tabler_asset_survives_in_sources(self):
        for path in (ROOT / "Orvian").rglob("*.swift"):
            source = path.read_text(encoding="utf-8").lower()
            self.assertNotIn("tabler-", source, str(path))
            self.assertNotIn("tablericons", source, str(path))

    def test_checks_workflow_runs_tab_bar_icons_tests(self):
        checks = (ROOT / ".github/workflows/checks.yml").read_text(encoding="utf-8")
        self.assertIn("test_tab_bar_icons.py", checks)


if __name__ == "__main__":
    unittest.main()
