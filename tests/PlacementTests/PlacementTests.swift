import XCTest
@testable import MorphApp

final class PlacementTests: XCTestCase {
    func testCornersAndSecondaryDisplay() {
        for screen in [CGRect(x: 0, y: 25, width: 1400, height: 850),
                       CGRect(x: -900, y: -300, width: 900, height: 700)] {
            for x in [screen.minX, screen.maxX] {
                for y in [screen.minY, screen.maxY] {
                    let frame = PanelPlacement.frame(size: CGSize(width: 510, height: 460),
                                                     anchor: CGPoint(x: x, y: y), screen: screen)
                    XCTAssertTrue(screen.contains(frame))
                }
            }
        }
    }
}

extension PlacementTests {
    func testPetalCenterFollowsPointerAndFitsSmallScreen() {
        let point = CGPoint(x: -720, y: 400)
        let left = CGRect(x: -1440, y: 20, width: 1440, height: 850)
        let size = CGSize(width: 580, height: 480)
        let frame = PanelPlacement.frame(size: size, anchor: point, screen: left)
        XCTAssertEqual(frame.midX, point.x)
        XCTAssertEqual(frame.midY, point.y)
        let tiny = CGRect(x: 200, y: -300, width: 400, height: 320)
        XCTAssertEqual(PanelPlacement.frame(size: size, anchor: .zero, screen: tiny), tiny)
    }
}
