"""Source contracts for the opt-in Cloud (C1) alternative interface."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class CloudInterfaceTests(unittest.TestCase):
    def test_interface_style_and_protected_tab_order(self):
        source = read("Orvian/UI/InterfaceStyle.swift")
        self.assertIn('static let storageKey = "appInterfaceStyle"', source)
        self.assertIn("case standard", source)
        self.assertIn("case cloud", source)
        self.assertIn("ForEach(AppTab.presentationOrder)", source)
        self.assertIn("CloudPalette", source)
        self.assertIn("Capsule()", source)
        self.assertIn("Motion.animation(", source)

    def test_settings_exposes_live_cloud_switch(self):
        settings = read("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn("CloudInterfaceBannerCard(isCloud: cloudInterfaceBinding)", settings)
        self.assertIn('Picker("Style d\'interface", selection: $interfaceStyle)', settings)
        self.assertIn("ForEach(AppInterfaceStyle.allCases)", settings)

    def test_root_and_shell_wire_cloud_style(self):
        root = read("Orvian/App/RootView.swift")
        self.assertIn(".environment(\\.interfaceStyle, interfaceStyle)", root)
        main = read("Orvian/App/MainTabView.swift")
        self.assertIn("interfaceStyle.isCloud || iPhoneFloatingTabBar", main)
        self.assertIn("CloudBottomTabBar(", main)
        self.assertIn(".tint(CloudPalette.accentColor(for: interfaceStyle))", main)

    def test_browsers_use_rounded_search_and_three_columns_in_cloud_mode(self):
        directory = read("Orvian/Features/Home/DirectoryView.swift")
        favorites = read("Orvian/Features/Favorites/FavoritesView.swift")
        grid = read("Orvian/Features/Shared/FileGridView.swift")
        tags = read("Orvian/Features/Tag/TagsView.swift")
        self.assertIn(".cloudSearchPill(focused: focused)", directory)
        self.assertIn(".cloudSearchPill(focused: focused)", favorites)
        self.assertIn(".cloudSearchPill(focused: tagSearchFocused)", tags)
        self.assertIn(".cloudCircularFAB(isBusy: addBusy)", directory)
        self.assertIn("if interfaceStyle.isCloud { FilePresentationToggle() }", directory)
        self.assertIn("if interfaceStyle.isCloud { FilePresentationToggle() }", favorites)
        self.assertIn("if interfaceStyle.isCloud && !iPadLayout.isPad { return 3 }", grid)
        self.assertIn("guard iPadLayout.isPad || interfaceStyle.isCloud else { return .grid }", grid)

    def test_cloud_user_copy_stays_neutral(self):
        expressions = [r'\b(?:Text|Label|Link|SecureField)\("([^"\n]*)"',
                       r'\bmessage:\s*"([^"\n]*)"']
        files = [
            "Orvian/UI/InterfaceStyle.swift",
            "Orvian/UI/FileBrowserHeader.swift",
            "Orvian/UI/MediaChrome.swift",
            "Orvian/App/RootView.swift",
            "Orvian/App/MainTabView.swift",
            "Orvian/Features/Settings/SettingsView.swift",
            "Orvian/Features/Home/DirectoryView.swift",
            "Orvian/Features/Favorites/FavoritesView.swift",
            "Orvian/Features/Shared/FileGridView.swift",
            "Orvian/Features/Shared/FileCardView.swift",
            "Orvian/Features/Shared/FilePresentationToggle.swift",
            "Orvian/Features/Shared/AddMenuButton.swift",
            "Orvian/Features/Shared/FilterMenu.swift",
            "Orvian/Features/Shared/FileDetailSheet.swift",
            "Orvian/Features/Tag/TagsView.swift",
            "Orvian/Features/Profile/ProfileView.swift",
            "Orvian/Features/Profile/ProfileDriveStorageCard.swift",
            "Orvian/Features/Viewer/ScrubberBar.swift",
            "Orvian/Features/Viewer/MediaPagerView.swift",
            "Orvian/Features/Onboarding/TokenSetupView.swift",
        ]
        for rel in files:
            text = read(rel)
            for expr in expressions:
                for match in re.finditer(expr, text):
                    self.assertIsNone(
                        re.search(r"kdrive|infomaniak|\bmega\b", match.group(1), re.IGNORECASE),
                        f"{rel}: {match.group(1)}",
                    )


if __name__ == "__main__":
    unittest.main()
