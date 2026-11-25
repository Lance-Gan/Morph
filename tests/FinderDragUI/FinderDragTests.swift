import AppKit
import Carbon
import CryptoKit
import ImageIO
import UniformTypeIdentifiers
import XCTest

/// Drives only Apple's Finder and the shipping Morph binary. No conversion or ring code is linked.
final class FinderDragTests: XCTestCase {
    private var unlocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?[kCGSessionOnConsoleKey as String] as? Bool == true && session?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    private func requireInteractiveSession() throws {
        try XCTSkipUnless(unlocked, "GUI session is unavailable or locked. No further input was sent.")
    }

    override func setUpWithError() throws {
        try super.setUpWithError()
        try requireInteractiveSession()
        continueAfterFailure = false
        addUIInterruptionMonitor(withDescription: "Stop on system or application dialogs") { _ in
            XCTFail("A system or application dialog blocked UI automation. No dialog action was taken.")
            return true
        }
    }
    @MainActor func testShiftDragFinderFileOntoPNG() async throws { try await shiftDrag(desktop: false) }
    @MainActor func testFinderDragAtScreenEdge() async throws { try await shiftDrag(desktop: false, route: "edge") }
    @MainActor func testShiftDragWithTwoFinderWindows() async throws { try await shiftDrag(desktop: false, route: "two-windows") }
    @MainActor func testMouseOnlyDwellDragToPNG() async throws { try await shiftDrag(desktop: false, route: "dwell") }
    @MainActor func testFinderAdvancedKeepsFocus() async throws { try await shiftDrag(desktop: false, route: "advanced") }
    @MainActor func testCancelFinderDragAtCenter() async throws { try await shiftDrag(desktop: false, route: "cancel") }
    @MainActor func testFinderServiceSelectionToPNG() async throws { try await shiftDrag(desktop: false, route: "keyboard") }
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

