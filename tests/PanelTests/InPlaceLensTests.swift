import AppKit
import ConversionCore
import QuartzCore
@preconcurrency import ScreenCaptureKit
import SwiftUI
import Vision
import XCTest
@testable import MorphApp

@MainActor
final class InPlaceLensTests: XCTestCase {
    func testDropZonesFollowOnlyVisibleLenses() {
        for total in 0...8 {
            let choices = (0..<total).map { OutputFormat.allCases[$0 % OutputFormat.allCases.count] }
            let count = InPlaceRingLayout.visibleCount(choices)
            XCTAssertNil(InPlaceRingLayout.target(at: InPlaceRingLayout.center, formats: choices))
            XCTAssertNil(InPlaceRingLayout.target(at: .zero, formats: choices))
            for index in 0..<count {
                let point = InPlaceRingLayout.position(for: index, count: count)
                XCTAssertEqual(InPlaceRingLayout.slot(at: point, formats: choices), index)
                XCTAssertEqual(InPlaceRingLayout.target(at: point, formats: choices),
                               total > 6 && index == 5 ? nil : index)
                for delta in [CGPoint(x: 13, y: 0), CGPoint(x: 0, y: -14)] {
                    XCTAssertEqual(InPlaceRingLayout.slot(at: CGPoint(x: point.x + delta.x, y: point.y + delta.y),
                                                          formats: choices), index)
                }
            }
        }
    }

    func testDrawsDownBeforeTheLongerUpstroke() {
        let path = ReceiptCheck().path(in: CGRect(x: 0, y: 0, width: 100, height: 100))
        let turning = path.trimmedPath(from: 0, to: 0.31).currentPoint
        let start = CGPoint(x: 12, y: 53)
        XCTAssertGreaterThan(turning?.y ?? 0, start.y + 20)
        XCTAssertLessThan(turning?.x ?? 100, 42)
        XCTAssertEqual(path.currentPoint?.x ?? 0, 91, accuracy: 0.01)
        XCTAssertEqual(path.currentPoint?.y ?? 100, 19, accuracy: 0.01)
    }

    func testDirectionalKeysReachEachVisibleTarget() {
        let directions = [CGVector(dx: 0, dy: 1), CGVector(dx: 0, dy: -1),
                          CGVector(dx: 1, dy: 0), CGVector(dx: -1, dy: 0)]
        for count in 1...6 {
            let formats = (0..<count).map { OutputFormat.allCases[$0 % OutputFormat.allCases.count] }
            var visited = Set(directions.compactMap { InPlaceRingLayout.next(from: nil, direction: $0, formats: formats) })
            for _ in 0..<count {
                let neighbors = visited.flatMap { index in
                    directions.compactMap { InPlaceRingLayout.next(from: index, direction: $0, formats: formats) }
                }
                visited.formUnion(neighbors)
            }
            XCTAssertEqual(visited, Set(formats.indices))
        }
    }

    func testSearchIncludesExtensionsAndKeepsInputOrder() {
        XCTAssertEqual(InPlaceRingLayout.filtered([.pdf, .markdown, .pptx], query: " .MD "), [.markdown])
        XCTAssertEqual(InPlaceRingLayout.filtered([.opml, .jpeg], query: "JPG"), [.jpeg])
        XCTAssertEqual(InPlaceRingLayout.filtered([.png, .pdf], query: "ineligible"), [])
        XCTAssertEqual(InPlaceRingLayout.filtered([.png, .pdf], query: " "), [.png, .pdf])
        let state = InPlaceRingState()
        state.formats = [.png, .jpeg]
        state.titles = [.png: "PNG", .jpeg: "Client photos"]
        state.query = "client"
        XCTAssertEqual(state.filteredFormats, [.jpeg])
        XCTAssertEqual(state.presetName(for: .jpeg), "Client photos")
        XCTAssertNil(state.presetName(for: .png))
        state.query = "jpg"
        XCTAssertEqual(state.filteredFormats, [.jpeg])
    }

