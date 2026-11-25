import AppKit
import XCTest
@testable import MorphApp

final class InPlaceGestureTests: XCTestCase {
    func testFreshDragAndIntentAreBothRequired() {
        // A real Finder Shift-drag reported the listener's own PID on mouse-down.
        XCTAssertEqual(InPlaceGestureMonitor.sourcePID(target: 21, listener: 21, front: 42), 42)
        XCTAssertEqual(InPlaceGestureMonitor.sourcePID(target: 0, listener: 21, front: 42), 42)
        XCTAssertEqual(InPlaceGestureMonitor.sourcePID(target: 77, listener: 21, front: 42), 77)
        let start = CGPoint(x: -200, y: 640)
        let moved = CGPoint(x: -190, y: 640)
        var gesture = FileDragObservation(start: start, change: 7, sourcePID: 42)
        XCTAssertFalse(gesture.shouldInspect(at: moved, change: 7, modifierDown: true))
        XCTAssertFalse(gesture.shouldInspect(at: start, change: 8, modifierDown: true))
        XCTAssertFalse(gesture.shouldInspect(at: moved, change: 8, modifierDown: false))
        XCTAssertTrue(gesture.shouldInspect(at: moved, change: 8, modifierDown: true))
        gesture.presented(change: 8, now: 10)
        XCTAssertFalse(gesture.shouldInspect(at: moved, change: 8, modifierDown: true))
        XCTAssertTrue(gesture.remainsActive(buttons: 1, activePID: 42, change: 8, now: 10))
        XCTAssertFalse(gesture.remainsActive(buttons: 1, activePID: 42, change: 9, now: 10))
        XCTAssertFalse(gesture.remainsActive(buttons: 0, activePID: 42, change: 8, now: 10))
        XCTAssertFalse(gesture.remainsActive(buttons: 3, activePID: 42, change: 8, now: 10))
        XCTAssertFalse(gesture.remainsActive(buttons: 1, activePID: 99, change: 8, now: 10))
    }

    func testModifierMayBeHeldBeforeDragAndOrdinarySelectionIsIgnored() {
        var gesture = FileDragObservation(start: .zero, change: 10, sourcePID: 42)
        let moved = CGPoint(x: 30, y: 0)
        XCTAssertFalse(gesture.shouldInspect(at: moved, change: 10, modifierDown: true))
        XCTAssertTrue(gesture.shouldInspect(at: moved, change: 11, modifierDown: true))
        gesture.reject(change: 11)
        XCTAssertFalse(gesture.shouldInspect(at: moved, change: 11, modifierDown: true))
        XCTAssertTrue(gesture.shouldInspect(at: moved, change: 12, modifierDown: true))
    }

    func testOnlyDestinationActivityExtendsACancelledDragWatchdog() {
        var gesture = FileDragObservation(start: .zero, change: 9, sourcePID: 99)
        gesture.presented(change: 10, now: 5)
        XCTAssertTrue(gesture.remainsActive(buttons: 1, activePID: 99, change: 10, now: 19))
        gesture.destinationIsTracking(now: 19)
        XCTAssertTrue(gesture.remainsActive(buttons: 1, activePID: 99, change: 10, now: 31))
        XCTAssertFalse(gesture.remainsActive(buttons: 1, activePID: 99, change: 10, now: 35))
    }

    func testMouseOnlyDwellRequiresFreshDragTravelAndSustainedRest() {
        var drag = FileDragObservation(start: .zero, change: 4, sourcePID: 17)
        let stop = CGPoint(x: 32, y: 0)
        XCTAssertFalse(drag.restingIntent(at: stop, change: 4, now: 1, enabled: true))
        XCTAssertFalse(drag.restingIntent(at: CGPoint(x: 8, y: 0), change: 5, now: 2, enabled: true))
        XCTAssertFalse(drag.restingIntent(at: stop, change: 5, now: 3, enabled: true))
        XCTAssertFalse(drag.restingIntent(at: stop, change: 5, now: 3.61, enabled: true))
        let moved = CGPoint(x: 37, y: 0)
        XCTAssertFalse(drag.restingIntent(at: moved, change: 5, now: 3.7, enabled: true))
        XCTAssertTrue(drag.restingIntent(at: CGPoint(x: 38, y: 1), change: 5, now: 4.33, enabled: true))
        XCTAssertFalse(drag.restingIntent(at: moved, change: 6, now: 5, enabled: true))
        XCTAssertFalse(drag.restingIntent(at: moved, change: 6, now: 6, enabled: false))
        XCTAssertFalse(drag.restingIntent(at: moved, change: 6, now: 7, enabled: true))
        drag.presented(change: 6, now: 7)
        XCTAssertFalse(drag.restingIntent(at: moved, change: 6, now: 8, enabled: true))
    }

