import XCTest
import SwiftUI
@testable import Orvian

@MainActor
final class ExpandableTabBarTests: XCTestCase {
    func testReducerStateTransitions() {
        var state = ExpandableTabBarState()
        XCTAssertEqual(state.mode, .collapsed)
        XCTAssertEqual(state.presence, .invisible)
        XCTAssertFalse(state.isMenuOpen)

        state.apply(.open(.workspace))
        XCTAssertEqual(state.mode, .workspace)
        XCTAssertFalse(state.isMenuOpen)

        state.apply(.open(.profile))
        XCTAssertEqual(state.mode, .profile)
        XCTAssertFalse(state.isMenuOpen)

        state.apply(.toggleMenu)
        XCTAssertTrue(state.isMenuOpen)

        state.apply(.open(.workspace))
        XCTAssertEqual(state.mode, .workspace)
        XCTAssertFalse(state.isMenuOpen)

        state.apply(.open(.profile))
        state.apply(.toggleMenu)
        XCTAssertTrue(state.isMenuOpen)

        // First dismiss closes only the menu, second collapses the bar.
        state.apply(.dismiss)
        XCTAssertFalse(state.isMenuOpen)
        XCTAssertEqual(state.mode, .profile)

        state.apply(.dismiss)
        XCTAssertEqual(state.mode, .collapsed)
        XCTAssertFalse(state.isMenuOpen)

        state.apply(.open(.profile))
        state.apply(.toggleMenu)
        state.apply(.selectPresence(.online))
        XCTAssertEqual(state.presence, .online)
        XCTAssertFalse(state.isMenuOpen)

        state.apply(.collapse)
        XCTAssertEqual(state.mode, .collapsed)
    }

    func testLayoutGeometryAcrossPhoneAndPadWidths() {
        let narrow = ExpandableBarLayout.resolve(rowWidth: 300)
        XCTAssertFalse(narrow.showsTabLabels)
        XCTAssertEqual(narrow.tabStripWidth + ExpandableBarLayout.barGap + narrow.accessoryWidth, 300, accuracy: 0.01)

        let phone = ExpandableBarLayout.resolve(rowWidth: 358)
        XCTAssertTrue(phone.showsTabLabels)
        XCTAssertEqual(phone.tabStripWidth + ExpandableBarLayout.barGap + phone.accessoryWidth, 358, accuracy: 0.01)
        XCTAssertEqual(phone.pillWidth, 358 - 62 * 2 - 10 * 2, accuracy: 0.01)
        XCTAssertGreaterThan(phone.detailWidth, 120)
        XCTAssertGreaterThan(phone.profileDetailWidth, 80)

        let pad = ExpandableBarLayout.resolve(rowWidth: 528)
        XCTAssertTrue(pad.showsTabLabels)
        XCTAssertEqual(pad.pillWidth, 528 - 62 * 2 - 10 * 2, accuracy: 0.01)
    }

    func testBlurPulseAndGooeyGeometry() {
        XCTAssertEqual(ExpandableTabBarMath.resolveBlurPulse(0), 0, accuracy: 0.0001)
        XCTAssertEqual(ExpandableTabBarMath.resolveBlurPulse(0.5), 1, accuracy: 0.0001)
        XCTAssertEqual(ExpandableTabBarMath.resolveBlurPulse(1), 0, accuracy: 0.0001)

        let geometry = GooGeometry.resolve(panelHeight: 188)
        XCTAssertEqual(geometry.panel.w, 228, accuracy: 0.01)
        XCTAssertEqual(geometry.panel.h, 188, accuracy: 0.01)

        let startRect = ExpandableTabBarMath.resolveGooRect(geometry: geometry, progress: 0)
        XCTAssertEqual(startRect.x, geometry.trigger.x, accuracy: 0.01)
        XCTAssertEqual(startRect.y, geometry.trigger.y, accuracy: 0.01)

        let endRect = ExpandableTabBarMath.resolveGooRect(geometry: geometry, progress: 1)
        XCTAssertEqual(endRect.x, geometry.panel.x, accuracy: 0.01)
        XCTAssertEqual(endRect.y, geometry.panel.y, accuracy: 0.01)
        XCTAssertEqual(endRect.w, geometry.panel.w, accuracy: 0.01)
        XCTAssertEqual(endRect.h, geometry.panel.h, accuracy: 0.01)

        let neckMid = ExpandableTabBarMath.resolveGooNeck(geometry: geometry, blob: endRect, progress: 0.45)
        XCTAssertGreaterThanOrEqual(neckMid.h, 0)
        XCTAssertEqual(neckMid.w, geometry.trigger.w * 0.55, accuracy: 0.01)

        let neckDetached = ExpandableTabBarMath.resolveGooNeck(geometry: geometry, blob: endRect, progress: 0.9)
        XCTAssertEqual(neckDetached.w, 0, accuracy: 0.0001)

        let swell = ExpandableTabBarMath.resolveGooSwell(trigger: geometry.trigger, progress: 0.5)
        XCTAssertGreaterThan(swell.w, geometry.trigger.w)
    }

    func testMenuIndexHitTesting() {
        XCTAssertNil(ExpandableTabBarMath.resolveMenuIndex(y: -1, rowHeight: 44, padding: 6, count: 4))
        XCTAssertEqual(ExpandableTabBarMath.resolveMenuIndex(y: 10, rowHeight: 44, padding: 6, count: 4), 0)
        XCTAssertEqual(ExpandableTabBarMath.resolveMenuIndex(y: 60, rowHeight: 44, padding: 6, count: 4), 1)
        XCTAssertEqual(ExpandableTabBarMath.resolveMenuIndex(y: 140, rowHeight: 44, padding: 6, count: 4), 3)
        XCTAssertNil(ExpandableTabBarMath.resolveMenuIndex(y: 300, rowHeight: 44, padding: 6, count: 4))
    }

    func testFloatingTabBarLayoutHeightRemains62() {
        let host = UIHostingController(rootView: FloatingTabBar(selection: .constant(.home)))
        host.view.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        let size = host.sizeThatFits(in: CGSize(width: 390, height: 844))
        XCTAssertEqual(size.height, ExpandableBarLayout.barHeight, accuracy: 0.5)
    }

    func testTabStripWidthOn375PtPhoneMeetsMinimumTapWidthPerTab() {
        let layout = ExpandableBarLayout.resolve(rowWidth: 375 - 32)
        let stripWidth = layout.tabStripWidth - ExpandableBarTokens.tabStripInset * 2
        XCTAssertGreaterThanOrEqual(stripWidth / 5, 44.0)
    }
}
