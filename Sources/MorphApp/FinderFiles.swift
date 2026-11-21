import AppKit

/// The Services and menu-bar drop routes both accept the URLs supplied by Finder.
enum FinderFiles {
    static func urls(from pasteboard: NSPasteboard) -> [URL] {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [.urlReadingFileURLsOnly: true]
        if let urls = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL],
           !urls.isEmpty {
            return urls.filter(\.isFileURL)
        }
        let paths = pasteboard.propertyList(forType: .init("NSFilenamesPboardType")) as? [String] ?? []
        return paths.filter { $0.hasPrefix("/") }.map { URL(fileURLWithPath: $0) }
    }
}

@MainActor
final class StatusDropTarget: NSView {
    var receive: (([URL]) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        registerForDraggedTypes([.fileURL])
        setAccessibilityElement(false) // The status button provides the accessible action.
    }

    required init?(coder: NSCoder) { nil }

    override func mouseDown(with event: NSEvent) {
        superview?.mouseDown(with: event)
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let allowed = sender.draggingSourceOperationMask.contains(.copy)
            && sender.draggingPasteboard.availableType(from: [.fileURL]) != nil
        (superview as? NSButton)?.highlight(allowed)
        return allowed ? .copy : []
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        (superview as? NSButton)?.highlight(false)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        (superview as? NSButton)?.highlight(false)
        let urls = FinderFiles.urls(from: sender.draggingPasteboard)
        guard !urls.isEmpty, let receive else { return false }
        receive(urls)
        return true
    }
}
