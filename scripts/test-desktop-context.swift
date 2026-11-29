import AppKit
import ApplicationServices
import Carbon
import Darwin

/// Exercise Finder's physical desktop selection without handing a file to Morph.
@main @MainActor struct DesktopContext {
    enum Check: Error {
        case unavailable(String)
        case failed(String)
    }

    static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    static var unlocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?[kCGSessionOnConsoleKey as String] as? Bool == true && session?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    static func wait(_ seconds: TimeInterval, for predicate: () -> Bool) -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + seconds
        repeat {
            if predicate() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.07))
        } while unlocked && ProcessInfo.processInfo.systemUptime < end
        return false
    }

    static func bounds(_ icon: AXUIElement) -> CGRect? {
        guard let position = attribute(icon, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = attribute(icon, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent), extent.width > 0, extent.height > 0 else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    static func windows() -> [[String: Any]] {
        CGWindowListCopyWindowInfo(.optionOnScreenOnly, .zero) as? [[String: Any]] ?? []
    }

    static func windowFrame(_ window: [String: Any]) -> CGRect? {
        guard let values = window[kCGWindowBounds as String] as? [String: Any] else { return nil }
        return CGRect(dictionaryRepresentation: values as CFDictionary)
    }

    static func desktopHit(_ icon: AXUIElement, at point: CGPoint, finder: pid_t, diagnose: Bool = false) -> Bool {
        guard unlocked, let top = windows().first(where: {
            ($0[kCGWindowAlpha as String] as? Double ?? 1) > 0.05 && windowFrame($0)?.contains(point) == true
        }), let topPID = top[kCGWindowOwnerPID as String] as? pid_t,
           let layer = top[kCGWindowLayer as String] as? Int else { return false }
        var hit: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit)
        let exact = hit.map { CFEqual(icon, $0) } ?? false
        if diagnose {
            let role = hit.flatMap { attribute($0, kAXRoleAttribute) as? String } ?? "unavailable"
            print("MORPH_DESKTOP_HIT topFinder=\(topPID == finder) topLayer=\(layer) iconLayer=\(CGWindowLevelForKey(.desktopIconWindow)) globalAX=\(result.rawValue) role=\(role) exact=\(exact) point=\(point) currentIcon=\(String(describing: bounds(icon)))")
        }
        return topPID == finder && layer == CGWindowLevelForKey(.desktopIconWindow) && result == .success && exact
    }

    static func menuVisible(near frame: CGRect, finder: pid_t) -> Bool {
        windows().contains {
            guard $0[kCGWindowOwnerPID as String] as? pid_t == finder,
                  ($0[kCGWindowLayer as String] as? Int ?? 0) >= CGWindowLevelForKey(.popUpMenuWindow),
                  let rect = windowFrame($0), rect.width > 95, rect.height > 70 else { return false }
            return rect.insetBy(dx: -20, dy: -20).intersects(frame)
        }
    }

    static func click(at point: CGPoint, button: CGMouseButton) throws {
        let left = button == .left
        guard unlocked, let down = CGEvent(mouseEventSource: nil, mouseType: left ? .leftMouseDown : .rightMouseDown,
                                           mouseCursorPosition: point, mouseButton: button),
              let up = CGEvent(mouseEventSource: nil, mouseType: left ? .leftMouseUp : .rightMouseUp,
                               mouseCursorPosition: point, mouseButton: button) else { throw Check.unavailable("Mouse input unavailable.") }
        down.setIntegerValueField(.mouseEventClickState, value: 1)
        up.setIntegerValueField(.mouseEventClickState, value: 1)
        down.post(tap: .cghidEventTap)
        Thread.sleep(forTimeInterval: 0.08)
        up.post(tap: .cghidEventTap)
    }

    static func dismissMenu() {
        for down in [true, false] {
            CGEvent(keyboardEventSource: nil, virtualKey: CGKeyCode(kVK_Escape), keyDown: down)?.post(tap: .cghidEventTap)
        }
    }

    static func run() throws {
        let fm = FileManager.default, env = ProcessInfo.processInfo.environment
        let accessibilitySelection = env["MORPH_DESKTOP_SELECTION_TEST"] == "desktop-select-ax"
        guard unlocked, AXIsProcessTrusted(), accessibilitySelection || CGPreflightPostEventAccess(),
              let path = env["MORPH_EXPECTED_APP"], let handoff = env["MORPH_DESKTOP_HARNESS_DIR"],
              let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else {
            throw Check.unavailable("Requires an unlocked console, existing input permission and the window-restoration driver.")
        }
        let copies = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
        guard copies.count == 1, let morph = copies.first,
              morph.bundleURL?.resolvingSymlinksInPath() == URL(fileURLWithPath: path).resolvingSymlinksInPath() else {
            throw Check.unavailable("The expected Morph installation must be the single running copy.")
        }
        let app = AXUIElementCreateApplication(finder.processIdentifier)
        let areas = (attribute(app, kAXChildrenAttribute) as? [AXUIElement] ?? []).filter {
            attribute($0, kAXRoleAttribute) as? String == kAXScrollAreaRole &&
                ["desktop", "桌面"].contains((attribute($0, kAXDescriptionAttribute) as? String ?? "").lowercased())
        }
        guard areas.count == 1, let area = areas.first,
              let group = (attribute(area, kAXChildrenAttribute) as? [AXUIElement])?.first(where: {
                  attribute($0, kAXRoleAttribute) as? String == kAXGroupRole
              }), let initial = attribute(group, kAXChildrenAttribute) as? [AXUIElement] else {
            throw Check.unavailable("Finder did not expose a physical desktop icon group.")
        }
        func selection() -> [AXUIElement]? { attribute(group, kAXSelectedChildrenAttribute) as? [AXUIElement] }
        guard selection()?.isEmpty == true else { throw Check.unavailable("Existing desktop selection left in place.") }
        let previous = Set(initial)
        let harness = URL(fileURLWithPath: handoff, isDirectory: true)
        let folder = try fm.url(for: .desktopDirectory, in: .userDomainMask, appropriateFor: nil, create: false)
        let id = String(UUID().uuidString.prefix(8))
        let file = folder.appendingPathComponent("Morph test " + id + ".heic")
        let output = file.deletingPathExtension().appendingPathExtension("png")
        let data = try Data(contentsOf: URL(fileURLWithPath: "tests/fixtures/red-white-64x32.heic"))
        guard !fm.fileExists(atPath: output.path) else { throw Check.unavailable("A destination with the generated name already exists.") }
        try data.write(to: file, options: .withoutOverwriting)
        let identity = try fm.attributesOfItem(atPath: file.path)[.systemFileNumber] as? NSNumber
        func originalIntact() -> Bool {
            guard let identity, let info = try? fm.attributesOfItem(atPath: file.path),
                  info[.type] as? FileAttributeType == .typeRegular, info[.systemFileNumber] as? NSNumber == identity else { return false }
            return (try? Data(contentsOf: file)) == data
        }
        var removed = false
        defer {
            if !removed && originalIntact() { _ = unlink(file.path) }
            print("MORPH_DESKTOP_CONTEXT_CLEAN fixture=\(id) removed=\(!fm.fileExists(atPath: file.path))")
        }
        var found: AXUIElement?
        guard wait(8, for: {
            guard let children = attribute(group, kAXChildrenAttribute) as? [AXUIElement] else { return false }
            let added = Set(children).subtracting(previous)
            // Read identity only from the uniquely added icon. Existing icon names are never queried.
            guard added.count == 1, let item = added.first, attribute(item, kAXRoleAttribute) as? String == kAXImageRole else { return false }
            let names = [file.lastPathComponent, file.deletingPathExtension().lastPathComponent]
            let urlMatches = (attribute(item, kAXURLAttribute) as? URL)?.standardizedFileURL == file.standardizedFileURL
            guard urlMatches || [kAXTitleAttribute, kAXFilenameAttribute, kAXDescriptionAttribute]
                .contains(where: { names.contains(attribute(item, $0) as? String ?? "") }) else { return false }
            found = item
            return true
        }), let icon = found else { throw Check.unavailable("The new fixture icon was not uniquely identified.") }
        func selectedFixture() -> Bool {
            guard let items = selection(), items.count == 1, let single = items.first else { return false }
            return CFEqual(icon, single) && attribute(icon, kAXSelectedAttribute) as? Bool == true
        }
        func removeAndCheckSelection() throws {
            guard originalIntact(), !fm.fileExists(atPath: output.path), unlink(file.path) == 0 else {
                throw Check.failed("The original or the neighboring-file check failed.")
            }
            removed = true
            guard wait(3, for: { selection()?.isEmpty == true }) else { throw Check.failed("The desktop selection did not return to empty.") }
        }
        if accessibilitySelection {
            guard unlocked, selection()?.isEmpty == true else { throw Check.unavailable("The desktop selection changed.") }
            var writable = DarwinBoolean(false)
            let selected = kAXSelectedAttribute as CFString
            let children = kAXSelectedChildrenAttribute as CFString
            let result: AXError
            if AXUIElementIsAttributeSettable(icon, selected, &writable) == .success && writable.boolValue {
                result = AXUIElementSetAttributeValue(icon, selected, kCFBooleanTrue)
            } else if AXUIElementIsAttributeSettable(group, children, &writable) == .success && writable.boolValue {
                result = AXUIElementSetAttributeValue(group, children, [icon] as CFArray)
            } else { throw Check.unavailable("Finder exposes no writable native selection for the generated desktop item.") }
            guard result == .success, wait(3, for: selectedFixture), !morph.isActive else {
                throw Check.failed("Finder did not confirm the exact generated desktop selection.")
            }
            try removeAndCheckSelection()
            print("MORPH_DESKTOP_SELECTION_AX selectedExactIcon=true morphStayedInBackground=true originalPreserved=true finalSelectionEmpty=true")
            return
        }
        // Finder can publish the accessibility node before it finishes arranging the desktop grid.
        var candidate: CGRect?, stableSince = ProcessInfo.processInfo.systemUptime
        guard wait(4, for: {
            let current = bounds(icon)
            if current != candidate { candidate = current; stableSince = ProcessInfo.processInfo.systemUptime }
            return current != nil && ProcessInfo.processInfo.systemUptime - stableSince >= 0.7
        }), let frame = candidate else { throw Check.unavailable("The generated desktop icon did not settle.") }
        let point = CGPoint(x: frame.midX, y: frame.midY)
        try JSONEncoder().encode(frame).write(to: harness.appendingPathComponent("fixture-frame"), options: .atomic)
        guard wait(5, for: { fm.fileExists(atPath: harness.appendingPathComponent("uncovered").path) &&
            desktopHit(icon, at: point, finder: finder.processIdentifier) }), selection()?.isEmpty == true else {
            _ = desktopHit(icon, at: point, finder: finder.processIdentifier, diagnose: true)
            throw Check.unavailable("The exact desktop icon was obscured or the desktop selection changed.")
        }
        let pointer = CGEvent(source: nil)?.location
        defer {
            if unlocked, let pointer, let current = CGEvent(source: nil)?.location, hypot(current.x - point.x, current.y - point.y) < 2 {
                CGWarpMouseCursorPosition(pointer)
            }
        }
        try click(at: point, button: .left)
        guard wait(3, for: { finder.isActive && selectedFixture() }) else { throw Check.failed("Finder did not select the fixture.") }
        guard desktopHit(icon, at: point, finder: finder.processIdentifier), !menuVisible(near: frame, finder: finder.processIdentifier)
        else { throw Check.unavailable("Desktop ownership changed before the secondary click.") }
        var needsDismiss = true
        defer { if needsDismiss && unlocked && finder.isActive && menuVisible(near: frame, finder: finder.processIdentifier) { dismissMenu() } }
        try click(at: point, button: .right)
        guard wait(3, for: { finder.isActive && menuVisible(near: frame, finder: finder.processIdentifier) }) else {
            throw Check.failed("Finder did not show a native context menu at the fixture.")
        }
        dismissMenu()
        guard wait(2, for: { !menuVisible(near: frame, finder: finder.processIdentifier) }), finder.isActive, !morph.isActive,
              selectedFixture() else { throw Check.failed("Menu dismissal or selection check failed.") }
        needsDismiss = false
        try removeAndCheckSelection()
        print("MORPH_DESKTOP_CONTEXT selectedExactIcon=true finderMenu=true dismissed=true finderFront=true originalPreserved=true finalSelectionEmpty=true")
    }

    static func main() {
        do { try run() }
        catch Check.unavailable(let reason) { print("MORPH_DESKTOP_CONTEXT_SKIP " + reason); exit(77) }
        catch { print("MORPH_DESKTOP_CONTEXT_FAILED", error); exit(1) }
    }
}