    func testOverlappingScreenSleepAndSessionEventsResumeOnce() {
        var state = GestureAvailability()
        XCTAssertTrue(state.update(.screensAsleep, suspended: true))
        XCTAssertFalse(state.update(.sleeping, suspended: true))
        XCTAssertFalse(state.update(.inactiveSession, suspended: true))
        XCTAssertFalse(state.update(.sleeping, suspended: false))
        XCTAssertFalse(state.update(.screensAsleep, suspended: false))
        XCTAssertFalse(state.update(.screensAsleep, suspended: false))
        XCTAssertFalse(state.available)
        XCTAssertTrue(state.update(.inactiveSession, suspended: false))
        XCTAssertTrue(state.available)
        XCTAssertFalse(state.update(.inactiveSession, suspended: false))
    }

    func testSecondaryClickRemainsOrdinaryUntilStationaryHold() {
        let hold = RightHoldObservation(start: .zero, time: 10)
        XCTAssertEqual(hold.sample(at: .zero, now: 10.5, buttons: 2), .waiting)
        XCTAssertEqual(hold.sample(at: .zero, now: 11, buttons: 0), .cancelled)
        XCTAssertEqual(hold.sample(at: .zero, now: 11, buttons: 3), .cancelled)
        XCTAssertEqual(hold.sample(at: CGPoint(x: 8, y: 0), now: 11, buttons: 2), .cancelled)
        XCTAssertEqual(hold.sample(at: CGPoint(x: 2, y: 0), now: 10.8, buttons: 2), .observed)
    }

    @MainActor func testModernDragPayloadIsOrderedLocalAndAllOrNothing() {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let files = ["Photo 1.png", "影像#2.jpg"].map { URL(fileURLWithPath: "/tmp/" + $0) }
        XCTAssertTrue(board.writeObjects(files as [NSURL]))
        XCTAssertEqual(InPlaceGestureMonitor.localFileURLs(in: board), files)
        for unsafe in ["https://example.invalid/photo", "file://outside.invalid/tmp/file", "file:relative",
                       "file:///tmp/file?query", "file:///tmp/file%00name"] {
            board.clearContents()
            let a = NSPasteboardItem()
            let b = NSPasteboardItem()
            a.setString(files[0].absoluteString, forType: .fileURL)
            b.setString(unsafe, forType: .fileURL)
            XCTAssertTrue(board.writeObjects([a, b]))
            XCTAssertTrue(InPlaceGestureMonitor.localFileURLs(in: board).isEmpty, unsafe)
        }
        board.clearContents()
        XCTAssertTrue(board.setString("inert text", forType: .string))
        XCTAssertTrue(InPlaceGestureMonitor.localFileURLs(in: board).isEmpty)
    }

    @MainActor func testIndependentMonitorInstallationAndTeardown() {
        let monitor = InPlaceGestureMonitor(onDrag: { _, _ in XCTFail("Unexpected drag") },
                                            onEnd: { XCTFail("Unexpected dismissal") })
        monitor.start()
        monitor.start()
        XCTAssertTrue(monitor.monitorsDrag)
        XCTAssertFalse(monitor.monitorsRightClick)
        monitor.observesRightClick = true
        monitor.observesDrag = false
        XCTAssertTrue(monitor.monitorsRightClick)
        XCTAssertFalse(monitor.monitorsDrag)
        monitor.dragModifier = .option
        monitor.cancel()
        monitor.stop()
        monitor.stop()
        XCTAssertFalse(monitor.monitorsDrag)
        XCTAssertFalse(monitor.monitorsRightClick)
    }
}