    func testPetalAccessibilityDescribesTheAvailableActionForFilesAndPresets() {
        let state = InPlaceRingState()
        for keyboard in [false, true] {
            state.isKeyboard = keyboard
            let hint = OutputFormat.jpeg.panelHint + (keyboard ? " Shortcut 2." : " Release here to convert.")
            XCTAssertEqual(state.advancedHelp, keyboard ? "Conversion options (,)" : "Release here for conversion options.")
            XCTAssertEqual(state.cancelHelp, keyboard ? "Press Escape to cancel." : "Release in the center to cancel.")
            state.titles = [:]
            let jpeg = state.petalAccessibility(for: .jpeg, at: 1, more: false)
            XCTAssertEqual(jpeg.label, "Convert to JPEG")
            XCTAssertEqual(jpeg.hint, hint)

            state.titles = [.jpeg: "Client photos"]
            let preset = state.petalAccessibility(for: .jpeg, at: 1, more: false)
            XCTAssertEqual(preset.label, "Apply Client photos")
            XCTAssertEqual(preset.hint, hint)
            let more = state.petalAccessibility(for: .jpeg, at: 5, more: true)
            XCTAssertEqual(more.label, "More formats")
            XCTAssertEqual(more.hint, "Open the searchable format list.")
        }
    }

