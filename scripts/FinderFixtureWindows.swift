// Operator-side cleanup for a single Finder QA invocation. Uses existing accessibility access.
import AppKit
import ApplicationServices

private struct FileIdentity: Equatable {
    let device: dev_t
    let inode: ino_t

    init?(_ url: URL, kind: mode_t) {
        var info = stat()
        guard lstat(url.path, &info) == 0, info.st_mode & S_IFMT == kind,
              info.st_uid == getuid() else { return nil }
        device = info.st_dev
        inode = info.st_ino
    }

    func matchesBytes(at url: URL, expected: Data) -> Bool {
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | O_NONBLOCK)
        guard descriptor >= 0 else { return false }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_dev == device, info.st_ino == inode,
              info.st_mode & S_IFMT == S_IFREG, info.st_size == expected.count else { return false }
        return (try? file.read(upToCount: expected.count + 1)) == expected
    }
}

struct FinderFixtureFile {
    let source: URL
    let folder: URL
    private let fileIdentity: FileIdentity
    private let folderIdentity: FileIdentity
    private let expected: Data

    init?(_ input: URL, expected: Data) {
        let temporary = FileManager.default.temporaryDirectory.resolvingSymlinksInPath()
        let folder = input.deletingLastPathComponent().standardizedFileURL
        let folderName = folder.lastPathComponent
        let token = String(folderName.suffix(8))
        guard token.range(of: "^[A-F0-9]{8}$", options: .regularExpression) != nil else { return nil }
        let parent = folder.deletingLastPathComponent()
        if folderName == "Morph Keys QA " + token {
            guard parent.resolvingSymlinksInPath().path == temporary.path,
                  input.lastPathComponent == "Morph keys " + token + ".heic" else { return nil }
        } else {
            guard ["Morph Ring QA " + token, "Morph Peer QA " + token].contains(folderName),
                  input.lastPathComponent == "Morph test " + token + ".heic",
                  parent.lastPathComponent.range(of: "^Morph-Finder-QA\\.[A-Za-z0-9]{8}$", options: .regularExpression) != nil,
                  parent.deletingLastPathComponent().resolvingSymlinksInPath().path == temporary.path,
                  FileIdentity(parent, kind: S_IFDIR) != nil else { return nil }
        }
        guard let fileIdentity = FileIdentity(input, kind: S_IFREG),
              let folderIdentity = FileIdentity(folder, kind: S_IFDIR),
              fileIdentity.matchesBytes(at: input, expected: expected) else { return nil }
        self.source = input.resolvingSymlinksInPath()
        self.folder = folder.resolvingSymlinksInPath()
        self.expected = expected
        self.fileIdentity = fileIdentity
        self.folderIdentity = folderIdentity
    }

    var isIntact: Bool {
        FileIdentity(folder, kind: S_IFDIR) == folderIdentity && fileIdentity.matchesBytes(at: source, expected: expected)
    }
}

private final class CreatedFinderWindows {
    // The AX observer source is attached only to the main run loop.
    var windows = Set<AXUIElement>()
}

@MainActor final class FinderFixtureWindows {
    private let finder: NSRunningApplication
    private let application: AXUIElement
    private let originalWindows: Set<AXUIElement>
    private let originalWindowNumbers: Set<CGWindowID>?
    private let created: CreatedFinderWindows
    private let observer: AXObserver
    private let previous: NSRunningApplication?
    private let fixtures: [FinderFixtureFile]

    init?(_ sources: [URL], expected: Data) {
        let fixtures = sources.compactMap { FinderFixtureFile($0, expected: expected) }
        guard !fixtures.isEmpty, fixtures.count == sources.count, AXIsProcessTrusted(), Self.unlocked,
              let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else { return nil }
        let application = AXUIElementCreateApplication(finder.processIdentifier)
        AXUIElementSetMessagingTimeout(application, 1)
        // Store only Finder's opaque window handles. Never inspect a preexisting window's contents.
        guard let windows = Self.get(application, kAXWindowsAttribute) as? [AXUIElement] else { return nil }
        let created = CreatedFinderWindows()
        var newObserver: AXObserver?
        guard AXObserverCreate(finder.processIdentifier, { _, window, _, pointer in
            guard let pointer else { return }
            Unmanaged<CreatedFinderWindows>.fromOpaque(pointer).takeUnretainedValue().windows.insert(window)
        }, &newObserver) == .success, let observer = newObserver,
              AXObserverAddNotification(observer, application, kAXWindowCreatedNotification as CFString,
                                        Unmanaged.passUnretained(created).toOpaque()) == .success else { return nil }
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        self.finder = finder
        self.application = application
        self.originalWindows = Set(windows)
        self.originalWindowNumbers = Self.windowRows(finder.processIdentifier).map {
            Set($0.compactMap { $0[kCGWindowNumber as String] as? CGWindowID })
        }
        self.created = created
        self.observer = observer
        self.previous = NSWorkspace.shared.frontmostApplication
        self.fixtures = fixtures
    }

