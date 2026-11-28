"""Contracts for the iPad-only T1 (Tags) and R1 (Settings) redesign."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


def source(path):
    return (ROOT / path).read_text(encoding="utf-8")


class IPadTagsAndSettingsRedesignTests(unittest.TestCase):
    def test_tags_ipad_uses_t1_floating_split_segmented_cross_and_clean_rows(self):
        tags = source("Orvian/Features/Tag/TagsView.swift")
        self.assertIn("private struct PadTagSidebarRow: View", tags)
        self.assertIn("PadTagSidebarRow(", tags)
        self.assertIn('Text("Explorer").tag(false)', tags)
        self.assertIn('Text("Croiser").tag(true)', tags)
        self.assertIn(".pickerStyle(.segmented)", tags)
        self.assertIn("RoundedRectangle(cornerRadius: 22, style: .continuous)", tags)
        # Phone UI remains untouched.
        self.assertIn("private var phoneCatalogue: some View", tags)
        self.assertIn("private var phoneCatalogueHeader: some View", tags)

    def test_settings_ipad_uses_r1_floating_sidebar_search_and_segmented_theme(self):
        settings = source("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn('@State private var padSearchQuery = ""', settings)
        self.assertIn("private func matchesPadSearch(_ route: SettingsRoute) -> Bool", settings)
        self.assertIn('Text("Aucun réglage trouvé")', settings)
        self.assertIn("RoundedRectangle(cornerRadius: 22, style: .continuous)", settings)
        self.assertIn("iPadLayout.isPad ? Color.white : tint", settings)
        self.assertIn(".pickerStyle(.segmented)", settings)
        self.assertIn(".listStyle(.insetGrouped)", settings)
        # Phone navigation remains untouched.
        self.assertIn("private var phoneNavigation: some View", settings)


if __name__ == "__main__":
    unittest.main()
