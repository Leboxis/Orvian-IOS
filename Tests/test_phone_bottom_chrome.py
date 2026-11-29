"""Source contracts for the phone navigation chrome.

The phone tab bar belongs to the system `TabView`: glass, selection,
minimization and the transfer accessory are not drawn by the shell. Content
keeps relying on the real safe area instead of a second fixed reserve.
"""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class PhoneBottomChromeTests(unittest.TestCase):
    def test_phone_shell_offers_native_and_floating_bars(self):
        main = read("Orvian/App/MainTabView.swift")
        body = main[main.index("    var body:"):main.index(
            "    private var tabletBottomBarNavigation:")]
        self.assertIn("PhoneTabView(", body)
        self.assertIn("selection: phoneSelection", body)
        self.assertIn("iPhoneFloatingTabBar", body)
        self.assertIn("floatingPhoneNavigation", body)
        self.assertNotIn("FloatingTabBar(", body)
        self.assertNotIn(
            "onGeometryChange(for: CGFloat.self) { $0.size.height }", body)

    def test_floating_bar_uses_a_glass_bubble_and_drag(self):
        bar = read("Orvian/UI/FloatingTabBar.swift")
        self.assertIn("GlassEffectContainer(", bar)
        self.assertIn(".glassEffect(.regular.interactive(), in: Capsule())", bar)
        self.assertIn('.glassEffectID("activeTab", in: selectionGlass)', bar)
        self.assertIn("DragGesture(minimumDistance: 0)", bar)
        self.assertIn(".spring(response: 0.35, dampingFraction: 0.75)", bar)
        self.assertIn(".sensoryFeedback(.selection, trigger: selection)", bar)
        self.assertNotIn("matchedGeometryEffect", bar)

    def test_settings_switch_between_the_two_bars(self):
        settings = read("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn('@AppStorage("iPhoneFloatingTabBar")', settings)
        self.assertIn(
            'Toggle("Barre flottante en verre", isOn: $iPhoneFloatingTabBar)',
            settings)
        self.assertIn("if !iPadLayout.isPad", settings)

    def test_native_tab_bar_owns_minimize_and_transfer_accessory(self):
        phone = read("Orvian/App/PhoneTabView.swift")
        self.assertIn("TabView(selection: $selection)", phone)
        self.assertIn(".tabBarMinimizeBehavior(.onScrollDown)", phone)
        self.assertIn("TransferAccessoryModifier(", phone)
        self.assertIn("isEnabled: hasTransfer", phone)
        self.assertIn(".tabViewBottomAccessory(isEnabled: isEnabled)", phone)
        self.assertIn("#available(iOS 26.1, *)", phone)
        for tab in ["settings", "tag", "home", "favorites", "profile"]:
            self.assertEqual(phone.count(f"value: AppTab.{tab}"), 1)

    def test_bottom_controls_follow_chrome_without_extra_safe_area(self):
        for path in ["Orvian/Features/Home/DirectoryView.swift",
                     "Orvian/Features/Favorites/FavoritesView.swift"]:
            with self.subTest(path=path):
                source = read(path)
                block = source.split(".overlay(alignment: .bottom)", 1)[1].split(
                    ".background {", 1)[0]
                self.assertIn(".padding(.bottom, phoneBottomChromeHeight)", block)
                self.assertNotIn("safeAreaPadding", block)
                self.assertNotIn("ignoresSafeArea", block)

    def test_content_still_reserves_chrome_and_safe_area_once(self):
        grid = read("Orvian/Features/Shared/FileGridView.swift")
        self.assertIn(
            "phoneBottomChromeHeight + contentBottomInset + phoneBrowserBottomInset",
            grid)
        header = read("Orvian/UI/FileBrowserHeader.swift")
        self.assertIn(
            r".environment(\.phoneBrowserBottomInset, geometry.safeAreaInsets.bottom)",
            header)


if __name__ == "__main__":
    unittest.main()
