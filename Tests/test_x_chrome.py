"""Contrats du chrome façon X (mesures iOS de X converties en points) et de la police Archivo."""
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[1]

def read(path):
    return (ROOT / path).read_text(encoding="utf-8")

class XChromeTests(unittest.TestCase):
    def test_design_tokens_match_x_measurements(self):
        ds = read("Orvian/UI/DesignSystem.swift")
        self.assertIn("static let xFabDiameter: CGFloat = 50", ds)
        self.assertIn("#4B99EB", ds)
        self.assertIn("static let xTopPillHeight: CGFloat = 45", ds)
        self.assertIn("static let xBackCircleDiameter: CGFloat = 45", ds)

    def test_add_button_is_the_blue_x_fab(self):
        add = read("Orvian/Features/Shared/AddMenuButton.swift")
        self.assertIn("DS.xFabDiameter", add)
        self.assertIn("DS.xFabBlue", add)
        self.assertIn("DS.xFabCrossRatio", add)
        self.assertIn("foregroundStyle(.white)", add)

    def test_top_buttons_keep_their_structure_and_get_x_pills(self):
        toolbar = read("Orvian/Features/Shared/BrowserToolbar.swift")
        for case in ["case .files:", "case .thumb:", "case .photos:"]:
            self.assertIn(case, toolbar)
        self.assertIn("onRandom", toolbar)
        self.assertIn("onSelect", toolbar)
        self.assertIn(".xTopPill()", toolbar)
        self.assertIn(".xTopPillCapsule()", toolbar)

    def test_close_buttons_use_the_x_back_circle(self):
        for path in ["Orvian/Features/Viewer/MediaPagerView.swift",
                     "Orvian/Features/Viewer/VideoPlayerView.swift"]:
            self.assertIn("DS.xBackCircleDiameter", read(path))

    def test_archivo_fonts_are_registered_and_shipped(self):
        project = read("project.yml")
        app_font = read("Orvian/UI/AppFont.swift")
        for weight in ["Regular", "Medium", "SemiBold", "Bold"]:
            filename = f"Archivo-{weight}.ttf"
            self.assertIn(filename, project)
            self.assertTrue((ROOT / "Orvian" / "Resources" / "Fonts" / filename).is_file(), filename)
            self.assertIn(f'"Archivo-{weight}"', app_font)
        self.assertTrue((ROOT / "Orvian" / "Resources" / "Fonts" / "OFL.txt").is_file())

    def test_native_tab_views_are_untouched_by_the_x_chrome(self):
        for path in ["Orvian/App/PhoneTabView.swift", "Orvian/App/IPadTabView.swift"]:
            source = read(path)
            self.assertNotIn("xTopPill", source)
            self.assertNotIn("xFab", source)


if __name__ == "__main__":
    unittest.main()
