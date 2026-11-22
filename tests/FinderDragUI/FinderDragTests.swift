import AppKit
import Carbon
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Drives only Apple's Finder and the shipping Morph binary. No conversion or ring code is linked.
final class FinderDragTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        addUIInterruptionMonitor(withDescription: "Stop on system or application dialogs") { _ in
            XCTFail("A system or application dialog blocked UI automation. No dialog action was taken.")
            return true
        }
    }
    @MainActor func testShiftDragFinderFileOntoPNG() async throws { try await shiftDrag(desktop: false) }
    @MainActor func testShiftDragDesktopFileOntoPNG() async throws { try await shiftDrag(desktop: true) }

    struct Fixture {
        let evidence, folder, input, output: URL
        let original: Data
        let id, basename: String
        init(desktop: Bool) throws {
            let env = ProcessInfo.processInfo.environment
            let handoff = try XCTUnwrap(env["MORPH_DRAG_HANDOFF"], "Run scripts/test-finder-drag.sh.")
            evidence = URL(fileURLWithPath: handoff, isDirectory: true)
            original = try Data(contentsOf: evidence.appendingPathComponent("red-white-64x32.heic"))
            id = try XCTUnwrap(env["MORPH_DRAG_FIXTURE_ID"])
            XCTAssertTrue(id.range(of: "^[A-F0-9]{8}$", options: .regularExpression) != nil)
            if desktop {
                folder = URL(fileURLWithPath: try XCTUnwrap(env["MORPH_DRAG_DESKTOP"]), isDirectory: true)
            } else { folder = evidence.appendingPathComponent("Morph Ring QA " + id, isDirectory: true) }
            basename = "Morph test " + id
            input = folder.appendingPathComponent(basename + ".heic")
            output = folder.appendingPathComponent(basename + ".png")
        }

        @MainActor func namedFile(in root: XCUIElement, ext: String) -> XCUIElementQuery {
            let names = [basename + "." + ext, basename]
            return root.descendants(matching: .any).matching(NSPredicate(format: "label IN %@ OR identifier IN %@ OR value IN %@", names, names, names))
        }
    }

    @MainActor private func shiftDrag(desktop: Bool) async throws {
        continueAfterFailure = false
        let fixture = try Fixture(desktop: desktop)
        if !desktop { XCTAssertEqual(try Data(contentsOf: fixture.input), fixture.original) }
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let requested = ProcessInfo.processInfo.environment["MORPH_EXPECTED_APP"]
        let expectedApp = (requested.map { URL(fileURLWithPath: $0) } ?? root.appendingPathComponent("build/Morph.app")).resolvingSymlinksInPath()
        let running = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
        try XCTSkipUnless(running.contains { $0.bundleURL?.resolvingSymlinksInPath().path == expectedApp.path },
                          "Launch the expected Morph.app before running the interactive test.")
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        let finderPID = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier)
        var toggledDesktop = false
        defer { if toggledDesktop { finder.typeKey(.F11, modifierFlags: .function) } }
        let source: XCUIElement
        var finderFrame: CGRect?
        var window: XCUIElement?
        if desktop {
            // Never open the Desktop in a Finder window. A concealed icon is an explicit skip.
            let query = fixture.namedFile(in: finder, ext: "heic")
            try XCTSkipUnless(query.firstMatch.waitForExistence(timeout: 5), "The unique desktop fixture is hidden from Finder.")
            func visibleMatch() -> XCUIElement? {
                query.allElementsBoundByIndex.first { item in
                    guard item.frame.width > 0 else { return false }
                    let p = item.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).screenPoint
                    let desktop = isDesktopIcon(at: p, finderPID: finderPID)
                    FileHandle.standardError.write(Data(("MORPH_DESKTOP_CHECK frame=\(item.frame) hittable=\(item.isHittable) desktopLayer=\(desktop)\n").utf8))
                    return item.isHittable && desktop
                }
            }
            var found = visibleMatch()
            if found == nil {
                finder.typeKey(.F11, modifierFlags: .function)
                toggledDesktop = true
                try await Task.sleep(for: .milliseconds(850))
                found = visibleMatch()
            }
            guard let found else { throw XCTSkip("The named fixture remained obscured or inaccessible after Show Desktop. No drag was sent.") }
            source = found
        } else {
            NSWorkspace.shared.activateFileViewerSelecting([fixture.input])
            let named = finder.windows[fixture.folder.lastPathComponent]
            XCTAssertTrue(named.waitForExistence(timeout: 8), "The named fixture folder must be visible in Finder.")
            finder.activate()
            window = named
            finderFrame = named.frame
            let matches = fixture.namedFile(in: named, ext: "heic")
            let readyBy = ContinuousClock.now + .seconds(6)
            var target: XCUIElement?
            repeat {
                let candidates = matches.allElementsBoundByIndex
                target = candidates.first(where: { $0.isHittable && $0.frame.width > 0 })
                if target == nil { try await Task.sleep(for: .milliseconds(150)) }
            } while target == nil && ContinuousClock.now < readyBy
            if target == nil, let display = screenVisibleFrame(at: CGPoint(x: named.frame.midX, y: named.frame.midY)) {
                // Only reposition our named synthetic Finder window. A floating inspector
                // can otherwise cover the first icon in several cascading QA windows.
                let from = named.coordinate(withNormalizedOffset: .init(dx: 0.36, dy: 0.06))
                if frontWindow(at: from.screenPoint, matches: named.frame, owner: finderPID) {
                    let dx = display.minX + 24 - named.frame.minX
                    let dy = display.minY + 46 - named.frame.minY
                    from.click(forDuration: 0.2, thenDragTo: from.withOffset(.init(dx: dx, dy: dy)))
                    try await Task.sleep(for: .milliseconds(500))
                    finderFrame = named.frame
                }
                target = matches.allElementsBoundByIndex.first { item in
                    let point = CGPoint(x: item.frame.midX, y: item.frame.midY)
                    return item.frame.width > 0 && frontWindow(at: point, matches: named.frame, owner: finderPID)
                }
            }
            source = try XCTUnwrap(target, "The named fixture must be visible and hittable in its Finder window.")
            if source.elementType == .image, source.frame.width >= 48, source.frame.height >= 48 {
                let from = source.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                let center = named.coordinate(withNormalizedOffset: .init(dx: 0.55, dy: 0.52))
                from.click(forDuration: 0.12, thenDragTo: center)
                try await Task.sleep(for: .milliseconds(350))
            }
        }
        let start = source.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        let origin = start.screenPoint
        let display = try XCTUnwrap(screenVisibleFrame(at: origin))
        let anchor = CGPoint(x: origin.x + 12, y: origin.y + 6)
        let center = CGPoint(x: min(max(anchor.x, display.minX + 180), display.maxX - 180),
                             y: min(max(anchor.y, display.minY + 160), display.maxY - 160))
        let destination = CGPoint(x: center.x + 117 * cos(.pi / 6), y: center.y + 46)
        let end = start.withOffset(.init(dx: destination.x - origin.x, dy: destination.y - origin.y))
        var shield: NSPanel?
        if let finderFrame {
            let safe = finderFrame.insetBy(dx: 10, dy: 10)
            try XCTSkipUnless(safe.contains(origin) && safe.contains(destination) && destination.y > finderFrame.minY + 65,
                              "Enlarge the fixture window to fit the PNG petal.")
        } else {
            try XCTSkipUnless(hypot(destination.x - origin.x, destination.y - origin.y) > 44, "Insufficient room for an isolated drop.")
            // A nonactivating fixture below Morph's popup protects the landing point if the ring fails.
            // It rejects file drops and cannot obscure the named source icon.
            let rect = CGRect(x: destination.x - 15, y: (NSScreen.screens.first?.frame.maxY ?? 0) - destination.y - 15, width: 30, height: 30)
            let panel = NSPanel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.level = .floating
            panel.hidesOnDeactivate = false
            panel.backgroundColor = .windowBackgroundColor
            let blocker = RejectDrop(frame: .init(origin: .zero, size: rect.size))
            blocker.registerForDraggedTypes([.fileURL])
            panel.contentView = blocker
            panel.orderFrontRegardless()
            shield = panel
        }
        defer { shield?.orderOut(nil) }
        let trace = "Source \(source.frame), start \(origin), PNG target \(end.screenPoint), desktop \(desktop)."
        FileHandle.standardError.write(Data(("MORPH_QA_READY " + fixture.id + " " + trace + "\n").utf8))
        defer { FileHandle.standardError.write(Data(("MORPH_QA_STOP " + fixture.id + "\n").utf8)) }
        if !desktop, FileManager.default.fileExists(atPath: fixture.evidence.appendingPathComponent("record.enabled").path) {
            let deadline = ContinuousClock.now + .seconds(10)
            let marker = fixture.evidence.appendingPathComponent("finder-drag-" + fixture.id + ".mp4.ready")
            while !FileManager.default.fileExists(atPath: marker.path), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path), "The opt-in recorder did not start.")
        }
        if desktop {
            try XCTSkipUnless(isDesktopIcon(at: origin, finderPID: finderPID), "Desktop source became obscured.")
            start.click()
        }
        XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
        XCUIElement.perform(withKeyModifiers: .shift) {
            start.click(forDuration: 0.2, thenDragTo: end, withVelocity: .init(rawValue: 85), thenHoldForDuration: 0.7)
        }
        if desktop {
            FileHandle.standardError.write(Data(("MORPH_DESKTOP_DROPPED " + fixture.id + "\n").utf8))
            let marker = fixture.evidence.appendingPathComponent("desktop-verified")
            let deadline = ContinuousClock.now + .seconds(12)
            while !FileManager.default.fileExists(atPath: marker.path), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path), "The operator did not confirm a decoded PNG beside the desktop fixture.")
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
            return
        }
        let deadline = ContinuousClock.now + .seconds(10)
        while !FileManager.default.fileExists(atPath: fixture.output.path), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(try Data(contentsOf: fixture.input), fixture.original)
        let data = try Data(contentsOf: fixture.output)
        let decoded = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        XCTAssertEqual(CGImageSourceGetType(decoded) as String?, UTType.png.identifier)
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(decoded, 0, nil))
        XCTAssertEqual(image.width, 64)
        XCTAssertEqual(image.height, 32)
        XCTAssertEqual(CGImageSourceGetStatusAtIndex(decoded, 0), .statusComplete)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        FileHandle.standardError.write(Data(("MORPH_PNG_VERIFIED " + hash + "\n").utf8))
        if let window {
            // Ask for the exact output including its extension so the original cannot satisfy this check.
            let png = window.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@",
                        fixture.output.lastPathComponent, fixture.output.lastPathComponent)).firstMatch
            XCTAssertTrue(png.waitForExistence(timeout: 5), "Finder should display the exported PNG.")
            try await Task.sleep(for: .milliseconds(1800))
        }
        XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
    }

    @MainActor private func isDesktopIcon(at point: CGPoint, finderPID: pid_t) -> Bool {
        guard let top = NSScreen.screens.first?.frame.maxY else { return false }
        let location = NSPoint(x: point.x, y: top - point.y)
        let number = NSWindow.windowNumber(at: location, belowWindowWithWindowNumber: 0)
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[CFString: Any]] ?? []
        var finderSurface = false, foregroundCover = false, hitIsFinderDesktop = false
        for info in list {
            guard let values = info[kCGWindowBounds] as? [String: CGFloat],
                  let x = values["X"], let y = values["Y"], let w = values["Width"], let h = values["Height"],
                  CGRect(x: x, y: y, width: w, height: h).contains(point),
                  let layer = info[kCGWindowLayer] as? Int, let pid = info[kCGWindowOwnerPID] as? Int32 else { continue }
            if layer == CGWindowLevelForKey(.desktopIconWindow), pid == finderPID {
                finderSurface = true
                hitIsFinderDesktop = (info[kCGWindowNumber] as? Int) == number
                break
            }
            if layer >= CGWindowLevelForKey(.normalWindow) { foregroundCover = true }
        }
        FileHandle.standardError.write(Data(("MORPH_DESKTOP_LAYER finderSurface=\(finderSurface) coveringForeground=\(foregroundCover) directHit=\(hitIsFinderDesktop)\n").utf8))
        return finderSurface && !foregroundCover && hitIsFinderDesktop
    }

    @MainActor func testFinderPreservesContextMenu() async throws {
        let fixture = try Fixture(desktop: false)
        let finder = XCUIApplication(bundleIdentifier: "com.apple.finder")
        NSWorkspace.shared.activateFileViewerSelecting([fixture.input])
        let window = finder.windows[fixture.folder.lastPathComponent]
        XCTAssertTrue(window.waitForExistence(timeout: 6))
        let matches = fixture.namedFile(in: window, ext: "heic")
        let source = try XCTUnwrap(matches.allElementsBoundByIndex.first(where: { $0.isHittable }))
        source.rightClick()
        defer { finder.typeKey(.escape, modifierFlags: []) }
        try await Task.sleep(for: .milliseconds(850))
        let getInfo = finder.menuItems.matching(NSPredicate(format: "title IN %@ OR label IN %@", ["Get Info", "显示简介"], ["Get Info", "显示简介"]))
        let itemVisible = getInfo.allElementsBoundByIndex.contains { $0.isHittable }
        let pid = try XCTUnwrap(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first?.processIdentifier)
        // Finder's contextual menu has a separate WindowServer menu surface. Only compare owner PID, level and geometry.
        let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[CFString: Any]] ?? []
        let origin = source.frame
        let nearbyMenu = list.contains { info in
            guard (info[kCGWindowOwnerPID] as? Int32) == pid,
                  let level = info[kCGWindowLayer] as? Int, level >= CGWindowLevelForKey(.popUpMenuWindow),
                  let bounds = info[kCGWindowBounds] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"], let w = bounds["Width"], let h = bounds["Height"] else { return false }
            return w > 95 && h > 70 && CGRect(x: x, y: y, width: w, height: h).insetBy(dx: -20, dy: -20).intersects(origin)
        }
        FileHandle.standardError.write(Data(("MORPH_CONTEXT_MENU hittableSystemItem=\(itemVisible) finderPopupAtFixture=\(nearbyMenu)\n").utf8))
        XCTAssertTrue(itemVisible || nearbyMenu, "Finder’s own file context menu should remain open.")
        XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
    }

    private func frontWindow(at point: CGPoint, matches frame: CGRect, owner: pid_t) -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
        for window in windows {
            guard let bounds = window[kCGWindowBounds as String] as? [String:Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), rect.contains(point),
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 else { continue }
            return window[kCGWindowOwnerPID as String] as? pid_t == owner &&
                abs(rect.minX - frame.minX) < 2 && abs(rect.minY - frame.minY) < 2 &&
                abs(rect.width - frame.width) < 2 && abs(rect.height - frame.height) < 2
        }
        return false
    }

    @MainActor private func screenVisibleFrame(at point: CGPoint) -> CGRect? {
        guard let mainTop = NSScreen.screens.first?.frame.maxY else { return nil }
        return NSScreen.screens.map { screen in
            let f = screen.visibleFrame
            return CGRect(x: f.minX, y: mainTop - f.maxY, width: f.width, height: f.height)
        }.first { $0.contains(point) }
    }
}


private final class RejectDrop: NSView {
    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { [] }
}
