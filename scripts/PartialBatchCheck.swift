// User-session regression for a real write failure after the first successful publication.
import AppKit
import Darwin

@MainActor enum PartialBatchCheck {
    static func readOnlyDestination(in folder: URL) throws -> FileHandle {
        let directory = folder.appendingPathComponent("Read only")
        let fd = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard fd >= 0 else { throw NativeDragError("Missing generated destination.") }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        var info = stat()
        guard fstat(fd, &info) == 0, info.st_uid == getuid(), (info.st_mode & 0o777) == 0o700,
              fchmod(fd, 0o500) == 0 else { throw NativeDragError("Could not prepare the read-only test folder.") }
        return handle
    }

    static func verifyAndRetry(app: NSRunningApplication, sender: NSRunningApplication, ring: CGWindowID, folder: URL,
                               inputs: [URL], outputs: [URL], original: Data, readOnly: FileHandle) async throws {
        let files = FileManager.default
        guard let bundle = app.bundleURL, try inputs.allSatisfy({ try Data(contentsOf: $0) == original }) else {
            throw NativeDragError("Generated input identity changed.")
        }
        let capture = folder.appendingPathComponent("Capture", isDirectory: true)
        try files.createDirectory(at: capture, withIntermediateDirectories: false)
        try await NativeDragTarget.captureWarning(app: app, sender: sender, ring: ring,
                                                  terms: ["Saved 1 of 2", "Harbor.heic", "write access"],
                                                  to: capture.appendingPathComponent("partial-save.png"))
        let first = outputs[0], second = outputs[1]
        guard BatchDragCheck.isFixturePNG(first), !files.fileExists(atPath: second.path),
              sender.isActive, NativeDragTarget.window(pid: app.processIdentifier, name: "Morph") == nil else {
            throw NativeDragError("Unexpected output, workbench or source focus at the partial receipt.")
        }
        let firstBytes = try Data(contentsOf: first)
        var before = stat()
        guard lstat(first.path, &before) == 0, fchmod(readOnly.fileDescriptor, 0o700) == 0 else {
            throw NativeDragError("Could not restore the generated destination for retry.")
        }
        print("Partial save: first PNG decoded, second absent, originals intact, source retained focus, workbench closed.")

        // The operator explicitly opens Activity only after observing the in-place warning.
        guard NativeDragTarget.unlocked(), sender.isActive, !app.isTerminated else { throw NativeDragError("Session changed before retry.") }
        let opened = try await NSWorkspace.shared.open([inputs[0]], withApplicationAt: bundle, configuration: NSWorkspace.OpenConfiguration())
        guard opened.processIdentifier == app.processIdentifier else { throw NativeDragError("Unexpected workbench process.") }
        let activationDeadline = ContinuousClock.now + .seconds(3)
        while !app.isActive, sender.isActive, NativeDragTarget.unlocked(), ContinuousClock.now < activationDeadline {
            try await Task.sleep(for: .milliseconds(60))
        }
        try await press("show-activity", in: app)
        _ = try await control("Morning.heic", in: app, role: kAXButtonRole)
        _ = try await control("Failed · 1 of 2 saved", in: app, role: kAXStaticTextRole)
        try await press("Retry remaining", in: app)
        _ = try await control("Completed · 2 of 2 saved", in: app, role: kAXStaticTextRole)
        var after = stat()
        guard lstat(first.path, &after) == 0, before.st_dev == after.st_dev, before.st_ino == after.st_ino,
              try Data(contentsOf: first) == firstBytes, BatchDragCheck.isFixturePNG(second),
              try inputs.allSatisfy({ try Data(contentsOf: $0) == original }) else {
            throw NativeDragError("Retry did not preserve the first publication and both sources.")
        }
        for output in outputs {
            let names = try files.contentsOfDirectory(atPath: output.deletingLastPathComponent().path)
            guard names.filter({ $0.hasSuffix(".png") }) == [output.lastPathComponent],
                  !names.contains(where: { $0.hasPrefix(".morph-") }) else {
                throw NativeDragError("Unexpected duplicate output or staging directory.")
            }
        }
        try await press("Done", in: app)
        print("Retry remaining: 2 of 2 saved. Both PNGs decoded. First inode and bytes unchanged, no duplicate or staging file.")
    }

    private static func attribute(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private static func press(_ label: String, in app: NSRunningApplication) async throws {
        let button = try await control(label, in: app, role: kAXButtonRole)
        guard NativeDragTarget.unlocked(), app.isActive, attribute(button, kAXEnabledAttribute) as? Bool == true,
              AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else {
            throw NativeDragError("Could not press the identified control: " + label)
        }
    }

    private static func control(_ label: String, in app: NSRunningApplication, role: String) async throws -> AXUIElement {
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.6)
        let deadline = ContinuousClock.now + .seconds(6)
        repeat {
            guard NativeDragTarget.unlocked(), !app.isTerminated, app.isActive else { throw NativeDragError("Workbench lost focus.") }
            let windows = attribute(root, kAXWindowsAttribute) as? [AXUIElement] ?? []
            var stack = windows.map { ($0, false) }
            var seen = Set<AXUIElement>(), matches = [AXUIElement]()
            while let (node, insideSheet) = stack.popLast(), seen.count < 400 {
                guard seen.insert(node).inserted else { continue }
                let nodeRole = attribute(node, kAXRoleAttribute) as? String
                guard !["AXMenuBar", "AXOutline", "AXBrowser"].contains(nodeRole) else { continue }
                let inActivity = insideSheet || nodeRole == kAXSheetRole
                if role == nodeRole, inActivity == (label != "show-activity") {
                    let keys = [kAXIdentifierAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXValueAttribute]
                    if keys.contains(where: { attribute(node, $0) as? String == label }) { matches.append(node) }
                }
                let children = attribute(node, kAXChildrenAttribute) as? [AXUIElement] ?? []
                stack += children.map { ($0, inActivity) }
            }
            if matches.count == 1 { return matches[0] }
            try await Task.sleep(for: .milliseconds(90))
        } while ContinuousClock.now < deadline
        throw NativeDragError("Could not identify a unique generated-workflow control: " + label)
    }
}
