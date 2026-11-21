import XCTest
@testable import MorphApp

final class PetalLayoutTests: XCTestCase {
    func testEveryVisibleActionHasItsOwnReachableTarget() throws {
        for size in [CGSize(width: 456, height: 334), CGSize(width: 536, height: 374)] {
            for count in 3...6 {
                let layout = PetalLayout(size: size, count: count)
                let bounds = CGRect(origin: .zero, size: size)
                let rects = (0..<count).map { index in
                    let point = layout.position(index)
                    return CGRect(x: point.x - layout.node.width / 2, y: point.y - layout.node.height / 2,
                                  width: layout.node.width, height: layout.node.height)
                }
                XCTAssertNil(layout.target(at: layout.center))
                XCTAssertNil(layout.target(at: .zero))
                for (index, rect) in rects.enumerated() {
                    XCTAssertTrue(bounds.contains(rect))
                    XCTAssertEqual(layout.target(at: CGPoint(x: rect.midX, y: rect.midY)), index)
                    for other in rects.dropFirst(index + 1) { XCTAssertFalse(rect.intersects(other)) }
                }
            }
        }
    }

    func testDirectionalNavigationCanReachEveryAction() {
        let directions = [CGVector(dx: 1, dy: 0), CGVector(dx: -1, dy: 0),
                          CGVector(dx: 0, dy: 1), CGVector(dx: 0, dy: -1)]
        for count in 3...6 {
            let layout = PetalLayout(size: CGSize(width: 536, height: 374), count: count)
            var found = Set(directions.compactMap { layout.next(from: nil, direction: $0) })
            for _ in 0..<count {
                let next = found.flatMap { item in directions.compactMap { layout.next(from: item, direction: $0) } }
                found.formUnion(next)
            }
            XCTAssertEqual(found, Set(0..<count))
        }
    }
}
