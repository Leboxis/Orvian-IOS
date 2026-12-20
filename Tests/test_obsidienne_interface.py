"""Source contracts for the opt-in Obsidienne Liquid Glass dark interface."""
from pathlib import Path
import re
import unittest

ROOT = Path(__file__).resolve().parents[1]


def read(path):
    return (ROOT / path).read_text(encoding="utf-8")


class ObsidienneInterfaceTests(unittest.TestCase):
    def test_interface_style_and_palette_tokens(self):
        source = read("Orvian/UI/InterfaceStyle.swift")
        self.assertIn("case obsidienne", source)
        self.assertIn("ObsidiennePalette", source)
        self.assertIn("ObsidienneInterfaceBannerCard", source)
        self.assertIn("obsidienneSearchPill", source)

    def test_obsidienne_tab_bar_uses_protected_order_and_glass(self):
        bar = read("Orvian/UI/ObsidienneTabBar.swift")
        self.assertIn("ForEach(AppTab.presentationOrder)", bar)
        self.assertIn("GlassEffectContainer(", bar)
        self.assertIn(".glassEffect(.regular.interactive(), in: Capsule())", bar)
        self.assertIn("DragGesture(minimumDistance: 0)", bar)
        self.assertIn(".sensoryFeedback(.selection, trigger: selection)", bar)
        self.assertIn("Motion.animation(", bar)

    def test_root_shell_and_settings_wire_obsidienne(self):
        root = read("Orvian/App/RootView.swift")
        self.assertIn(".preferredColorScheme(interfaceStyle.isObsidienne ? .dark : nil)", root)
        main = read("Orvian/App/MainTabView.swift")
        self.assertIn("ObsidienneTabBar(", main)
        settings = read("Orvian/Features/Settings/SettingsView.swift")
        self.assertIn("ObsidienneInterfaceBannerCard(isObsidienne: obsidienneInterfaceBinding)", settings)

    def test_obsidienne_copy_stays_neutral(self):
        expressions = [r'\b(?:Text|Label|Link|SecureField)\("([^"\n]*)"',
                       r'\bmessage:\s*"([^"\n]*)"']
        for rel in ["Orvian/UI/ObsidienneTabBar.swift", "Orvian/UI/InterfaceStyle.swift"]:
            text = read(rel)
            for expr in expressions:
                for match in re.finditer(expr, text):
                    self.assertIsNone(
                        re.search(r"kdrive|infomaniak|\bmega\b", match.group(1), re.IGNORECASE),
                        f"{rel}: {match.group(1)}",
                    )


if __name__ == "__main__":
    unittest.main()
