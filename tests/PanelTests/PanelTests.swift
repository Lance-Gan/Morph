import Foundation
import ImageIO
import XCTest
@testable import MorphApp

@MainActor
final class PanelTests: XCTestCase {
    private func settled(_ model: PanelModel) async throws {
        let deadline = ContinuousClock.now + .seconds(6)
        while model.isBusy && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        XCTAssertFalse(model.isBusy, "任务在期限内应返回到可交互状态")
    }

    func testSampleAndMixedSelectionUseRealCommonTargets() async throws {
        let model = PanelModel()
        model.trySample()
        try await settled(model)
        XCTAssertEqual(model.phase, .ready)
        XCTAssertTrue(model.isSample)
        let png = try XCTUnwrap(model.files.first)
        defer { try? FileManager.default.removeItem(at: png.deletingLastPathComponent()) }
        let original = try Data(contentsOf: png)
        XCTAssertEqual(Set(model.formats.map(\.rawValue)), ["jpeg", "pdf"])

        model.convert(to: .jpeg)
        try await settled(model)
        XCTAssertEqual(model.phase, .done)
        let jpeg = try XCTUnwrap(model.outputs.first)
        XCTAssertNotNil(CGImageSourceCreateWithURL(jpeg as CFURL, nil).flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) })

        model.receive([png, jpeg, png])
        try await settled(model)
        XCTAssertEqual(model.files.count, 2)
        XCTAssertEqual(model.formats.map(\.rawValue), ["pdf"])
        model.convert(to: .pdf)
        try await settled(model)
        XCTAssertEqual(model.phase, .done)
        XCTAssertEqual(Set(model.outputs).count, 2)
        XCTAssertEqual(try Data(contentsOf: png), original)
    }

    func testFileRemovedAfterDetectionKeepsEarlierDeliveryVisible() async throws {
        let model = PanelModel()
        model.trySample()
        try await settled(model)
        let source = try XCTUnwrap(model.files.first)
        let folder = source.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let other = folder.appendingPathComponent("second.png")
        try FileManager.default.copyItem(at: source, to: other)
        model.receive([source, other])
        try await settled(model)
        try FileManager.default.removeItem(at: other)

        model.convert(to: .jpeg)
        model.convert(to: .jpeg)
        try await settled(model)
        XCTAssertEqual(model.phase, .failed)
        XCTAssertTrue(model.detail.contains("second.png"))
        XCTAssertEqual(model.outputs.count, 1)
        let delivered = try XCTUnwrap(model.outputs.first)
        XCTAssertTrue(FileManager.default.fileExists(atPath: delivered.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: source.path))
    }

    func testEscapeAndBusySelectionLeaveSourcesIntact() async throws {
        let model = PanelModel()
        model.trySample()
        try await settled(model)
        let png = try XCTUnwrap(model.files.first)
        defer { try? FileManager.default.removeItem(at: png.deletingLastPathComponent()) }
        model.receive([png])
        model.receive([URL(fileURLWithPath: "/nonexistent")])
        XCTAssertTrue(model.busyNotice)
        model.escape()
        try await settled(model)
        XCTAssertEqual(model.phase, .cancelled)
        XCTAssertEqual(model.files, [png])
        var dismissed = false
        model.onDismiss = { dismissed = true }
        model.escape()
        XCTAssertTrue(dismissed)
    }

    func testUnreadableSelectionShowsAnErrorAndCanRecover() async throws {
        let model = PanelModel()
        model.receive([FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)])
        try await settled(model)
        XCTAssertEqual(model.phase, .failed)
        XCTAssertFalse(model.detail.isEmpty)
        XCTAssertTrue(model.formats.isEmpty)
        model.trySample()
        try await settled(model)
        XCTAssertEqual(model.phase, .ready)
        if let sample = model.files.first {
            try? FileManager.default.removeItem(at: sample.deletingLastPathComponent())
        }
    }
}