    func testCaptureInPlaceMaterialAndClearWindow() async throws {
        guard #available(macOS 14.4, *), let path = ProcessInfo.processInfo.environment["MORPH_INPLACE_CAPTURE_DIR"] else {
            throw XCTSkip("Set MORPH_INPLACE_CAPTURE_DIR on a Mac to render this process’s test window.")
        }
        let destination = URL(fileURLWithPath: path).appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        print("In-place lens captures: " + destination.path)
        _ = NSApplication.shared
        let rect = CGRect(origin: .zero, size: CGSize(width: 510, height: 370))
        let panel = NSPanel(contentRect: rect, styleMask: [.nonactivatingPanel, .borderless],
                            backing: .buffered, defer: false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isReleasedWhenClosed = false
        panel.setFrameOrigin(CGPoint(x: 32, y: 60))
        defer { panel.orderOut(nil); panel.close() }
        let state = InPlaceRingState()
        let sample = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: sample.deletingLastPathComponent()) }
        let pdf = try ConversionEngine().convert(sample, to: .pdf)
        state.name = pdf.lastPathComponent
        state.fileCount = 1
        state.offersAdvanced = true
        state.formats = try PanelModel.commonTargets(for: [pdf])
        XCTAssertGreaterThanOrEqual(state.formats.count, 4)
        func present(_ style: LensTestBackdrop?, dark: Bool, contrast: Bool = false, reduceMotion: Bool? = nil) {
            let root = ZStack {
                if let style { style }
                if contrast || reduceMotion != nil {
                    InPlaceRingContent(state: state, contrast: .init(solid: contrast, increased: contrast),
                                       reduceMotion: reduceMotion ?? NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
                } else {
                    InPlaceRingView(state: state)
                }
            }
            .environment(\.colorScheme, dark ? .dark : .light)
            .frame(width: rect.width, height: rect.height)
            let host = NSHostingView(rootView: root)
            panel.appearance = NSAppearance(named: contrast ? .accessibilityHighContrastAqua : dark ? .darkAqua : .aqua)
            panel.contentView = host
            host.frame = rect
            panel.orderFront(nil)
            panel.displayIfNeeded()
        }
        func save(_ name: String) async throws -> NSBitmapImageRep {
            try await Task.sleep(for: .milliseconds(360))
            let pixels = try await PanelRenderTests.captureWindow(number: panel.windowNumber, size: rect.size)
            let bitmap = NSBitmapImageRep(cgImage: pixels)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            try data.write(to: destination.appendingPathComponent(name + ".png"))
            return bitmap
        }
        present(nil, dark: false)
        let clear = try await save("ring-transparent")
        XCTAssertLessThan(try XCTUnwrap(clear.colorAt(x: 5, y: 5)).alphaComponent, 0.01)
        present(.paper, dark: false)
        _ = try await save("ring-light")
        present(.terrain, dark: false)
        for design in RingDesign.allCases {
            state.design = design
            _ = try await save("candidate-" + design.rawValue)
        }
        state.design = .capsules
        present(.white, dark: false)
        _ = try await save("ring-white")
        present(.night, dark: true)
        state.highlighted = 0
        _ = try await save("ring-dark")
        present(.terrain, dark: false)
        _ = try await save("ring-terrain")
        present(.terrain, dark: false, contrast: true)
        _ = try await save("ring-solid")
        state.showsList = true
        state.query = "p"
        _ = try await save("ring-search")
        state.showsList = false
        state.formats = try PanelModel.commonTargets(for: [sample, sample])
        state.name = "2 files"
        state.fileCount = 2
        present(.paper, dark: false)
        _ = try await save("ring-pair")
        let result = try ConversionEngine().convert(sample, to: .jpeg)
        state.outputs = [result]
        state.feedback = .success
        state.message = "Saved " + result.lastPathComponent
        _ = try await save("ring-saved")
        state.feedback = .failure
        state.message = "Saved 1 of 2. The second file is unavailable."
        _ = try await save("ring-partial-failure")

        if #available(macOS 15, *) {
            state.query = ""
            state.message = "Checking formats…"
            state.feedback = .progress
            state.name = pdf.lastPathComponent
            state.formats = try PanelModel.commonTargets(for: [pdf])
            present(.terrain, dark: false)
            var picked: OutputFormat?
            var renderJob: Task<Void, Never>?
            state.select = { format in
                picked = format
                state.feedback = .progress
                state.message = "Converting…"
                renderJob = Task {
                    do {
                        let output = try await Task.detached { try ConversionEngine().convert(pdf, to: format) }.value
                        state.outputs = [output]
                        state.feedback = .success
                        state.message = "Saved " + output.lastPathComponent
                    } catch {
                        XCTFail(error.localizedDescription)
                    }
                }
            }
            let probe = LensRefreshProbe()
            let link = panel.displayLink(target: probe, selector: #selector(LensRefreshProbe.tick(_:)))
            defer { link.invalidate() }
            try await Self.record(number: panel.windowNumber, size: rect.size,
                                  to: destination.appendingPathComponent("in-place-material.mp4")) {
                link.add(to: .main, forMode: .common)
                try await Task.sleep(for: .milliseconds(400))
                state.message = nil
                try await Task.sleep(for: .milliseconds(600))
                state.highlighted = 0
                try await Task.sleep(for: .milliseconds(550))
                state.showsList = true
                try await Task.sleep(for: .milliseconds(650))
                state.query = "jpg"
                try await Task.sleep(for: .milliseconds(550))
                // Deliver the mouse sequence only to this process’s result row.
                let row = CGPoint(x: rect.midX, y: rect.midY - 32)
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    let event = try XCTUnwrap(NSEvent.mouseEvent(with: type, location: row, modifierFlags: [],
                        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: panel.windowNumber,
                        context: nil, eventNumber: 1, clickCount: 1, pressure: type == .leftMouseDown ? 1 : 0))
                    panel.sendEvent(event)
                }
                await renderJob?.value
                XCTAssertEqual(picked, .jpeg)
                XCTAssertTrue(state.message?.hasPrefix("Saved ") == true)
                try await Task.sleep(for: .milliseconds(650))
                link.invalidate()
            }
            let intervals = zip(probe.times, probe.times.dropFirst()).map { ($1 - $0) * 1000 }.sorted()
            if !intervals.isEmpty {
                print(String(format: "Window display link %d intervals; median %.2f ms, p95 %.2f ms, max %.2f ms",
                             intervals.count, intervals[intervals.count / 2],
                             intervals[min(intervals.count - 1, intervals.count * 95 / 100)], intervals.last!))
            }
        }
        try verifyFirstReducedMotionReceipts(outputs: [pdf, result], destination: destination)
        state.compactReceipt = true
        for (index, output) in [pdf, result].enumerated() {
            state.session = UUID()
            state.outputs = [output]
            state.feedback = .success
            state.message = "Saved " + output.lastPathComponent
            let started = ProcessInfo.processInfo.systemUptime
            present(.paper, dark: false, reduceMotion: true)
            // WindowServer sampling is asynchronous. This is a native visual check, not frame-zero evidence.
            let pixels = try await PanelRenderTests.captureWindow(number: panel.windowNumber, size: rect.size)
            let elapsed = (ProcessInfo.processInfo.systemUptime - started) * 1000
            let bitmap = NSBitmapImageRep(cgImage: pixels)
            let name = "receipt-reduced-motion-native-\(index + 1).png"
            try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
                .write(to: destination.appendingPathComponent(name))
            let scale = CGFloat(pixels.width) / rect.width
            let size = InPlaceRingLayout.receiptSize
            let crop = CGRect(x: (CGFloat(pixels.width) - size.width * scale) / 2,
                              y: (CGFloat(pixels.height) - size.height * scale) / 2,
                              width: size.width * scale, height: size.height * scale)
            try verifyVisibleReceipt(try XCTUnwrap(pixels.cropping(to: crop)), output: output, scale: scale)
            print(String(format: "Controlled Reduce Motion native glass window sample %d: %.1f ms from presentation to return.", index + 1, elapsed))
        }
    }

    private func verifyFirstReducedMotionReceipts(outputs: [URL], destination: URL) throws {
        let state = InPlaceRingState()
        state.compactReceipt = true
        let content = InPlaceRingContent(state: state, contrast: .init(solid: true), reduceMotion: true)
            .padding(8).background(.white).environment(\.colorScheme, .light)
        for (index, url) in outputs.enumerated() {
            // A synchronous render inspects the very first success layout, without a run-loop turn.
            state.session = UUID()
            state.feedback = .progress
            state.message = "Converting…"
            XCTAssertNotNil(ImageRenderer(content: content).cgImage)
            state.outputs = [url]
            state.feedback = .success
            state.message = "Saved " + url.lastPathComponent
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.cgImage)
            let bitmap = NSBitmapImageRep(cgImage: image)
            let data = try XCTUnwrap(bitmap.representation(using: .png, properties: [:]))
            let name = "receipt-reduced-motion-solid-first-layout-\(index + 1).png"
            try data.write(to: destination.appendingPathComponent(name))

            try verifyVisibleReceipt(image, output: url, scale: renderer.scale)
        }
        print("Controlled Reduce Motion: two synchronous first layouts of the solid accessibility renderer; ImageRenderer validates the check and filename only.")
    }

    private func verifyVisibleReceipt(_ image: CGImage, output: URL, scale: CGFloat) throws {
        let request = VNRecognizeTextRequest()
        request.recognitionLanguages = ["en-US"]
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        func normalized(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        XCTAssertTrue(normalized(lines.joined()).contains(normalized("Saved " + output.lastPathComponent)),
                      "The receipt must show the saved filename: \(lines)")

        // The success check is the only green element on this neutral light fixture.
        // Compare its overall span to the actual path without depending on exact colors or placement.
        let bitmap = NSBitmapImageRep(cgImage: image)
        var ink = CGRect.null
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                guard let color = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB),
                      color.alphaComponent > 0.5, color.greenComponent > color.redComponent + 0.12,
                      color.greenComponent > color.blueComponent + 0.04 else { continue }
                ink = ink.union(CGRect(x: x, y: y, width: 1, height: 1))
            }
        }
        let fullCheck = ReceiptCheck().path(in: CGRect(x: 0, y: 0, width: 21, height: 21)).boundingRect
        XCTAssertGreaterThanOrEqual(ink.width / scale, fullCheck.width * 0.9)
        XCTAssertGreaterThanOrEqual(ink.height / scale, fullCheck.height * 0.9)
    }

    @available(macOS 15, *)
    private nonisolated static func record(number: Int, size: CGSize, to url: URL,
                                           actions: @escaping @MainActor () async throws -> Void) async throws {
        let owned = try await SCShareableContent.currentProcess
        let target = try XCTUnwrap(owned.windows.first { Int($0.windowID) == number })
        let config = SCStreamConfiguration()
        config.width = Int(size.width * 2)
        config.height = Int(size.height * 2)
        config.minimumFrameInterval = CMTime(value: 1, timescale: 60)
        config.showsCursor = false
        config.ignoreShadowsSingleWindow = true
        let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: target), configuration: config, delegate: nil)
        let outputConfig = SCRecordingOutputConfiguration()
        outputConfig.outputURL = url
        let delegate = LensRecordingDelegate()
        let recording = SCRecordingOutput(configuration: outputConfig, delegate: delegate)
        try stream.addRecordingOutput(recording)
        try await stream.startCapture()
        do {
            try await actions()
        } catch {
            try? await stream.stopCapture()
            throw error
        }
        try await stream.stopCapture()
        let outcome = await XCTWaiter.fulfillment(of: [delegate.finished], timeout: 4)
        XCTAssertEqual(outcome, .completed)
        XCTAssertGreaterThan(recording.recordedFileSize, 0)
    }

}

