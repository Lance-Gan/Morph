import AppKit
import ConversionCore
import QuartzCore
@preconcurrency import ScreenCaptureKit
import SwiftUI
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
        func present(_ style: LensTestBackdrop?, dark: Bool, contrast: Bool = false) {
            let root = ZStack {
                if let style { style }
                if contrast {
                    // Exercise the exact renderer selected by macOS accessibility settings.
                    InPlaceRingContent(state: state, contrast: .init(solid: true, increased: true))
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
