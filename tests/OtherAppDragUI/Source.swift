import AppKit
import UniformTypeIdentifiers

/// Independent AppKit sender. It has no Morph dependency, Automation or Accessibility access.
@MainActor
final class DragPad: NSView, NSDraggingSource, NSFilePromiseProviderDelegate {
    let kind: String
    let fixture: URL
    let log: (String) -> Void

    init(kind: String, fixture: URL, log: @escaping (String) -> Void) {
        self.kind = kind
        self.fixture = fixture
        self.log = log
        super.init(frame: .zero)
    }
    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.windowBackgroundColor.setFill()
        bounds.fill()
        let box = CGRect(x: bounds.midX - 130, y: bounds.midY - 37, width: 260, height: 74)
        NSColor.controlBackgroundColor.setFill()
        NSBezierPath(roundedRect: box, xRadius: 14, yRadius: 14).fill()
        let label = NSAttributedString(string: "Drag the synthetic " + kind,
            attributes: [.foregroundColor: NSColor.labelColor, .font: NSFont.systemFont(ofSize: 16, weight: .medium)])
        label.draw(at: CGPoint(x: box.midX - label.size().width / 2, y: box.midY - label.size().height / 2))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { log("pointer down on generated source") }
    override func mouseDragged(with event: NSEvent) {
        log("pointer dragged on generated source")
        let writers: [NSPasteboardWriting]
        switch kind {
        case "file": writers = [fixture as NSURL]
        case "partial":
            let folder = fixture.deletingLastPathComponent()
            writers = ["Morning.heic", "Read only/Harbor.heic"].map { folder.appendingPathComponent($0) as NSURL }
        case "batch":
            writers = (1...161).map { fixture.deletingLastPathComponent().appendingPathComponent("Batch-\($0).heic") as NSURL }
        case "promise": writers = [NSFilePromiseProvider(fileType: UTType.heic.identifier, delegate: self)]
        default: writers = ["Synthetic text, no file URL" as NSString]
        }
        let origin = convert(event.locationInWindow, from: nil)
        let image = NSImage(systemSymbolName: "doc.fill", accessibilityDescription: nil)!
        let items = writers.map { writer in
            let item = NSDraggingItem(pasteboardWriter: writer)
            item.setDraggingFrame(CGRect(origin: origin, size: CGSize(width: 32, height: 36)), contents: image)
            return item
        }
        let session = beginDraggingSession(with: items, event: event, source: self)
        session.animatesToStartingPositionsOnCancelOrFail = false
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        .copy
    }
    func ignoreModifierKeys(for session: NSDraggingSession) -> Bool { true }
    func draggingSession(_ session: NSDraggingSession, willBeginAt screenPoint: NSPoint) {
        log("began kind=\(kind) fileURL=\(session.draggingPasteboard.availableType(from: [.fileURL]) != nil)")
    }
    func draggingSession(_ session: NSDraggingSession, endedAt screenPoint: NSPoint, operation: NSDragOperation) {
        log("ended operation=\(operation.rawValue)")
    }
    nonisolated func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, fileNameForType fileType: String) -> String {
        "Unmaterialized.heic"
    }
    nonisolated func filePromiseProvider(_ filePromiseProvider: NSFilePromiseProvider, writePromiseTo url: URL,
                                        completionHandler: @escaping (Error?) -> Void) {
        completionHandler(CocoaError(.userCancelled))
    }
}

@MainActor
final class SourceDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    var window: NSWindow?
    let staging = ProcessInfo.processInfo.environment["MORPH_SOURCE_ROOT"] ?? ""
    let kind = ProcessInfo.processInfo.environment["MORPH_SOURCE_KIND"] ?? ""
    let mode = ProcessInfo.processInfo.environment["MORPH_SOURCE_MODE"] ?? ""
    lazy var root = URL(fileURLWithPath: staging, isDirectory: true)
    lazy var report = root.appendingPathComponent("sender-" + kind + "-" + mode + ".txt")

    func log(_ line: String) {
        if !FileManager.default.fileExists(atPath: report.path) { FileManager.default.createFile(atPath: report.path, contents: nil) }
        guard let file = try? FileHandle(forWritingTo: report) else { return }
        defer { try? file.close() }
        _ = try? file.seekToEnd()
        try? file.write(contentsOf: Data((line + "\n").utf8))
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        guard !staging.isEmpty, ["file", "batch", "partial", "promise", "text"].contains(kind),
              ["window", "full", "repeat"].contains(mode) else { NSApp.terminate(nil); return }
        let window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 660, height: 430),
            styleMask: [.titled, .closable, .resizable, .miniaturizable], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.title = "Morph Drag Lab"
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        window.contentView = DragPad(kind: kind, fixture: root.appendingPathComponent("Sample.heic")) { [weak self] in self?.log($0) }
        self.window = window
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // Also close the fixture if the independent runner stops on an interruption.
        let marker = root.appendingPathComponent("run.active")
        let timer = Timer(timeInterval: 0.4, repeats: true) { _ in
            guard !FileManager.default.fileExists(atPath: marker.path) else { return }
            MainActor.assumeIsolated { NSApp.terminate(nil) }
        }
        RunLoop.main.add(timer, forMode: .common)
        log("window ready")
        if mode == "full" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { window.toggleFullScreen(nil) }
        }
    }
    func windowDidEnterFullScreen(_ notification: Notification) { log("native full screen entered") }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
}

let app = NSApplication.shared
let delegate = SourceDelegate()
app.setActivationPolicy(.regular)
app.delegate = delegate
app.run()
