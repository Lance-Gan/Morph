// Operate only a synthetic document opened by the independently running ephemeral Release.
import AppKit
import ApplicationServices
import Darwin
import ImageIO

struct Stop: LocalizedError {
  let reason: String
  var errorDescription: String? { reason }
}
func attr(_ e: AXUIElement, _ key: String) -> CFTypeRef? {
  var result: CFTypeRef?
  return AXUIElementCopyAttributeValue(e, key as CFString, &result) == .success ? result : nil
}
func str(_ e: AXUIElement, _ k: String) -> String { attr(e, k) as? String ?? "" }
func children(_ e: AXUIElement) -> [AXUIElement] {
  attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? []
}
func label(_ e: AXUIElement) -> [String] {
  [
    kAXTitleAttribute, kAXDescriptionAttribute, kAXIdentifierAttribute,
    kAXPlaceholderValueAttribute, kAXValueAttribute,
  ].map {
    str(e, $0)
  }
}
func unlocked() -> Bool {
  let state = CGSessionCopyCurrentDictionary() as? [String: Any]
  return state?[kCGSessionOnConsoleKey as String] as? Bool == true
    && state?["CGSSessionScreenIsLocked"] as? Bool != true
}
@main enum Driver {
  @MainActor static func main() async {
    do { try await run() } catch {
      print("Native workbench guard: " + error.localizedDescription)
      exit(1)
    }
  }
  @MainActor static func run() async throws {
    let args = CommandLine.arguments
    guard args.count == 4, unlocked(), AXIsProcessTrusted(), CGPreflightPostEventAccess(),
      CGPreflightScreenCaptureAccess()
    else { throw Stop(reason: "Existing desktop access required") }
    let directory = URL(fileURLWithPath: args[1], isDirectory: true).resolvingSymlinksInPath()
    let bundle = URL(fileURLWithPath: args[2], isDirectory: true).resolvingSymlinksInPath()
    guard directory.lastPathComponent.hasPrefix("Morph-Advanced-QA."),
      directory.deletingLastPathComponent().path
        == FileManager.default.temporaryDirectory.resolvingSymlinksInPath().path,
      NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local").count == 1,
      let app = NSRunningApplication.runningApplications(withBundleIdentifier: "app.morph.local")
        .first, app.bundleURL?.resolvingSymlinksInPath().path == bundle.path
    else { throw Stop(reason: "Wrong QA process or fixture") }
    let pid = app.processIdentifier
    let process = Process()
    let pipe = Pipe()
    process.executableURL = URL(fileURLWithPath: "/bin/ps")
    process.arguments = ["-ww", "-p", String(pid), "-o", "command="]
    process.standardOutput = pipe
    try process.run()
    process.waitUntilExit()
    guard
      String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).split(
        whereSeparator: { $0.isWhitespace }).contains("--morph-ephemeral-workflow")
    else { throw Stop(reason: "Expected ephemeral process") }
    try Data(String(pid).utf8).write(
      to: directory.appendingPathComponent("tested-pid"), options: .withoutOverwriting)
    let slide = args[3] == "slides"
    let settings = args[3] == "settings"
    guard slide || settings || args[3] == "media" else { throw Stop(reason: "Unknown scenario") }
    let filename = slide ? "Coastal measurements.docx" : "Coastal contours.png"
    let input = directory.appendingPathComponent(filename)
    let bytes = try Data(contentsOf: input)
    guard
      bytes == (try Data(contentsOf: URL(fileURLWithPath: "tests/fixtures/advanced/" + filename)))
    else { throw Stop(reason: "Unrecognized fixture") }
    let previous = NSWorkspace.shared.frontmostApplication
    defer {
      if unlocked(), let previous, previous.processIdentifier != pid, !previous.isHidden,
        !previous.isTerminated, NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
      {
        _ = previous.activate(options: [])
      }
    }
    let config = NSWorkspace.OpenConfiguration()
    config.activates = true
    let actual = try await NSWorkspace.shared.open(
      [input], withApplicationAt: bundle, configuration: config)
    guard actual.processIdentifier == pid else { throw Stop(reason: "Wrong activated process") }
    let ax = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(ax, 0.6)
    func ensure() throws {
      guard unlocked(), !app.isTerminated,
        NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
      else { throw Stop(reason: "Target is no longer foreground") }
    }
    func nodes() -> [AXUIElement] {
      var stack = attr(ax, kAXWindowsAttribute) as? [AXUIElement] ?? []
      if let focused = attr(ax, kAXFocusedUIElementAttribute),
        CFGetTypeID(focused) == AXUIElementGetTypeID()
      {
        stack.append(focused as! AXUIElement)
      }
      var found = Set<AXUIElement>()
      var result = [AXUIElement]()
      while let n = stack.popLast(), found.count < 650 {
        guard found.insert(n).inserted else { continue }
        let role = str(n, kAXRoleAttribute)
        result.append(n)
        if ![
          "AXMenuBar", "AXToolbar", "AXImage", "AXStaticText", "AXButton", "AXRadioButton",
          "AXMenuItem",
        ].contains(role) {
          stack += children(n)
        }
      }
      return result
    }
    func find(_ text: String, _ roles: [String] = [], _ seconds: Double = 4) async throws
      -> AXUIElement
    {
      let end = Date().addingTimeInterval(seconds)
      repeat {
        try ensure()
        if let e = nodes().first(where: {
          (roles.isEmpty || roles.contains(str($0, kAXRoleAttribute))) && label($0).contains(text)
        }) {
          return e
        }
        try await Task.sleep(for: .milliseconds(110))
      } while Date() < end
      throw Stop(reason: "Missing generated-workflow control: " + text)
    }
    func click(_ element: AXUIElement) throws {
      try ensure()
      guard attr(element, kAXEnabledAttribute) as? Bool != false,
        AXUIElementPerformAction(element, kAXPressAction as CFString) == .success
      else {
        throw Stop(reason: "The identified native control could not be pressed")
      }
    }
    func press(_ text: String, _ roles: [String] = []) async throws {
      try click(try await find(text, roles))
      print("Pressed " + text)
      try await Task.sleep(for: .milliseconds(330))
    }
    func marker(_ name: String) throws {
      try Data().write(to: directory.appendingPathComponent(name))
    }
    func waitFile(_ n: String, _ sec: Int = 8) async throws {
      let end = Date().addingTimeInterval(Double(sec))
      repeat {
        if FileManager.default.fileExists(atPath: directory.appendingPathComponent(n).path) {
          return
        }
        try await Task.sleep(for: .milliseconds(90))
      } while Date() < end
      throw Stop(reason: "Missing generated " + n)
    }
    func picture(_ n: String) async throws {
      try marker(n + ".requested")
      try await waitFile(n + ".png")
    }
    func scrollToVisible(_ control: AXUIElement) async throws {
      try ensure()
      let sheets = nodes().filter { str($0, kAXRoleAttribute) == kAXSheetRole }
      guard sheets.count == 1, let sheet = sheets.first else {
        throw Stop(reason: "Expected one target sheet")
      }
      func bounds(_ element: AXUIElement) -> CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard let p = attr(element, kAXPositionAttribute), CFGetTypeID(p) == AXValueGetTypeID(),
          let s = attr(element, kAXSizeAttribute), CFGetTypeID(s) == AXValueGetTypeID(),
          AXValueGetValue(p as! AXValue, .cgPoint, &origin),
          AXValueGetValue(s as! AXValue, .cgSize, &size),
          size.width > 0, size.height > 0
        else { return nil }
        return CGRect(origin: origin, size: size)
      }
      guard let sheetBounds = bounds(sheet) else { throw Stop(reason: "Missing sheet bounds") }
      var level = [sheet]
      var scrollAreas = [AXUIElement]()
      var seen = Set<AXUIElement>()
      while !level.isEmpty && scrollAreas.isEmpty && seen.count < 250 {
        let current = level.filter { seen.insert($0).inserted }
        scrollAreas = current.filter { str($0, kAXRoleAttribute) == kAXScrollAreaRole }
        level = current.flatMap { children($0) }
      }
      guard scrollAreas.count == 1, let area = scrollAreas.first else {
        throw Stop(reason: "Expected one outer scroll view")
      }
      let bar: AXUIElement?
      if let v = attr(area, kAXVerticalScrollBarAttribute), CFGetTypeID(v) == AXUIElementGetTypeID()
      {
        bar = (v as! AXUIElement)
      } else {
        bar = children(area).first {
          str($0, kAXRoleAttribute) == kAXScrollBarRole
            && str($0, kAXOrientationAttribute) == kAXVerticalOrientationValue
        }
      }
      guard let bar,
        AXUIElementSetAttributeValue(bar, kAXValueAttribute as CFString, NSNumber(value: 1.0))
          == .success
      else { throw Stop(reason: "Outer native scroll bar did not accept movement") }
      _ = AXUIElementPerformAction(control, "AXScrollToVisible" as CFString)
      try await Task.sleep(for: .milliseconds(450))
      guard let target = bounds(control),
        sheetBounds.contains(CGPoint(x: target.midX, y: target.midY))
      else { throw Stop(reason: "Target remains clipped after scrolling") }
      var hit: AXUIElement?
      var actualPID: pid_t = 0
      guard
        AXUIElementCopyElementAtPosition(
          AXUIElementCreateSystemWide(), Float(target.midX), Float(target.midY), &hit) == .success,
        let hit, AXUIElementGetPid(hit, &actualPID) == .success, actualPID == pid
      else { throw Stop(reason: "Target is physically covered") }
      var ancestor: AXUIElement? = hit
      var visited = Set<AXUIElement>()
      var matches = false
      while let item = ancestor, visited.insert(item).inserted, visited.count < 24 {
        if CFEqual(item, control) {
          matches = true
          break
        }
        guard let parent = attr(item, kAXParentAttribute),
          CFGetTypeID(parent) == AXUIElementGetTypeID()
        else { break }
        ancestor = (parent as! AXUIElement)
      }
      guard
        matches
          || (str(control, kAXRoleAttribute) == kAXStaticTextRole && sheetBounds.contains(target)
            && str(hit, kAXRoleAttribute) == kAXGroupRole)
      else { throw Stop(reason: "The requested control is not visibly exposed") }
    }
    try await Task.sleep(for: .milliseconds(350))
    if let close = try? await find("Close file actions", ["AXButton"], 0.4) { try click(close) }
    if (try? await find("File actions…", ["AXButton"], 0.7)) == nil {
      try await press("more-actions", ["AXButton"])
    }
    try await press("File actions…", ["AXButton"])
    _ = try await find(filename, ["AXStaticText"])
    _ = try await find(slide ? "Export PowerPoint" : "Export", ["AXButton"])
    let clip = slide ? "editable-slides" : settings ? "ring-settings" : "encoded-preview"
    let recorder = Process()
    recorder.executableURL = URL(fileURLWithPath: args[0]).resolvingSymlinksInPath()
      .deletingLastPathComponent().appendingPathComponent("record")
    recorder.arguments = [directory.path, bundle.path, clip]
    try recorder.run()
    func finishRecording() async throws {
      try marker(clip + ".stop")
      let deadline = Date().addingTimeInterval(12)
      while recorder.isRunning && Date() < deadline { try await Task.sleep(for: .milliseconds(90)) }
      guard !recorder.isRunning, recorder.terminationStatus == 0,
        FileManager.default.fileExists(atPath: directory.appendingPathComponent(clip + ".mp4").path)
      else { throw Stop(reason: "Recording did not complete") }
    }
    defer { if recorder.isRunning { try? marker(clip + ".stop") } }
    try await waitFile(clip + ".ready", 12)
    try await Task.sleep(for: .milliseconds(1150))
    if slide {
      try await press("Presentation")
      var style = try await find("Studio", ["AXPopUpButton"], 1)
      let editor = try await find("Quarterly findings", ["AXTextField", "AXTextArea"], 6)
      guard str(editor, kAXValueAttribute) == "Quarterly findings" else {
        throw Stop(reason: "Unexpected source title")
      }
      _ = AXUIElementSetAttributeValue(editor, kAXFocusedAttribute as CFString, kCFBooleanTrue)
      var range = CFRange(location: 0, length: "Quarterly findings".utf16.count)
      guard let v = AXValueCreate(.cfRange, &range),
        AXUIElementSetAttributeValue(editor, kAXSelectedTextRangeAttribute as CFString, v)
          == .success, str(editor, kAXSelectedTextAttribute) == "Quarterly findings",
        AXUIElementSetAttributeValue(
          editor, kAXSelectedTextAttribute as CFString, "Coastal field briefing" as CFString)
          == .success, str(editor, kAXValueAttribute) == "Coastal field briefing"
      else { throw Stop(reason: "Native text edit refused") }
      print("Actual native text edit verified")
      try await Task.sleep(for: .milliseconds(1350))
      style = try await find("Studio", ["AXPopUpButton"])
      try click(style)
      try await press("Paper", ["AXMenuItem"])
      guard
        str(
          try await find("Coastal field briefing", ["AXTextField", "AXTextArea"]), kAXValueAttribute
        ) == "Coastal field briefing"
      else { throw Stop(reason: "Style change discarded title") }
      try await Task.sleep(for: .milliseconds(1050))
      try await press("Preview deck", ["AXButton"])
      _ = try await find("Open preview", ["AXButton"], 18)
      try await picture("slide-outline")
      try await Task.sleep(for: .milliseconds(1100))
      try await scrollToVisible(try await find("Open preview", ["AXButton"]))
      try await picture("slide-preview")
      try await Task.sleep(for: .milliseconds(2300))
      try await press("Export PowerPoint", ["AXButton"])
      try await waitFile("Coastal measurements.pptx")
      try await Task.sleep(for: .milliseconds(550))
    } else if settings {
      try await press("Save as a ring preset", ["AXDisclosureTriangle"])
      let field = try await find("Client JPEG", ["AXTextField"])
      _ = AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
      guard
        AXUIElementSetAttributeValue(
          field, kAXValueAttribute as CFString, "Client JPEG" as CFString) == .success,
        str(field, kAXValueAttribute) == "Client JPEG"
      else { throw Stop(reason: "Preset name edit refused") }
      try await press("Save and pin", ["AXButton"])
      _ = try await find("Pinned to the image ring.", ["AXStaticText"])
      try await press("Close file actions", ["AXButton"])
      try await press("show-activity", ["AXButton"])
      try await press("Options", ["AXRadioButton", "AXButton"])
      _ = try await find("Images", ["AXPopUpButton"])
      try await picture("ring-preferences")
      let pinned = try await find("1. Client JPEG", ["AXStaticText"])
      _ = try await find("Unpin", ["AXButton"])
      try await scrollToVisible(pinned)
      try await picture("ring-pinned-preset")
      print("Native image ring pin verified: 1. Client JPEG.")
      try await press("Done", ["AXButton"])
    } else {
      let field = try await find("media-long-edge", ["AXTextField", "AXTextArea"])
      func set(_ s: String) throws {
        try ensure()
        _ = AXUIElementSetAttributeValue(field, kAXFocusedAttribute as CFString, kCFBooleanTrue)
        guard
          AXUIElementSetAttributeValue(field, kAXValueAttribute as CFString, s as CFString)
            == .success, str(field, kAXValueAttribute) == s
        else { throw Stop(reason: "Resize field edit failed") }
      }
      try await picture("advanced-options")
      try set("0")
      try await Task.sleep(for: .milliseconds(550))
      guard attr(try await find("Export", ["AXButton"]), kAXEnabledAttribute) as? Bool == false
      else { throw Stop(reason: "Invalid size not rejected") }
      try await picture("invalid-image-size")
      try await Task.sleep(for: .milliseconds(1100))
      try set("640")
      try await Task.sleep(for: .milliseconds(350))
      try await press("Preview result", ["AXButton"])
      _ = try await find("Refresh preview", ["AXButton"], 10)
      try await picture("actual-preview")
      try await Task.sleep(for: .milliseconds(2000))
      try await press("Export", ["AXButton"])
      try await waitFile("Coastal contours.jpg")
      let output = directory.appendingPathComponent("Coastal contours.jpg")
      guard let source = CGImageSourceCreateWithURL(output as CFURL, nil),
        CGImageSourceGetType(source) as String? == "public.jpeg",
        let decoded = CGImageSourceCreateImageAtIndex(source, 0, nil), decoded.width == 640,
        decoded.height == 382
      else { throw Stop(reason: "Resized JPEG could not be decoded") }
      print("Decoded JPEG 640 × 382,", try Data(contentsOf: output).count, "bytes")
    }
    guard bytes == (try Data(contentsOf: input)) else {
      throw Stop(reason: "Generated input changed")
    }
    try await finishRecording()
    print("MORPH_NATIVE_ADVANCED_OK " + args[3] + " unchanged=true")
  }
}
