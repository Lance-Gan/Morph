import AppKit
import Carbon

enum FinderRingChord: String, CaseIterable {
    case controlCommandM = "⌃⌘M", controlOptionM = "⌃⌥M", controlCommandR = "⌃⌘R"
    var key: UInt32 { UInt32(self == .controlCommandR ? kVK_ANSI_R : kVK_ANSI_M) }
    var modifiers: UInt32 { UInt32(controlKey | (self == .controlOptionM ? optionKey : cmdKey)) }
}

/// Reserve a single chord only while Finder owns the keyboard. Selection is read on explicit invocation.
@MainActor
final class FinderOverlayShortcut {
    private static let signature: OSType = 0x4D6F7270 // Morp
    private let onSelection: ([URL], CGPoint) -> Void
    private let onFailure: (String, CGPoint) -> Void
    private var observer: NSObjectProtocol?
    private var eventHandler: EventHandlerRef?
    private var hotKey: EventHotKeyRef?
    private var readTask: Task<[URL], Error>?
    private var generation = 0
    private var reportedConflict = false
    private var chord = FinderRingChord.controlCommandM

    func setChord(_ next: FinderRingChord) {
        guard chord != next else { return }
        setFinderActive(false)
        chord = next
        reportedConflict = false
        if eventHandler != nil { setFinderActive(frontmostFinder != nil) }
    }

    init(onSelection: @escaping ([URL], CGPoint) -> Void, onFailure: @escaping (String, CGPoint) -> Void) {
        self.onSelection = onSelection
        self.onFailure = onFailure
    }

    func start() {
        guard eventHandler == nil else { return }
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let result = InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            guard let event, let context else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let status = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                                           EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            return MainActor.assumeIsolated {
                guard status == noErr, key.signature == FinderOverlayShortcut.signature, key.id == 1 else {
                    return OSStatus(eventNotHandledErr)
                }
                Unmanaged<FinderOverlayShortcut>.fromOpaque(context).takeUnretainedValue().pressed()
                return noErr
            }
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &eventHandler)
        guard result == noErr else {
            onFailure("Use Finder › Services › Show Morph Ring. The ring shortcut is unavailable.", NSEvent.mouseLocation)
            return
        }
        observer = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification,
            object: nil, queue: .main) { [weak self] note in
                let isFinder = (note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier == "com.apple.finder"
                MainActor.assumeIsolated { self?.setFinderActive(isFinder) }
            }
        setFinderActive(frontmostFinder != nil)
    }

    func stop() {
        if let observer { NSWorkspace.shared.notificationCenter.removeObserver(observer) }
        observer = nil
        setFinderActive(false)
        if let eventHandler { RemoveEventHandler(eventHandler) }
        eventHandler = nil
    }

    isolated deinit { stop() }

    private var frontmostFinder: NSRunningApplication? {
        let app = NSWorkspace.shared.frontmostApplication
        return app?.bundleIdentifier == "com.apple.finder" ? app : nil
    }

    private func setFinderActive(_ active: Bool) {
        guard active else {
            generation += 1
            readTask?.cancel()
            readTask = nil
            if let hotKey { UnregisterEventHotKey(hotKey) }
            hotKey = nil
            return
        }
        guard hotKey == nil else { return }
        let result = RegisterEventHotKey(chord.key, chord.modifiers,
                                         EventHotKeyID(signature: Self.signature, id: 1),
                                         GetApplicationEventTarget(), UInt32(kEventHotKeyExclusive), &hotKey)
        if result != noErr, !reportedConflict {
            reportedConflict = true
            onFailure("\(chord.rawValue) is unavailable. Use Finder › Services › Show Morph Ring.", NSEvent.mouseLocation)
        }
    }

    private func pressed() {
        guard let finder = frontmostFinder, readTask == nil else { return }
        let point = NSEvent.mouseLocation
        let epoch = generation
        let pid = finder.processIdentifier
        let request = Task.detached(priority: .userInitiated) { try FinderSelectionReader.read(process: pid) }
        readTask = request
        Task { [weak self] in
            let result = await request.result
            guard let self, self.generation == epoch else { return }
            self.readTask = nil
            guard self.frontmostFinder?.processIdentifier == pid else { return }
            switch result {
            case .success(let urls): self.onSelection(urls, point)
            case .failure(let error): self.onFailure(error.localizedDescription, point)
            }
        }
    }
}