    isolated deinit {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(observer), .commonModes)
        AXObserverRemoveNotification(observer, application, kAXWindowCreatedNotification as CFString)
    }

    private static var unlocked: Bool {
        let session = CGSessionCopyCurrentDictionary() as? [String: Any]
        return session?[kCGSessionOnConsoleKey as String] as? Bool == true && session?["CGSSessionScreenIsLocked"] as? Bool != true
    }

    private static func get(_ element: AXUIElement, _ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, key as CFString, &value) == .success ? value : nil
    }

    private static func element(_ value: CFTypeRef?) -> AXUIElement? {
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private static func fileURL(_ value: CFTypeRef?) -> URL? {
        let url = value as? URL ?? (value as? String).flatMap(URL.init(string:))
        guard let url, url.isFileURL else { return nil }
        return ((url as NSURL).filePathURL ?? url).standardizedFileURL.resolvingSymlinksInPath()
    }

    private static func windowRows(_ pid: pid_t) -> [[String: Any]]? {
        (CGWindowListCopyWindowInfo(.optionAll, .zero) as? [[String: Any]])?.filter {
            $0[kCGWindowOwnerPID as String] as? pid_t == pid
        }
    }

    /// AppKit can deliver the new window before the AX observer's notification.
    /// Match both its bounds and generated title to a WindowServer ID absent at entry.
    private func newWindowNumber(_ window: AXUIElement) -> CGWindowID? {
        guard !originalWindows.contains(window), let originalWindowNumbers,
              let title = Self.get(window, kAXTitleAttribute) as? String,
              fixtures.contains(where: { $0.folder.lastPathComponent == title }),
              let position = Self.get(window, kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let size = Self.get(window, kAXSizeAttribute), CFGetTypeID(size) == AXValueGetTypeID(),
              let rows = Self.windowRows(finder.processIdentifier) else { return nil }
        var origin = CGPoint.zero, extent = CGSize.zero
        guard AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(size as! AXValue, .cgSize, &extent) else { return nil }
        let matches = rows.compactMap { row -> CGWindowID? in
            guard row[kCGWindowName as String] as? String == title,
                  let bounds = row[kCGWindowBounds as String] as? [String: Any],
                  CGRect(dictionaryRepresentation: bounds as CFDictionary) == CGRect(origin: origin, size: extent)
            else { return nil }
            return row[kCGWindowNumber as String] as? CGWindowID
        }
        guard matches.count == 1, let number = matches.first, !originalWindowNumbers.contains(number) else { return nil }
        return number
    }

    private func focusedWindow() -> AXUIElement? {
        guard Self.unlocked, finder.isActive, !finder.isHidden, !finder.isTerminated,
              let window = Self.element(Self.get(application, kAXFocusedWindowAttribute)),
              !originalWindows.contains(window), created.windows.contains(window) || newWindowNumber(window) != nil,
              Self.get(window, kAXSubroleAttribute) as? String == "AXStandardWindow",
              Self.get(window, kAXMinimizedAttribute) as? Bool == false else { return nil }
        return window
    }

    private func displays(_ fixture: FinderFixtureFile, in window: AXUIElement) -> Bool {
        if Self.fileURL(Self.get(window, kAXDocumentAttribute))?.path == fixture.folder.path { return true }
        var pending = [window], visited = Set<AXUIElement>()
        while let item = pending.popLast(), visited.count < 350 {
            guard visited.insert(item).inserted else { continue }
            let role = Self.get(item, kAXRoleAttribute) as? String
            if role == "AXImage", Self.get(item, "AXFilename") as? String == fixture.source.lastPathComponent,
               Self.fileURL(Self.get(item, kAXURLAttribute))?.path == fixture.source.path { return true }
            if ["AXOutline", "AXToolbar", "AXMenu", "AXTabGroup"].contains(role) ||
                Self.get(item, kAXIdentifierAttribute) as? String == "Sidebar" { continue }
            pending += Self.get(item, kAXChildrenAttribute) as? [AXUIElement] ?? []
        }
        return false
    }

    /// Finder can open a selected file's parent behind the foreground app. Only
    /// raise a newly created window if its contents still identify our fixture.
    func raiseGeneratedWindow(for source: URL) -> Bool {
        let url = source.standardizedFileURL.resolvingSymlinksInPath()
        guard Self.unlocked, !finder.isTerminated,
              let fixture = fixtures.first(where: { $0.source.path == url.path }), fixture.isIntact,
              let windows = Self.get(application, kAXWindowsAttribute) as? [AXUIElement],
              let front = NSWorkspace.shared.frontmostApplication, front == finder || front == previous else { return false }
        let matches = windows.filter { window in
            !originalWindows.contains(window) && Self.get(window, kAXTitleAttribute) as? String == fixture.folder.lastPathComponent &&
                Self.get(window, kAXMinimizedAttribute) as? Bool == false && newWindowNumber(window) != nil &&
                displays(fixture, in: window)
        }
        guard matches.count == 1, let window = matches.first else { return false }
        if !finder.isActive, !finder.activate(options: []) { return false }
        return AXUIElementPerformAction(window, kAXRaiseAction as CFString) == .success
    }

    private func commands(in window: AXUIElement, menu title: String, named names: Set<String>) -> [String: (enabled: Bool, key: String)] {
        guard focusedWindow() == window, let bar = Self.element(Self.get(application, kAXMenuBarAttribute)),
              let menus = Self.get(bar, kAXChildrenAttribute) as? [AXUIElement],
              let item = menus.first(where: { Self.get($0, kAXTitleAttribute) as? String == title }),
              AXUIElementPerformAction(item, kAXPressAction as CFString) == .success else { return [:] }
        Thread.sleep(forTimeInterval: 0.06)
        let submenu = (Self.get(item, kAXChildrenAttribute) as? [AXUIElement])?.first
        defer { _ = AXUIElementPerformAction(submenu ?? item, kAXCancelAction as CFString) }
        guard let menu = submenu else { return [:] }
        var result: [String: (Bool, String)] = [:]
        for item in Self.get(menu, kAXChildrenAttribute) as? [AXUIElement] ?? [] {
            guard let name = Self.get(item, kAXTitleAttribute) as? String, names.contains(name),
                  let enabled = Self.get(item, kAXEnabledAttribute) as? Bool else { continue }
            guard result[name] == nil else { return [:] }
            result[name] = (enabled, (Self.get(item, kAXMenuItemCmdCharAttribute) as? String ?? "").lowercased())
        }
        return result
    }

    // Finder omits AXTabGroup entirely when a window has a single hidden tab.
    private func hiddenSingleTab(_ window: AXUIElement) -> Bool {
        guard commands(in: window, menu: "View", named: ["Show Tab Bar"])["Show Tab Bar"]?.enabled == true else { return false }
        let tabCommands: Set<String> = ["Show Previous Tab", "Show Next Tab", "Move Tab to New Window"]
        let tabs = commands(in: window, menu: "Window", named: tabCommands)
        guard tabCommands.allSatisfy({ tabs[$0]?.enabled == false }) else { return false }
        let file = commands(in: window, menu: "File", named: ["Close Window", "Close Tab"])
        return file["Close Window"]?.enabled == true && file["Close Window"]?.key == "w" && file["Close Tab"]?.enabled != true
    }

    private func singleTab(_ window: AXUIElement) -> Bool {
        var pending = [window], visited = Set<AXUIElement>()
        var tabGroups = 0
        while let item = pending.popLast() {
            guard visited.count < 200 else { return false }
            guard visited.insert(item).inserted else { continue }
            guard let role = Self.get(item, kAXRoleAttribute) as? String else { return false }
            if ["AXSheet", "AXDialog", "AXDrawer"].contains(role) { return false }
            if role == "AXTabGroup" {
                guard let tabs = Self.get(item, kAXTabsAttribute) as? [AXUIElement], tabs.count == 1 else { return false }
                tabGroups += 1
                continue
            }
            if Self.get(item, kAXSubroleAttribute) as? String == "AXTabButton" { return false }
            if ["AXScrollArea", "AXOutline", "AXTable", "AXList", "AXButton", "AXImage", "AXToolbar", "AXStaticText"].contains(role) { continue }
            var raw: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(item, kAXChildrenAttribute as CFString, &raw)
            if result == .noValue || result == .attributeUnsupported { continue }
            guard result == .success, let children = raw as? [AXUIElement] else { return false }
            pending += children
        }
        return tabGroups == 1 || (tabGroups == 0 && hiddenSingleTab(window))
    }

    func finish() {
        var closed = 0
        for fixture in fixtures {
            func focusedFixture() -> AXUIElement? {
                guard let window = focusedWindow(), Self.get(window, kAXTitleAttribute) as? String == fixture.folder.lastPathComponent,
                      fixture.isIntact, displays(fixture, in: window) else { return nil }
                return window
            }
            if focusedFixture() == nil {
                guard raiseGeneratedWindow(for: fixture.source) else { continue }
                let deadline = Date().addingTimeInterval(1.2)
                while Self.unlocked, Date() < deadline, focusedFixture() == nil {
                    RunLoop.current.run(until: Date().addingTimeInterval(0.05))
                }
            }
            guard let window = focusedFixture(), singleTab(window) else { continue }
            let history = commands(in: window, menu: "Go", named: ["Back", "Forward"])
            guard history["Back"]?.enabled == false, history["Forward"]?.enabled == false,
                  let button = Self.element(Self.get(window, kAXCloseButtonAttribute)),
                  Self.get(button, kAXSubroleAttribute) as? String == "AXCloseButton",
                  Self.get(button, kAXEnabledAttribute) as? Bool == true,
                  focusedWindow() == window, fixture.isIntact, displays(fixture, in: window),
                  AXUIElementPerformAction(button, kAXPressAction as CFString) == .success else { break }
            let end = Date().addingTimeInterval(0.6)
            while Date() < end, (Self.get(application, kAXWindowsAttribute) as? [AXUIElement])?.contains(window) == true {
                Thread.sleep(forTimeInterval: 0.03)
            }
            guard (Self.get(application, kAXWindowsAttribute) as? [AXUIElement])?.contains(window) == false else { break }
            closed += 1
        }
        if Self.unlocked, finder.isActive, let previous, previous != finder, !previous.isHidden, !previous.isTerminated {
            _ = previous.activate(options: [])
        }
        print("MORPH_FIXTURE_WINDOWS closed=\(closed) expected=\(fixtures.count)")
        if closed < fixtures.count { reportRemainingFixtureWindows() }
    }

    /// Keep positive creation evidence if Finder changed focus before normal cleanup.
    /// Only report our fixture and its unique on-screen window number.
    private func reportRemainingFixtureWindows() {
        guard Self.unlocked, !finder.isTerminated,
              let live = Self.get(application, kAXWindowsAttribute) as? [AXUIElement]
        else { return }
        for window in live where !originalWindows.contains(window) {
            guard let number = newWindowNumber(window), let title = Self.get(window, kAXTitleAttribute) as? String,
                  let fixture = fixtures.first(where: { $0.folder.lastPathComponent == title }),
                  fixture.isIntact, displays(fixture, in: window) else { continue }
            print("MORPH_FIXTURE_WINDOW stillOpen=\(number) folder=\(title) newWindowServerID=true")
        }
    }
}

#if MORPH_FINDER_DRAG_OPERATOR
@main enum FixtureDragOperator {
    @MainActor static func main() throws {
        let args = Array(CommandLine.arguments.dropFirst())
        guard let split = args.firstIndex(of: "--"), (1...2).contains(split) else { exit(2) }
        let sources = args[..<split].map { URL(fileURLWithPath: $0) }
        let original = try Data(contentsOf: URL(fileURLWithPath: "tests/fixtures/red-white-64x32.heic"))
        let cleanup = FinderFixtureWindows(sources, expected: original)
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/usr/bin/xcodebuild")
        child.arguments = Array(args.dropFirst(split + 1))
        try child.run()
        while child.isRunning { RunLoop.current.run(until: Date().addingTimeInterval(0.1)) }
        child.waitUntilExit()
        cleanup?.finish()
        exit(child.terminationStatus)
    }
}
#endif
