# Expandable Liquid Glass Bottom Tab Bar Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Implement a native SwiftUI iOS 26 exact equivalent of `rit3zh/expandable-bottom-tabs` inside Orvian's floating tab bar shell, with the 5 protected tabs in exact order (`Réglages — Tags — Accueil — Favoris — Profil`) using the 5 specified Tabler icons, enabled by default on iPhone.

**Architecture:** `FloatingTabBar.swift` remains the public shell component used by `MainTabView.swift` (`floatingPhoneNavigation` and `tabletBottomBarNavigation`), preserving `AppTab`, `AppTab.presentationOrder`, accessibility `Menu`, and all static CI contracts. A focused set of modular SwiftUI files under `Orvian/UI/ExpandableTabBar/` separates pure Foundation/CG state + geometry + gooey math (`ExpandableTabBarModel.swift`) from tokens/morphing/presence/gooey Canvas/segments, while placing the dismiss backdrop and `StatusMenu` in layout-neutral overlays so `phoneBottomChromeHeight` stays pinned to the 62 pt bar height.

**Tech Stack:** Swift 5.0, SwiftUI (iOS 26.0 `GlassEffectContainer`, `.glassEffect`, `Canvas` with `.alphaThreshold` + `.blur`, `Animatable`), Tabler SVG template assets (`Assets.xcassets`), XCTest (`OrvianTests`), Python `unittest` & CI checks.