/// Finder.sdef declares application.selection ('sele') and item.URL ('pURL').
/// Send only 'core/getd', targeting the already-running Finder PID.
enum FinderSelectionReader {
    enum Failure: LocalizedError {
        case empty, selection, permission, timeout
        var errorDescription: String? {
            switch self {
            case .empty: "Select a file in Finder, then use the ring shortcut."
            case .selection: "Finder could not share this selection. Use Finder › Services › Show Morph Ring."
            case .permission: "Allow Finder under Privacy & Security › Automation, or use Finder › Services › Show Morph Ring."
            case .timeout: "Finder took too long to reply. Try again or use Finder › Services › Show Morph Ring."
            }
        }
    }

    static func read(process: pid_t) throws -> [URL] {
        let target = NSAppleEventDescriptor(processIdentifier: process)
        let permitted = AEDeterminePermissionToAutomateTarget(target.aeDesc, AEEventClass(kAECoreSuite), AEEventID(kAEGetData), true)
        guard permitted == noErr else { throw failure(for: permitted) }
        try Task.checkCancellation()
        return try selectedURLs { try get($0, from: target) }
    }

    static func selectedURLs(getProperty: (NSAppleEventDescriptor) throws -> NSAppleEventDescriptor) throws -> [URL] {
        let selection = try getProperty(property(0x73656C65, of: .null()))
        guard selection.descriptorType == typeAEList else { throw Failure.selection }
        guard selection.numberOfItems > 0 else { throw Failure.empty }
        var urls: [URL] = []
        // A single ambiguous member must not silently convert an incomplete selection.
        for index in 1...selection.numberOfItems {
            try Task.checkCancellation()
            guard let item = selection.atIndex(index) else { throw Failure.selection }
            if let url = localURL(in: item) {
                urls.append(url)
            } else {
                let value = try getProperty(property(0x7055524C, of: item))
                guard let url = localURL(in: value) else { throw Failure.selection }
                urls.append(url)
            }
        }
        return urls
    }

    static func localURL(in descriptor: NSAppleEventDescriptor) -> URL? {
        let url: URL?
        switch descriptor.descriptorType {
        case typeFileURL, typeAlias:
            url = descriptor.fileURLValue
        case typeUnicodeText, typeUTF8Text, typeChar:
            url = descriptor.stringValue.flatMap { URL(string: $0) }
        default: return nil
        }
        guard let url, url.isFileURL, ["", "localhost"].contains(url.host?.lowercased() ?? ""), url.path.hasPrefix("/"),
              url.user == nil, url.password == nil, url.port == nil, url.query == nil, url.fragment == nil else { return nil }
        return url
    }

    private static func property(_ code: OSType, of container: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let record = NSAppleEventDescriptor.record()
        record.setDescriptor(.init(typeCode: OSType(typeProperty)), forKeyword: AEKeyword(keyAEDesiredClass))
        record.setDescriptor(container, forKeyword: AEKeyword(keyAEContainer))
        record.setDescriptor(.init(enumCode: OSType(formPropertyID)), forKeyword: AEKeyword(keyAEKeyForm))
        record.setDescriptor(.init(typeCode: code), forKeyword: AEKeyword(keyAEKeyData))
        guard let object = record.coerce(toDescriptorType: DescType(typeObjectSpecifier)) else { throw Failure.selection }
        return object
    }

    private static func get(_ object: NSAppleEventDescriptor, from target: NSAppleEventDescriptor) throws -> NSAppleEventDescriptor {
        let event = NSAppleEventDescriptor(eventClass: AEEventClass(kAECoreSuite), eventID: AEEventID(kAEGetData),
                                           targetDescriptor: target, returnID: AEReturnID(kAutoGenerateReturnID),
                                           transactionID: AETransactionID(kAnyTransactionID))
        event.setParam(object, forKeyword: AEKeyword(keyDirectObject))
        let reply: NSAppleEventDescriptor
        do {
            reply = try event.sendEvent(options: [.waitForReply, .neverInteract], timeout: 3)
        } catch {
            throw failure(for: OSStatus(clamping: (error as NSError).code))
        }
        let code = reply.paramDescriptor(forKeyword: AEKeyword(keyErrorNumber))?.int32Value ?? noErr
        guard code == noErr else { throw failure(for: code) }
        guard let value = reply.paramDescriptor(forKeyword: AEKeyword(keyDirectObject)) else { throw Failure.selection }
        return value
    }

    private static func failure(for status: OSStatus) -> Failure {
        switch Int(status) {
        case errAEEventNotPermitted, errAEEventWouldRequireUserConsent: .permission
        case errAETimeout: .timeout
        default: .selection
        }
    }
}
