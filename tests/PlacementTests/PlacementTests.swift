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