**Spec:** [2026-11-29-expandable-bottom-tabs-design.md](file:///c:/Users/KEDI-ADMIN/Documents/Project/Orvian-IOSs/docs/superpowers/specs/2026-11-29-expandable-bottom-tabs-design.md)

## Global Constraints

- Deployment target: `iOS: "26.0"`, `SWIFT_VERSION: "5.0"` (`project.yml`); zero external JS/RN/Skia dependencies.
- Protected tab order (`AGENTS.md` & `Tests/test_protected_navigation.py`): `[.settings, .tag, .home, .favorites, .profile]`, `case .profile: return "Profil"`; `Tests/test_protected_navigation.py` must pass unmodified.
- Tabler icon mapping (24×24 SVG template assets, unedited `<path>` geometry): `Réglages` → `settings` (`outline`/`filled`), `Tags` → `tags` (`outline`/`filled`), `Accueil` → `home` (`outline`/`filled`), `Favoris` → `bookmarks` (`outline`/`filled`), `Profil` → `user-circle` (`outline` only).
- Native shells preserved: `PhoneTabView` and `IPadTabView` remain intact; `@AppStorage("iPhoneFloatingTabBar")` defaults to `true` (toggleable back to native in `SettingsView`), and `@AppStorage("iPadTabBarAtBottom")` stays `false` by default (bounded by `DS.maxTabBarWidth = 560`).
- All SwiftUI animations MUST wrap in `Motion.animation(...)` (`withAnimation(Motion.animation(...))` / `.animation(Motion.animation(...), value: ...)`) and `FloatingTabBar.swift` MUST preserve the exact structural anchors checked by `.github/scripts/check_motion_and_isolation.py`, `Tests/test_phone_bottom_chrome.py`, and `Tests/test_ipad_navigation.py`.
- No visual CI or screenshot capture workflows (`AGENTS.md`); non-visual Python checks run locally on Windows and `OrvianTests` target macOS/iOS CI.

## Review Focus

- **Narrow screen widths (`rowWidth < 330 pt` and `375 pt` iPhone SE/mini):** 5 French tab titles must never collide or clip; labels hide automatically when `rowWidth < 330` and use `10 pt` + `minimumScaleFactor(0.75)` on `375–430 pt` phones.
- **Stable `phoneBottomChromeHeight` during expansion and menu open:** Opening `Workspace`, `Profile`, or `StatusMenu` (or mounting the dismiss backdrop) must keep `FloatingTabBar`'s reported layout height strictly at `62 pt` so `DirectoryView`/`FavoritesView` overlays and `FileGridView` bottom insets never jump.
- **Reduce Motion & Reduce Transparency:** `Motion.animation(...)` disables spring/morph transitions cleanly when Reduce Motion is enabled, and `accessibilityReduceTransparency` replaces `.glassEffect` and `StatusGoo` translucent fills with solid system surfaces + 0.5 pt border.
- **Drag-vs-tap disambiguation in `TabStrip` and `StatusMenu`:** Dragging across the 5 tabs switches selection continuously without firing `onReselect` on finger lift; dragging across the 4 `StatusMenu` rows moves the highlight continuously and commits only on release.
- **Settings toggle & drive-switch lifecycle:** Turning `iPhoneFloatingTabBar` off immediately restores `PhoneTabView`, and switching drives (`.id(drive.id)` in `RootView`) starts `FloatingTabBar` cleanly in `.collapsed` + `.invisible` state.

---

## File Structure

| File | Responsibility |
| :--- | :--- |
| `Orvian/Assets.xcassets/TablerIcons/*.imageset` | 9 Tabler SVG template image sets (`tabler-settings`, `tabler-settings-filled`, `tabler-tags`, `tabler-tags-filled`, `tabler-home`, `tabler-home-filled`, `tabler-bookmarks`, `tabler-bookmarks-filled`, `tabler-user-circle`) + group `Contents.json` |
| `Orvian/UI/ExpandableTabBar/ExpandableTabBarModel.swift` | Pure state (`ExpandableTabBarMode`, `PresenceStatus`, `ExpandableTabBarState`, `ExpandableTabBarAction`), `ExpandableBarLayout.resolve`, `resolveBlurPulse`, `GooGeometry`/`GooRect` math, `resolveMenuIndex` |
| `Orvian/UI/ExpandableTabBar/ExpandableTabBarTokens.swift` | Constants (`barHeight = 62`, springs, blur radii, menu sizing), `ExpandablePalette` (light/dark), `PresenceAppearance` + `CGPath` glyphs/cutouts, `AppTab` → Tabler asset mapping |
| `Orvian/UI/ExpandableTabBar/MorphBlurModifier.swift` | `Animatable` `MorphBlurModifier` and `BlurPulseModifier` |
| `Orvian/UI/ExpandableTabBar/PresenceViews.swift` | `PresenceDot` (animated cutout + glyph), `PresenceCaption`, `StatusButton`, `VerifiedTitle` |
| `Orvian/UI/ExpandableTabBar/StatusGooCanvas.swift` | `StatusGoo` (`Canvas` with `.alphaThreshold` + `.blur`) and `StatusMenu` (4 rows, drag + tap highlight) |
| `Orvian/UI/ExpandableTabBar/TabSegments.swift` | `NavigationSegment`, `AccessoryGlass`, `WorkspaceSegment`, `ProfileSegment`, `ExpandableTabRow` |
| `Orvian/UI/FloatingTabBar.swift` | `AppTab` (protected order + `isKeptAlive` + SF Symbols), `DynamicType` menu fallback, `ExpandableTabBar` host with layout-neutral overlays for backdrop + `StatusMenu` |
| `Orvian/App/MainTabView.swift` | Flip `@AppStorage("iPhoneFloatingTabBar")` default to `true` |
| `Orvian/Features/Settings/SettingsView.swift` | Flip `@AppStorage("iPhoneFloatingTabBar")` default to `true` + update footer text |
| `Tests/iOS/ExpandableTabBarTests.swift` | Swift unit tests for reducer, layout geometry, gooey math, menu hit-testing, and host height stability |
| `Tests/test_expandable_tab_bar.py` | Python contract tests for Tabler assets, `Motion.animation` usage, overlay height isolation, and default toggle |

---

### Task 1: Tabler SVG Vector Assets & Asset Contract Tests

**Files:**
- Create: `Orvian/Assets.xcassets/TablerIcons/Contents.json`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-settings.imageset/Contents.json` & `tabler-settings.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-settings-filled.imageset/Contents.json` & `tabler-settings-filled.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-tags.imageset/Contents.json` & `tabler-tags.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-tags-filled.imageset/Contents.json` & `tabler-tags-filled.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-home.imageset/Contents.json` & `tabler-home.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-home-filled.imageset/Contents.json` & `tabler-home-filled.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-bookmarks.imageset/Contents.json` & `tabler-bookmarks.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-bookmarks-filled.imageset/Contents.json` & `tabler-bookmarks-filled.svg`
- Create: `Orvian/Assets.xcassets/TablerIcons/tabler-user-circle.imageset/Contents.json` & `tabler-user-circle.svg`
- Test: `Tests/test_expandable_tab_bar.py`

**Interfaces:**
- Produces: 9 Xcode vector `.imageset` assets named `tabler-settings`, `tabler-settings-filled`, `tabler-tags`, `tabler-tags-filled`, `tabler-home`, `tabler-home-filled`, `tabler-bookmarks`, `tabler-bookmarks-filled`, `tabler-user-circle` in `Orvian/Assets.xcassets/TablerIcons/`.

- [ ] **Step 1: Write the failing Python test for Tabler SVG assets**

Create `Tests/test_expandable_tab_bar.py` with `TablerAssetsContractTests.test_all_required_tabler_vector_imagesets_exist`:
```python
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
            self.assertEqual(meta["properties"]["template-rendering-intent"], "template")
            self.assertTrue(meta["properties"]["preserves-vector-representation"])
            self.assertEqual(meta["images"][0]["filename"], f"{name}.svg")
            svg = svg_path.read_text(encoding="utf-8")
            self.assertIn('viewBox="0 0 24 24"', svg)
            self.assertNotIn("currentColor", svg)
```

- [ ] **Step 2: Run test to verify it fails**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: FAIL (`AssertionError: False is not true : Missing ...tabler-settings.imageset/Contents.json`)

- [ ] **Step 3: Copy the 9 verified Tabler SVGs from the local `tabler-icons` skill directory and write `.imageset` metadata**

For each icon in `[("settings", ["outline", "filled"]), ("tags", ["outline", "filled"]), ("home", ["outline", "filled"]), ("bookmarks", ["outline", "filled"]), ("user-circle", ["outline"])]`:
- Read exact SVG via `node "%USERPROFILE%\.config\magpie\library\skills\tabler-icons\scripts\find.mjs" --svg <name> [--style filled]` without modifying `<path>` coordinates, replacing `currentColor` with `#000000` so CoreSVG template rendering tints cleanly in iOS light & dark mode.
- Write `Contents.json` for `TablerIcons/` (`{"info":{"author":"xcode","version":1}}`) and for each `.imageset` (`idiom: "universal"`, `preserves-vector-representation: true`, `template-rendering-intent: "template"`).

- [ ] **Step 4: Run test to verify it passes**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: PASS (`Ran 1 test ... OK`)

- [ ] **Step 5: Commit**

```bash
git add Orvian/Assets.xcassets/TablerIcons Tests/test_expandable_tab_bar.py
git commit -m "assets: add Tabler vector template icons for bottom tab bar"
```

---

### Task 2: Pure State Reducer, Layout Geometry & Gooey Math

**Files:**
- Create: `Orvian/UI/ExpandableTabBar/ExpandableTabBarModel.swift`
- Create: `Tests/iOS/ExpandableTabBarTests.swift`
- Modify: `Tests/test_expandable_tab_bar.py`

**Interfaces:**
- Produces (in `Orvian/UI/ExpandableTabBar/ExpandableTabBarModel.swift`, `import Foundation` + `import CoreGraphics` only):
  - `enum ExpandableTabBarMode: Equatable, Sendable { case collapsed, workspace, profile }`
  - `enum PresenceStatus: String, CaseIterable, Identifiable, Sendable { case online, idle, busy, invisible }`
  - `struct ExpandableTabBarState: Equatable, Sendable { var mode: ExpandableTabBarMode = .collapsed; var presence: PresenceStatus = .invisible; var isMenuOpen: Bool = false; mutating func apply(_ action: ExpandableTabBarAction) }`
  - `enum ExpandableTabBarAction: Equatable, Sendable { case open(ExpandableTabBarMode), collapse, dismiss, toggleMenu, selectPresence(PresenceStatus) }`
  - `struct ExpandableBarLayout: Equatable, Sendable` with `static func resolve(rowWidth: CGFloat) -> ExpandableBarLayout` (exposes `rowWidth`, `tabStripWidth`, `accessoryWidth`, `pillWidth`, `workspaceCollapsedX`, `profileCollapsedX`, `detailWidth`, `profileDetailWidth`, `showsTabLabels`, `avatarSize`, `accessoryPadding`)
  - `struct GooRect: Equatable, Sendable { var x, y, w, h, r: CGFloat }`
  - `struct GooGeometry: Equatable, Sendable { var width, height: CGFloat; var panel, trigger: GooRect; static func resolve(panelHeight: CGFloat) -> GooGeometry }`
  - `enum ExpandableTabBarMath` with `resolveBlurPulse(_ progress: CGFloat) -> CGFloat`, `resolveGooRect(geometry:progress:) -> GooRect`, `resolveGooNeck(geometry:blob:progress:) -> GooRect`, `resolveGooSwell(trigger:progress:) -> GooRect`, `resolveMenuIndex(y:rowHeight:padding:count:) -> Int?`

- [ ] **Step 1: Write failing Swift unit tests in `Tests/iOS/ExpandableTabBarTests.swift` and contract checks in `Tests/test_expandable_tab_bar.py`**

Add tests in `Tests/iOS/ExpandableTabBarTests.swift`:
- `testReducerStateTransitions()`: `.open(.workspace)` sets `mode = .workspace, isMenuOpen = false`; `.open(.profile)` switches focus and clears `isMenuOpen`; `.toggleMenu` flips `isMenuOpen`; `.dismiss` closes `isMenuOpen` first before collapsing on a second `.dismiss`; `.selectPresence(.online)` sets `presence = .online` and `isMenuOpen = false`.
- `testLayoutGeometryAcrossPhoneAndPadWidths()`: verifies `resolve(rowWidth: 300)` sets `showsTabLabels == false`, `resolve(rowWidth: 358)` (390 pt phone) and `resolve(rowWidth: 528)` (iPad capped at 560 pt) have `showsTabLabels == true`, `tabStripWidth + 10 + accessoryWidth == rowWidth`, and `pillWidth == rowWidth - 62 * 2 - 10 * 2`.
- `testBlurPulseAndGooeyGeometry()`: verifies `resolveBlurPulse(0) == 0`, `resolveBlurPulse(0.5) == 1`, `resolveBlurPulse(1) == 0`; `resolveGooRect` at `progress = 0` matches `trigger` top/left and at `progress = 1` matches `panel`; `resolveGooNeck` clamps `h >= 0` and narrows to `0` at `progress >= 0.85`.
- `testMenuIndexHitTesting()`: verifies `resolveMenuIndex(y: -1, ...)` returns `nil`, `y = 10` returns `0`, `y = 140` returns `3`, and `y = 300` returns `nil`.

Add assertion in `Tests/test_expandable_tab_bar.py` confirming `ExpandableTabBarModel.swift` exists, imports `Foundation`/`CoreGraphics` (not `SwiftUI`), and declares `ExpandableTabBarState`, `ExpandableBarLayout`, and `ExpandableTabBarMath`.

- [ ] **Step 2: Run Python test to verify it fails**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: FAIL (`Missing ExpandableTabBarModel.swift`)

- [ ] **Step 3: Implement `Orvian/UI/ExpandableTabBar/ExpandableTabBarModel.swift`**

Implement the exact reducer, layout solver (`barHeight = 62`, `gap = 10`, `avatarSize = 44`, `accessoryPadding = 6`, `accessoryGap = 4`, `showsTabLabels = rowWidth >= 330`), `resolveBlurPulse`, and the exact `resolveGooGeometry` / `resolveGooRect` / `resolveGooNeck` / `resolveGooSwell` / `resolveMenuIndex` math matching the reference constants (`menuWidth = 228`, `menuRadius = 26`, `menuPadding = 6`, `menuRowHeight = 44`, `menuGap = 12`, `gooPadding = 40`, `statusButtonSize = 40`, `riseEnd = 0.55`, `detachStart = 0.15`, `detachEnd = 0.75`, `spreadStart = 0.2`, `neckOverlap = 14`, `swell = 0.14`).

- [ ] **Step 4: Run tests to verify Python checks pass**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Orvian/UI/ExpandableTabBar/ExpandableTabBarModel.swift Tests/iOS/ExpandableTabBarTests.swift Tests/test_expandable_tab_bar.py
git commit -m "feat(ui): add expandable tab bar state, layout and gooey geometry model"
```

---

### Task 3: Tokens, `MorphBlur`, `PresenceViews` & `StatusGoo` / `StatusMenu`

**Files:**
- Create: `Orvian/UI/ExpandableTabBar/ExpandableTabBarTokens.swift`
- Create: `Orvian/UI/ExpandableTabBar/MorphBlurModifier.swift`
- Create: `Orvian/UI/ExpandableTabBar/PresenceViews.swift`
- Create: `Orvian/UI/ExpandableTabBar/StatusGooCanvas.swift`
- Modify: `Tests/test_expandable_tab_bar.py`

**Interfaces:**
- Consumes: `PresenceStatus`, `GooGeometry`, `GooRect`, `ExpandableTabBarMath` from `ExpandableTabBarModel.swift`, `Motion.animation` from `Orvian/UI/Motion.swift`, `AppTab` from `FloatingTabBar.swift` (via `tablerAssetName(selected:)`).
- Produces:
  - `ExpandableBarTokens` (constants + springs `barSpring`, `menuOpenSpring`, `menuCloseSpring`, `menuHighlightSpring`) and `ExpandablePalette` (adaptive light/dark tokens matching `PALETTE_LIGHT` & `PALETTE_DARK`)
  - `extension View { func morphBlur(visibility: CGFloat, isFading: Bool = true, minScale: CGFloat = 0.9, maxRadius: CGFloat = 18) -> some View; func blurPulse(progress: CGFloat, maxRadius: CGFloat = 14, minScale: CGFloat = 0.9) -> some View }`
  - `struct PresenceDot: View`, `struct PresenceCaption: View`, `struct StatusButton: View`, `struct VerifiedTitle: View`
  - `struct StatusGoo: View` (animatable `menuProgress: CGFloat`, `Canvas` using `.alphaThreshold(min: 0.5, color:)` + `.blur(radius: 12)`, plus opaque fallback when `reduceTransparency`)
  - `struct StatusMenu: View` (`isOpen: Bool`, `presence: PresenceStatus`, `onSelect: (PresenceStatus) -> Void`)

- [ ] **Step 1: Write failing Python contract checks in `Tests/test_expandable_tab_bar.py`**

Add `ExpandableTabBarViewsContractTests` asserting:
- `StatusGooCanvas.swift` uses `Canvas`, `.alphaThreshold(min: 0.5`, `.blur(radius: 12)`, and handles `accessibilityReduceTransparency`.
- `StatusMenu` renders the exact 4 English labels `"Online"`, `"Idle"`, `"Do Not Disturb"`, `"Invisible"`, supports both tap and `DragGesture` row selection via `ExpandableTabBarMath.resolveMenuIndex`, and wraps every animation in `Motion.animation(`.
- `ExpandableTabBarTokens.swift` maps the 5 `AppTab` cases to `"tabler-settings"`, `"tabler-tags"`, `"tabler-home"`, `"tabler-bookmarks"`, `"tabler-user-circle"` (and `-filled` where available).

- [ ] **Step 2: Run test to verify it fails**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: FAIL (`Missing ExpandableTabBarTokens.swift / StatusGooCanvas.swift`)

- [ ] **Step 3: Implement `ExpandableTabBarTokens.swift`, `MorphBlurModifier.swift`, `PresenceViews.swift`, and `StatusGooCanvas.swift`**

- `ExpandableTabBarTokens.swift`: exact constants (`barHeight: CGFloat = 62`, `barGap: CGFloat = 10`, `glassSpacing: CGFloat = 6`, `avatarSize: CGFloat = 44`, `segmentInset: CGFloat = 9`, `morphBlurRadius: CGFloat = 18`, `pulseBlurRadius: CGFloat = 14`, springs `interpolatingSpring(mass: 0.9, stiffness: 260, damping: 20)` etc.), `ExpandablePalette` light/dark colors, `PresenceStatus` presentation (`label`, `ink`, `tint`, cutout rect, `Shape` paths for online/idle/busy/invisible), and `AppTab.tablerAssetName(selected:)`.
- `MorphBlurModifier.swift`: `AnimatableModifier` / `ViewModifier` implementing `morphBlur` (`opacity`, `scaleEffect`, `blur`) and `blurPulse` (`sin(π * progress)`).
- `PresenceViews.swift`: `PresenceDot` with ring cutout + morphing status dot, `PresenceCaption` with smooth content transition, `StatusButton` (`40 × 40` tinted circle), `VerifiedTitle` (`"Expo"` + `checkmark.seal.fill`).
- `StatusGooCanvas.swift`: `StatusGoo` implementing the `Canvas` metaball filter (`.blur` + `.alphaThreshold` inside a shadow layer) driven by `Animatable` `progress`, plus `StatusMenu` with `228 pt` panel, `44 pt` rows, continuous drag-highlight capsule, and tap/drag commit. All animations via `Motion.animation(...)`.

- [ ] **Step 4: Run tests and `check_motion_and_isolation.py` to verify they pass**

Run: `python -m unittest Tests/test_expandable_tab_bar.py && python .github/scripts/check_motion_and_isolation.py`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Orvian/UI/ExpandableTabBar/ExpandableTabBarTokens.swift Orvian/UI/ExpandableTabBar/MorphBlurModifier.swift Orvian/UI/ExpandableTabBar/PresenceViews.swift Orvian/UI/ExpandableTabBar/StatusGooCanvas.swift Tests/test_expandable_tab_bar.py
git commit -m "feat(ui): implement MorphBlur, Presence views and Canvas StatusGoo menu"
```

---

### Task 4: 3-Segment Liquid Glass Bar & `FloatingTabBar` Integration

**Files:**
- Create: `Orvian/UI/ExpandableTabBar/TabSegments.swift`
- Modify: `Orvian/UI/FloatingTabBar.swift`
- Modify: `Tests/iOS/ExpandableTabBarTests.swift`
- Modify: `Tests/test_expandable_tab_bar.py`

**Interfaces:**
- Consumes: `ExpandableTabBarState`, `ExpandableBarLayout`, `ExpandableBarTokens`, `MorphBlur`, `PresenceViews`, `StatusMenu`.
- Produces:
  - `NavigationSegment`, `AccessoryGlass`, `WorkspaceSegment`, `ProfileSegment`, `ExpandableTabBarRow` in `TabSegments.swift`
  - Updated `FloatingTabBar(selection:onSelect:onReselect:)` in `Orvian/UI/FloatingTabBar.swift` preserving all existing public APIs (`AppTab`, `AppTab.presentationOrder`, `isKeptAlive`, `symbol`, `symbolFilled`) and CI assertions (`GlassEffectContainer(spacing: spacing)`, `.glassEffect(.regular.interactive(), in: Capsule())`, `.glassEffectID("activeTab", in: selectionGlass)`, `DragGesture(minimumDistance: 0)`, `.spring(response: 0.35, dampingFraction: 0.75)`, `.sensoryFeedback(.selection, trigger: selection)`, `dynamicTypeSize.isAccessibilitySize`).

- [ ] **Step 1: Write failing tests in `Tests/test_expandable_tab_bar.py` and `Tests/iOS/ExpandableTabBarTests.swift`**

In `Tests/test_expandable_tab_bar.py`:
- Assert `TabSegments.swift` renders Tabler images (`Image(tab.tablerAssetName(selected: ...))`) inside `ForEach(AppTab.presentationOrder)`, handles `layout.showsTabLabels` hiding below 330 pt, renders `"Expo"` / `"1.2k Members"` in `WorkspaceSegment` and `"rit3zh"` in `ProfileSegment`, and uses `Motion.animation(`.
- Assert `FloatingTabBar.swift` hosts `ExpandableTabBarRow`, places `StatusMenu` and the dismiss backdrop inside `.overlay` / `.background` without changing the `62 pt` bar height, and reports `62 pt` layout height.

In `Tests/iOS/ExpandableTabBarTests.swift`:
- Add `testFloatingTabBarLayoutHeightRemains62AcrossModes()` hosting `FloatingTabBar` inside `UIHostingController` (390×844) and verifying intrinsic/measured height stays `62 pt` both collapsed and expanded.

- [ ] **Step 2: Run Python tests to verify they fail**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: FAIL (`Missing TabSegments.swift` / `ExpandableTabBarRow not in FloatingTabBar.swift`)

- [ ] **Step 3: Implement `TabSegments.swift` and update `FloatingTabBar.swift`**

- `TabSegments.swift`:
  - `NavigationSegment`: shrinks from `layout.tabStripWidth` to `62` (`barHeight`), cross-fades via `morphBlur` between the 5-tab strip (`ForEach(AppTab.presentationOrder)`, Tabler SVG template image + `10 pt` label with `minimumScaleFactor(0.75)` when `layout.showsTabLabels`, interactive `.glassEffect` + `.glassEffectID("activeTab", in: selectionGlass)` selection capsule, `DragGesture(minimumDistance: 0)` scrub) and the active tab's Tabler icon button (`22 pt`) that triggers `collapse`.
  - `AccessoryGlass`: interactive glass capsule (`layout.accessoryWidth` → expands during morph) behind the two right-hand avatars when `mode == .collapsed`.
  - `WorkspaceSegment`: morphs between `44 pt` circle inside accessory and `layout.pillWidth` card showing local Expo geometric mark + `VerifiedTitle("Expo")` + `"1.2k Members"`. Tapping when collapsed/profile opens `.workspace`; tapping when already `.workspace` is a no-op.
  - `ProfileSegment`: morphs between `44 pt` circle inside accessory and `layout.pillWidth` card showing local `"rit3zh"` monogram avatar + `PresenceDot` + `"rit3zh"` + `PresenceCaption` + `40×40` `StatusButton`. Tapping body when collapsed/workspace opens `.profile`; tapping `StatusButton` toggles `isMenuOpen`.
  - All segments share one `GlassEffectContainer(spacing: spacing)` and respect `accessibilityReduceTransparency` (`TabGlassSurface`) and `Motion.animation(...)`.
- `FloatingTabBar.swift`:
  - Keep `AppTab` enum untouched in protected order, keep `dynamicTypeSize.isAccessibilitySize` `Menu` fallback, keep `.sensoryFeedback(.selection, trigger: selection)` and `.animation(Motion.animation(.spring(response: 0.35, dampingFraction: 0.75)), value: selection)`.
  - Render `ExpandableTabBarRow` at fixed `height = 62`, with `.overlay(alignment: .bottomTrailing)` for `StatusMenu` (bounded with `allowsHitTesting(state.isMenuOpen)`) and `.background` / full-screen dismiss hit overlay when `state.mode != .collapsed` that never expands the `62 pt` layout bounds.

- [ ] **Step 4: Run all navigation & motion checks**

Run: `python -m unittest Tests/test_expandable_tab_bar.py Tests/test_protected_navigation.py Tests/test_phone_bottom_chrome.py Tests/test_ipad_navigation.py && python .github/scripts/check_motion_and_isolation.py`
Expected: PASS across all tests and motion checks.

- [ ] **Step 5: Commit**

```bash
git add Orvian/UI/ExpandableTabBar/TabSegments.swift Orvian/UI/FloatingTabBar.swift Tests/iOS/ExpandableTabBarTests.swift Tests/test_expandable_tab_bar.py
git commit -m "feat(ui): wire 3-segment ExpandableTabBar into FloatingTabBar"
```

---

### Task 5: Default iPhone Activation (`iPhoneFloatingTabBar = true`), `SettingsView` Copy & Full Verification

**Files:**
- Modify: `Orvian/App/MainTabView.swift:27`
- Modify: `Orvian/Features/Settings/SettingsView.swift:441,467-475`
- Modify: `Tests/test_expandable_tab_bar.py`

**Interfaces:**
- Consumes: `FloatingTabBar` inside `MainTabView.floatingPhoneNavigation`.
- Produces: `@AppStorage("iPhoneFloatingTabBar") private var iPhoneFloatingTabBar = true` in both `MainTabView.swift` and `SettingsView.swift`, with updated `SettingsView` footer copy explaining that disabling it restores the native iOS 26 bar.

- [ ] **Step 1: Write failing Python contract tests for default activation**

Add to `Tests/test_expandable_tab_bar.py`:
- `test_iphone_floating_tab_bar_defaults_to_true()`: asserts `@AppStorage("iPhoneFloatingTabBar") private var iPhoneFloatingTabBar = true` in both `Orvian/App/MainTabView.swift` and `Orvian/Features/Settings/SettingsView.swift`.

- [ ] **Step 2: Run test to verify it fails**

Run: `python -m unittest Tests/test_expandable_tab_bar.py`
Expected: FAIL (`iPhoneFloatingTabBar = true` not found)

- [ ] **Step 3: Update `MainTabView.swift` and `SettingsView.swift`**

- `Orvian/App/MainTabView.swift:27`: change `= false` to `= true`.
- `Orvian/Features/Settings/SettingsView.swift:441`: change `= false` to `= true`, and update lines 472–474 footer copy to explain that disabling it restores the native iOS 26 bar while keeping `Toggle("Barre flottante en verre", isOn: $iPhoneFloatingTabBar)`.

- [ ] **Step 4: Run full non-visual Python suite & static CI checks**

Run:
```bash
python -m unittest Tests/test_expandable_tab_bar.py Tests/test_protected_navigation.py Tests/test_phone_bottom_chrome.py Tests/test_ipad_navigation.py Tests/test_ui_cleanup.py Tests/test_interface_recovery.py
python .github/scripts/check_motion_and_isolation.py
```
Expected: All Python tests and static CI checks PASS. (Note: Swift compilation and `OrvianTests/ExpandableTabBarTests` require macOS/Xcode 26 and cannot run locally on Windows.)

- [ ] **Step 5: Commit**

```bash
git add Orvian/App/MainTabView.swift Orvian/Features/Settings/SettingsView.swift Tests/test_expandable_tab_bar.py
git commit -m "feat(nav): enable expandable Liquid Glass tab bar by default on iPhone"
```