@MainActor
private final class LensRefreshProbe: NSObject {
    var times: [CFTimeInterval] = []
    @objc func tick(_ link: CADisplayLink) { times.append(CACurrentMediaTime()) }
}

@available(macOS 15, *)
private final class LensRecordingDelegate: NSObject, SCRecordingOutputDelegate {
    let finished = XCTestExpectation(description: "Finalize the app-owned window capture")
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) { finished.fulfill() }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        XCTFail(error.localizedDescription)
        finished.fulfill()
    }
}

private enum LensTestBackdrop: View {
    case white, paper, night, terrain

    var body: some View {
        switch self {
        case .white: Color.white
        case .paper: Color(red: 0.91, green: 0.92, blue: 0.94)
        case .night: Color(red: 0.09, green: 0.12, blue: 0.18)
        case .terrain:
            Canvas { context, size in
                // Original synthetic wallpaper with sharp edges and alternating luminance.
                let inks: [Color] = [.init(red: 0.07, green: 0.20, blue: 0.27),
                    .init(red: 0.12, green: 0.42, blue: 0.41), .init(red: 0.73, green: 0.81, blue: 0.65),
                    .init(red: 0.95, green: 0.74, blue: 0.46), .init(red: 0.76, green: 0.39, blue: 0.32)]
                context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(inks[0]))
                for step in 0..<26 {
                    let origin = CGFloat(step) * 23 - 180
                    var ridge = Path()
                    ridge.move(to: CGPoint(x: -2, y: origin + 120))
                    ridge.addCurve(to: CGPoint(x: size.width + 2, y: origin - 125),
                                   control1: CGPoint(x: size.width * 0.38, y: origin - 55),
                                   control2: CGPoint(x: size.width * 0.47, y: origin + 150))
                    ridge.addLine(to: CGPoint(x: size.width + 2, y: size.height))
                    ridge.addLine(to: CGPoint(x: -2, y: size.height))
                    ridge.closeSubpath()
                    context.fill(ridge, with: .color(inks[(step / 2 + step % 3) % inks.count]))
                }
            }
        }
    }
}
