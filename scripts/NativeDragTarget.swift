// Shared read-only checks for native Finder and AppKit drag acceptance.
import AppKit
import ScreenCaptureKit
import Vision

struct NativeDragError: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

@MainActor enum NativeDragTarget {
    static func unlocked() -> Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?[kCGSessionOnConsoleKey as String] as? Bool == true
            && session?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    static func window(pid: pid_t, name: String) -> CGRect? {
        let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, 0) as? [[String: Any]] ?? []
        guard
            let w = windows.first(where: {
                $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowName as String] as? String == name
            }),
            let bounds = w[kCGWindowBounds as String] as? [String: Any]
        else { return nil }
        return CGRect(dictionaryRepresentation: bounds as CFDictionary)
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private static func containingWindow(_ hit: AXUIElement) -> AXUIElement? {
        if attribute(hit, kAXRoleAttribute) as? String == "AXWindow" { return hit }
        if let raw = attribute(hit, kAXWindowAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() {
            return (raw as! AXUIElement)
        }
        var current = hit
        for _ in 0..<16 {
            guard let raw = attribute(current, kAXParentAttribute), CFGetTypeID(raw) == AXUIElementGetTypeID() else { break }
            current = raw as! AXUIElement
            if attribute(current, kAXRoleAttribute) as? String == "AXWindow" { return current }
        }
        return nil
    }

    private static func matches(_ element: AXUIElement, title: String, frame: CGRect) -> Bool {
        var origin = CGPoint.zero, size = CGSize.zero
        guard attribute(element, kAXTitleAttribute) as? String == title,
              let location = attribute(element, kAXPositionAttribute), CFGetTypeID(location) == AXValueGetTypeID(),
              let dimensions = attribute(element, kAXSizeAttribute), CFGetTypeID(dimensions) == AXValueGetTypeID(),
              AXValueGetValue(location as! AXValue, .cgPoint, &origin),
              AXValueGetValue(dimensions as! AXValue, .cgSize, &size) else { return false }
        return abs(origin.x - frame.minX) < 1 && abs(origin.y - frame.minY) < 1
            && abs(size.width - frame.width) < 1 && abs(size.height - frame.height) < 1
    }

    static func ownsPoint(_ point: CGPoint, pid: pid_t, name: String,
                          expectedWindow: AXUIElement? = nil, expectedNumber: CGWindowID? = nil) -> Bool {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let windows = CGWindowListCopyWindowInfo(options, 0) as? [[String: Any]] else { return false }
        let candidates = windows.filter {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid && $0[kCGWindowName as String] as? String == name
        }
        guard candidates.count == 1, let candidate = candidates.first,
              let number = candidate[kCGWindowNumber as String] as? CGWindowID,
              expectedNumber == nil || expectedNumber == number,
              let bounds = candidate[kCGWindowBounds as String] as? [String: Any],
              let frame = CGRect(dictionaryRepresentation: bounds as CFDictionary), frame.contains(point)
        else { return false }
        if let expectedWindow, !matches(expectedWindow, title: name, frame: frame) { return false }
        let top = windows.first { row in
            guard let bounds = row[kCGWindowBounds as String] as? [String: Any],
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary) else { return false }
            return rect.contains(point) && (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.05
        }
        if top?[kCGWindowNumber as String] as? CGWindowID == number { return true }
        // A drag image can obscure the compositor's top row. AppKit's hit test
        // ignores click-through windows. Translate from Quartz to AppKit coordinates.
        if let primary = NSScreen.screens.first {
            let location = CGPoint(x: point.x, y: primary.frame.maxY - point.y)
            if NSWindow.windowNumber(at: location, belowWindowWithWindowNumber: 0) == Int(number) { return true }
        }
        // The last fallback requires a real accessibility hit in the same window.
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(AXUIElementCreateSystemWide(), Float(point.x), Float(point.y), &hit) == .success,
              let hit, let window = containingWindow(hit) else { return false }
        var owner: pid_t = 0
        guard AXUIElementGetPid(window, &owner) == .success, owner == pid,
              matches(window, title: name, frame: frame) else { return false }
        return expectedWindow.map { CFEqual($0, window) } ?? true
    }

    static func aim(pid: pid_t) async throws -> (CGRect, CGPoint, CGWindowID) {
        let end = ContinuousClock.now + .seconds(6)
        while unlocked(), ContinuousClock.now < end {
            let share = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
            if let ring = share.windows.first(where: {
                $0.owningApplication?.processID == pid && $0.title == "Morph File Actions"
                    && $0.frame.size == CGSize(width: 360, height: 320)
            }) {
                let config = SCStreamConfiguration()
                config.width = 720
                config.height = 640
                config.showsCursor = false
                config.ignoreShadowsSingleWindow = true
                let frame = try await SCScreenshotManager.captureImage(
                    contentFilter: SCContentFilter(desktopIndependentWindow: ring), configuration: config)
                let request = VNRecognizeTextRequest()
                request.recognitionLevel = .accurate
                request.usesLanguageCorrection = false
                try VNImageRequestHandler(cgImage: frame).perform([request])
                let labels = (request.results ?? []).filter { $0.topCandidates(1).first?.string == "PNG" }
                if labels.count == 1 {
                    let box = labels[0].boundingBox
                    let rect = ring.frame
                    return (rect, CGPoint(x: rect.minX + box.midX * rect.width, y: rect.minY + (1 - box.midY) * rect.height), ring.windowID)
                }
            }
            try await Task.sleep(for: .milliseconds(80))
        }
        throw NativeDragError("The installed ring did not show exactly one PNG target.")
    }

}