    @MainActor private func shiftDrag(desktop: Bool, route: String = "shift") async throws {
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
        var desktopKey: XCUIElement.KeyModifierFlags?
        var minimized = [(id: Int, frame: CGRect, element: AXUIElement)]()
        defer { restoreFinderWindows(minimized) }
        defer { if unlocked, let desktopKey { finder.typeKey(.F11, modifierFlags: desktopKey) } }
        let source: XCUIElement
        var finderFrame: CGRect?
        var window: XCUIElement?
        let peer = fixture.evidence.appendingPathComponent("Morph Peer QA " + fixture.id, isDirectory: true)
        let peerSource = peer.appendingPathComponent(fixture.input.lastPathComponent)
        if route == "two-windows" {
            XCTAssertEqual(try Data(contentsOf: peerSource), fixture.original)
            try requireInteractiveSession()
            NSWorkspace.shared.activateFileViewerSelecting([peerSource])
            XCTAssertTrue(finder.windows[peer.lastPathComponent].waitForExistence(timeout: 8))
        }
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
            let uncoverBy = ContinuousClock.now + .seconds(3)
            while found == nil && ContinuousClock.now < uncoverBy {
                try await Task.sleep(for: .milliseconds(350))
                found = visibleMatch()
            }
            if found == nil, unlocked, AXIsProcessTrusted(),
               let item = query.allElementsBoundByIndex.first(where: { $0.frame.width > 0 }) {
                let point = CGPoint(x: item.frame.midX, y: item.frame.midY)
                // Remember each exact AX element before changing it. Do not request AX access.
                while found == nil, unlocked, let cover = finderCover(at: point, pid: finderPID),
                      !minimized.contains(where: { $0.id == cover.id }) {
                    minimized.append(cover)
                    guard AXUIElementSetAttributeValue(cover.element, kAXMinimizedAttribute as CFString,
                                                       kCFBooleanTrue) == .success else { break }
                    try await Task.sleep(for: .milliseconds(300))
                    found = visibleMatch()
                }
            }
            let namesFile = fixture.evidence.appendingPathComponent("previous-fixture-windows.txt")
            if found == nil, unlocked, let names = try? String(contentsOf: namesFile, encoding: .utf8),
               let item = query.allElementsBoundByIndex.first(where: { $0.frame.width > 0 }) {
                let point = item.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).screenPoint
                try await closeCoveringFixtures(at: point, finder: finder, pid: finderPID,
                                                allowed: Set(names.split(separator: "\n").map(String.init)))
                found = visibleMatch()
            }
            for modifiers: XCUIElement.KeyModifierFlags in [.function, []] where found == nil {
                try XCTSkipUnless(unlocked, "Desktop locked while checking the generated icon.")
                finder.typeKey(.F11, modifierFlags: modifiers)
                desktopKey = modifiers
                try await Task.sleep(for: .milliseconds(950))
                found = visibleMatch()
                if found == nil && unlocked {
                    finder.typeKey(.F11, modifierFlags: modifiers)
                    desktopKey = nil
                    try await Task.sleep(for: .milliseconds(550))
                }
            }
            guard let found else { throw XCTSkip("The named fixture remained obscured or inaccessible after Show Desktop. No drag was sent.") }
            source = found
        } else {
            try requireInteractiveSession()
            NSWorkspace.shared.activateFileViewerSelecting([fixture.input])
            let named = finder.windows[fixture.folder.lastPathComponent]
            XCTAssertTrue(named.waitForExistence(timeout: 8), "The named fixture folder must be visible in Finder.")
            try requireInteractiveSession()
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
                    try requireInteractiveSession()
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
            if route == "edge" {
                let from = named.coordinate(withNormalizedOffset: .init(dx: 0.36, dy: 0.06))
                let screen = try XCTUnwrap(screenVisibleFrame(at: from.screenPoint))
                guard frontWindow(at: from.screenPoint, matches: named.frame, owner: finderPID) else {
                    throw XCTSkip("The generated window’s title bar is covered.")
                }
                let to = from.withOffset(.init(dx: screen.minX + 5 - named.frame.minX, dy: screen.minY + 2 - named.frame.minY))
                try requireInteractiveSession()
                from.click(forDuration: 0.2, thenDragTo: to)
                try await Task.sleep(for: .milliseconds(350))
                finderFrame = named.frame
            } else if source.elementType == .image, source.frame.width >= 48, source.frame.height >= 48 {
                let from = source.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
                let center = named.coordinate(withNormalizedOffset: .init(dx: 0.55, dy: 0.52))
                try requireInteractiveSession()
                from.click(forDuration: 0.12, thenDragTo: center)
                try await Task.sleep(for: .milliseconds(350))
            }
        }
        let start = source.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5))
        let origin = start.screenPoint
        let display = try XCTUnwrap(screenVisibleFrame(at: origin))
        let anchor = CGPoint(x: origin.x + (route == "dwell" ? 20 : 12), y: origin.y + (route == "dwell" ? 9 : 6))
        let center = CGPoint(x: min(max(anchor.x, display.minX + 180), display.maxX - 180),
                             y: min(max(anchor.y, display.minY + 160), display.maxY - 160))
        if route == "edge" {
            try XCTSkipUnless(abs(center.y - anchor.y) > 1 || abs(center.x - anchor.x) > 1,
                              "This icon was too far from the screen edge to exercise clamping.")
            print("MORPH_EDGE_CLAMP pointer=\(anchor) center=\(center)")
        }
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
            try requireInteractiveSession()
            panel.orderFrontRegardless()
            shield = panel
        }
        defer { shield?.orderOut(nil) }
        let desktopFilm = desktop && FileManager.default.fileExists(atPath: fixture.evidence.appendingPathComponent("desktop-record.enabled").path)
        if desktopFilm {
            let pid = try XCTUnwrap(running.first { $0.bundleURL?.resolvingSymlinksInPath().path == expectedApp.path }?.processIdentifier)
            try Data("\(origin.x) \(origin.y)".utf8).write(to: fixture.evidence.appendingPathComponent("desktop-source.point"), options: .atomic)
            try Data(String(pid).utf8).write(to: fixture.evidence.appendingPathComponent("desktop-morph.pid"), options: .atomic)
        }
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
            if desktopFilm {
                let movie = fixture.evidence.appendingPathComponent("finder-drag-" + fixture.id + ".mp4")
                let deadline = ContinuousClock.now + .seconds(7)
                while !FileManager.default.fileExists(atPath: movie.appendingPathExtension("ready").path),
                      !FileManager.default.fileExists(atPath: movie.appendingPathExtension("unavailable").path),
                      ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
            }
            try XCTSkipUnless(unlocked && isDesktopIcon(at: origin, finderPID: finderPID), "Desktop source became obscured or the session locked.")
            start.click()
        }
        XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
        try requireInteractiveSession()
        switch route {
        case "dwell":
            // XCTest exposes a one-segment native drag. A slow uninterrupted trajectory
            // spends the dwell interval inside the production four-point jitter radius.
            start.click(forDuration: 0.22, thenDragTo: end, withVelocity: .init(rawValue: 4), thenHoldForDuration: 0.15)
        case "keyboard", "advanced":
            start.click()
            try requireInteractiveSession()
            finder.typeKey("m", modifierFlags: [.shift, .command])
            let owner = try XCTUnwrap(running.first { $0.bundleURL?.resolvingSymlinksInPath().path == expectedApp.path }?.processIdentifier)
            // Nonactivating panels can be visible in WindowServer while XCTest's
            // application.windows query is empty. Only the expected build can satisfy this check.
            func ringFrame() -> CGRect? {
                let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
                for window in windows where window[kCGWindowOwnerPID as String] as? pid_t == owner {
                    guard let raw = window[kCGWindowBounds as String] as? [String: Any],
                          let frame = CGRect(dictionaryRepresentation: raw as CFDictionary),
                          abs(frame.width - 360) < 2, abs(frame.height - 320) < 2, frame.contains(origin) else { continue }
                    return frame
                }
                return nil
            }
            let timeout = ContinuousClock.now + .seconds(5)
            while ringFrame() == nil && ContinuousClock.now < timeout { try await Task.sleep(for: .milliseconds(70)) }
            let frame = try XCTUnwrap(ringFrame(), "The Finder Service should present the tested build’s ring.")
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
            // Finder.typeKey targets Finder even while the nonactivating panel owns keys.
            // A screen-coordinate click, as in the user workflow, tests the visible option.
            let petal = route == "advanced" ? CGPoint(x: frame.minX + 233, y: frame.minY + 301)
                : CGPoint(x: frame.midX + 117 * cos(.pi / 6), y: frame.midY + 46)
            try await Task.sleep(for: .milliseconds(400))
            let inFixture = finderFrame.map { $0.insetBy(dx: 8, dy: 8).contains(petal) } == true
            guard unlocked, inFixture, let top = NSScreen.screens.first?.frame.maxY, ringFrame() == frame else {
                throw XCTSkip("The tested ring is outside the generated Finder window.")
            }
            let number = NSWindow.windowNumber(at: CGPoint(x: petal.x, y: top - petal.y), belowWindowWithWindowNumber: 0)
            let ws = CGWindowListCopyWindowInfo(.optionIncludingWindow, CGWindowID(number)) as? [[String: Any]] ?? []
            guard let hit = ws.first, let pid = hit[kCGWindowOwnerPID as String] as? pid_t,
                  pid == owner || (pid == finderPID && finderFrame.map { frontWindow(at: petal, matches: $0, owner: finderPID) } == true)
            else { throw XCTSkip("A different application covers the inspected target.") }
            print("MORPH_KEYBOARD_MOUSE targetMorph=\(pid == owner) testedRing=\(frame) point=\(petal)")
            start.withOffset(.init(dx: petal.x - origin.x, dy: petal.y - origin.y)).click()
            if route == "advanced" {
                func hasOptionsWithoutWorkbench() -> Bool {
                    let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
                    let ours = windows.filter { $0[kCGWindowOwnerPID as String] as? pid_t == owner }
                    return ours.contains { $0[kCGWindowName as String] as? String == "Morph File Options" } &&
                        !ours.contains { $0[kCGWindowName as String] as? String == "Morph" }
                }
                let end = ContinuousClock.now + .seconds(3)
                while !hasOptionsWithoutWorkbench() && ContinuousClock.now < end { try await Task.sleep(for: .milliseconds(80)) }
                XCTAssertTrue(hasOptionsWithoutWorkbench())
                XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
                let app = XCUIApplication(bundleIdentifier: "app.morph.local")
                try XCTSkipUnless(unlocked, "Session locked before dismissing the tested inspector.")
                app.typeKey(.escape, modifierFlags: [])
                try await Task.sleep(for: .milliseconds(250))
                XCTAssertFalse(hasOptionsWithoutWorkbench())
                XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
                print("MORPH_IN_PLACE_OPTIONS finderRetained=true workbench=false dismissed=true")
                return
            }
        case "cancel":
            let owner = try XCTUnwrap(running.first { $0.bundleURL?.resolvingSymlinksInPath().path == expectedApp.path }?.processIdentifier)
            let observer = Task.detached {
                for _ in 0..<90 {
                    let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String:Any]] ?? []
                    if windows.contains(where: { w in
                        guard w[kCGWindowOwnerPID as String] as? pid_t == owner,
                              let b = w[kCGWindowBounds as String] as? [String:Any],
                              let r = CGRect(dictionaryRepresentation: b as CFDictionary) else { return false }
                        return abs(r.width - 360) < 2 && abs(r.height - 320) < 2 && r.contains(origin)
                    }) { return true }
                    try await Task.sleep(for: .milliseconds(70))
                }
                return false
            }
            let center = start.withOffset(.init(dx: 25, dy: 11))
            try requireInteractiveSession()
            XCUIElement.perform(withKeyModifiers: .shift) {
                start.click(forDuration: 0.25, thenDragTo: center, withVelocity: .init(rawValue: 35), thenHoldForDuration: 1.2)
            }
            let nativeRingWasVisible = try await observer.value
            XCTAssertTrue(nativeRingWasVisible)
            try await Task.sleep(for: .milliseconds(850))
            XCTAssertEqual(try Data(contentsOf: fixture.input), fixture.original)
            XCTAssertFalse(FileManager.default.fileExists(atPath: fixture.output.path))
            let files = try FileManager.default.contentsOfDirectory(at: fixture.folder, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
            XCTAssertEqual(files.map(\.lastPathComponent), [fixture.input.lastPathComponent])
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
            print("MORPH_QA_CANCEL observedRing=true originalOnly=true finderRetained=true")
            return
        default:
            XCUIElement.perform(withKeyModifiers: .shift) {
                start.click(forDuration: 0.2, thenDragTo: end, withVelocity: .init(rawValue: 85), thenHoldForDuration: 0.7)
            }
        }
        if desktop {
            if desktopFilm { try Data().write(to: fixture.evidence.appendingPathComponent("desktop-released")) }
            FileHandle.standardError.write(Data(("MORPH_DESKTOP_DROPPED " + fixture.id + "\n").utf8))
            let marker = fixture.evidence.appendingPathComponent("desktop-verified")
            let deadline = ContinuousClock.now + .seconds(12)
            while !FileManager.default.fileExists(atPath: marker.path), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertTrue(FileManager.default.fileExists(atPath: marker.path), "The operator did not confirm a decoded PNG beside the desktop fixture.")
            if desktopFilm {
                let name = fixture.output.lastPathComponent
                let png = finder.descendants(matching: .any).matching(NSPredicate(format: "label == %@ OR identifier == %@ OR value == %@", name, name, name))
                if png.firstMatch.waitForExistence(timeout: 2) {
                    for item in png.allElementsBoundByIndex where item.frame.width >= 34 {
                        let p = item.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.5)).screenPoint
                        if isDesktopIcon(at: p, finderPID: finderPID) {
                            try Data("\(p.x) \(p.y)".utf8).write(to: fixture.evidence.appendingPathComponent("desktop-output.point"), options: .atomic)
                            break
                        }
                    }
                }
                try await Task.sleep(for: .milliseconds(1400))
            }
            XCTAssertEqual(NSWorkspace.shared.frontmostApplication?.bundleIdentifier, "com.apple.finder")
            return
        }
        let deadline = ContinuousClock.now + .seconds(10)
        while !FileManager.default.fileExists(atPath: fixture.output.path), ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(try Data(contentsOf: fixture.input), fixture.original)
        if route == "two-windows" {
            XCTAssertTrue(finder.windows[peer.lastPathComponent].exists)
            XCTAssertTrue(finder.windows[fixture.folder.lastPathComponent].exists)
            XCTAssertEqual(try Data(contentsOf: peerSource), fixture.original)
            XCTAssertFalse(FileManager.default.fileExists(atPath: peer.appendingPathComponent(fixture.output.lastPathComponent).path))
            print("MORPH_TWO_WINDOWS existing=true inactiveOutput=false")
        }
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

    /// Close only QA tabs/windows from previous recorded fixtures whose geometry covers this icon.
    /// A private or unidentifiable title never matches the allowlist. Each close is preceded by
    /// an exact front Finder-window geometry match, with the generated title still visible in AX.
    @MainActor private func closeCoveringFixtures(at point: CGPoint, finder: XCUIApplication, pid: pid_t,
                                                 allowed: Set<String>) async throws {
        let known = allowed.filter { $0.range(of: #"^Morph (Ring|Peer) QA [0-9A-F]{8}$"#, options: .regularExpression) != nil }
        guard !known.isEmpty, unlocked else { return }
        let matches = finder.windows.matching(NSPredicate(format: "label IN %@ OR identifier IN %@ OR title IN %@",
                                                           Array(known), Array(known), Array(known)))
        var count = 0
        while count < known.count, unlocked {
            let list = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
            guard let first = list.first(where: {
                $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0
            }), let bounds = first[kCGWindowBounds as String] as? [String: Any],
            let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary), rect.contains(point),
            let number = first[kCGWindowNumber as String] as? Int,
            let title = first[kCGWindowName as String] as? String, known.contains(title),
            matches.allElementsBoundByIndex.contains(where: { element in
                abs(element.frame.midX - rect.midX) < 1 && abs(element.frame.midY - rect.midY) < 1 &&
                    abs(element.frame.width - rect.width) < 2 && abs(element.frame.height - rect.height) < 2
            }) else { break }
            finder.activate()
            let check = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
            guard check.first(where: { $0[kCGWindowOwnerPID as String] as? pid_t == pid &&
                                       $0[kCGWindowLayer as String] as? Int == 0 })?[kCGWindowNumber as String] as? Int == number,
                  unlocked else { break }
            finder.typeKey("w", modifierFlags: .command)
            try await Task.sleep(for: .milliseconds(180))
            let after = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
            if after.contains(where: { $0[kCGWindowNumber as String] as? Int == number }) { break }
            count += 1
        }
        print("MORPH_DESKTOP_CLEANUP closedGeneratedWindows=\(count)")
    }

    /// A candidate must be the foreground Finder window, present in both WindowServer
    /// and AX with matching bounds. No title, document URL or window contents are read.
    @MainActor private func finderCover(at point: CGPoint, pid: pid_t) -> (id: Int, frame: CGRect, element: AXUIElement)? {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
        guard let top = windows.first(where: {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowLayer as String] as? Int == 0
        }), let id = top[kCGWindowNumber as String] as? Int, let bounds = top[kCGWindowBounds as String] as? [String: Any],
        let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame.contains(point) else { return nil }
        let app = AXUIElementCreateApplication(pid)
        var candidate: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &candidate) == .success,
              let candidate, CFGetTypeID(candidate) == AXUIElementGetTypeID() else { return nil }
        let window = candidate as! AXUIElement
        var position: CFTypeRef?, sizeValue: CFTypeRef?, minimized: CFTypeRef?, settable = DarwinBoolean(false)
        guard AXUIElementCopyAttributeValue(window, kAXPositionAttribute as CFString, &position) == .success,
              AXUIElementCopyAttributeValue(window, kAXSizeAttribute as CFString, &sizeValue) == .success,
              AXUIElementCopyAttributeValue(window, kAXMinimizedAttribute as CFString, &minimized) == .success,
              minimized as? Bool == false, let position, let sizeValue,
              CFGetTypeID(position) == AXValueGetTypeID(), CFGetTypeID(sizeValue) == AXValueGetTypeID(),
              AXUIElementIsAttributeSettable(window, kAXMinimizedAttribute as CFString, &settable) == .success,
              settable.boolValue else { return nil }
        var origin = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size),
              abs(frame.minX - origin.x) < 1, abs(frame.minY - origin.y) < 1,
              abs(frame.width - size.width) < 1, abs(frame.height - size.height) < 1 else { return nil }
        return (id, frame, window)
    }

    @MainActor private func restoreFinderWindows(_ windows: [(id: Int, frame: CGRect, element: AXUIElement)]) {
        guard !windows.isEmpty else { return }
        for window in windows.reversed() {
            let result = AXUIElementSetAttributeValue(window.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            XCTAssertEqual(result, .success, "Restore the original Finder window's minimized state.")
        }
        let deadline = Date().addingTimeInterval(2)
        var missing = windows.count, moved = 0
        repeat {
            let visible = CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
            missing = 0
            moved = 0
            for window in windows {
                guard let w = visible.first(where: { $0[kCGWindowNumber as String] as? Int == window.id }),
                      let bounds = w[kCGWindowBounds as String] as? [String: Any],
                      let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { missing += 1; continue }
                if frame != window.frame { moved += 1 }
            }
            if missing > 0 || moved > 0 { RunLoop.current.run(until: Date().addingTimeInterval(0.08)) }
        } while (missing > 0 || moved > 0) && Date() < deadline
        print("MORPH_FINDER_RESTORED temporaryWindows=\(windows.count) missing=\(missing) changedGeometry=\(moved)")
        XCTAssertEqual(missing, 0)
        XCTAssertEqual(moved, 0)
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
        try requireInteractiveSession()
        NSWorkspace.shared.activateFileViewerSelecting([fixture.input])
        let window = finder.windows[fixture.folder.lastPathComponent]
        XCTAssertTrue(window.waitForExistence(timeout: 6))
        let matches = fixture.namedFile(in: window, ext: "heic")
        let source = try XCTUnwrap(matches.allElementsBoundByIndex.first(where: { $0.isHittable }))
        try XCTSkipUnless(unlocked, "Session locked before opening the Finder context menu.")
        source.rightClick()
        defer { if unlocked { finder.typeKey(.escape, modifierFlags: []) } }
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
