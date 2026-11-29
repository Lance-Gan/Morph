import AppKit
import ConversionCore
import Darwin
import Foundation
import ImageIO
import SwiftUI
import XCTest
@testable import MorphApp

final class BatchPerformanceTests: XCTestCase {
    /// File-level timings include I/O, decode, verification, and same-volume exclusive delivery.
    @MainActor
    func testRepeatedNativeBatches() async throws {
        guard ProcessInfo.processInfo.environment["MORPH_RUN_BENCHMARKS"] == "1" else {
            throw XCTSkip("Enable MORPH_RUN_BENCHMARKS to run the sustained local conversion benchmark.")
        }
        let input = try PanelSample.create()
        let folder = input.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appendingPathComponent("Morph/workflow-v1.json")
        let model = PanelModel(storeURL: store)
        XCTAssertNil(model.storageIssue)
        let original = try Data(contentsOf: input)
        var copies = [URL]()
        for n in 0..<32 {
            let file = folder.appendingPathComponent("Fieldwork \(n).png")
            try FileManager.default.copyItem(at: input, to: file)
            copies.append(file)
        }
        let engine = ConversionEngine()
        let start = ProcessInfo.processInfo.systemUptime
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        let baseline = Double(usage.ru_maxrss) / 1_048_576
        let initialRSS = try currentResidentMiB()
        let cpuStart = clock()
        var detection = [Double]()
        for _ in 0..<12 {
            let opened = ProcessInfo.processInfo.systemUptime
            model.receive(copies)
            let limit = ContinuousClock.now + .seconds(10)
            while model.isBusy && ContinuousClock.now < limit { try await Task.sleep(for: .milliseconds(2)) }
            XCTAssertEqual(model.phase, .ready)
            detection.append((ProcessInfo.processInfo.systemUptime - opened) * 1000)
            model.convert(to: .jpeg)
            let converted = ContinuousClock.now + .seconds(60)
            while model.isBusy && ContinuousClock.now < converted { try await Task.sleep(for: .milliseconds(5)) }
            XCTAssertEqual(model.phase, .done)
            XCTAssertEqual(model.outputs.count, copies.count)
            guard let output = model.outputs.last else { return XCTFail("No delivered file.") }
            XCTAssertTrue(try engine.targets(for: output).contains(.png))
        }
        for file in copies { XCTAssertEqual(try Data(contentsOf: file), original) }
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path)
        XCTAssertEqual(files.filter { $0.hasSuffix(".jpg") }.count, 12 * 32)
        XCTAssertFalse(files.contains(where: { $0.hasPrefix(".morph-") }))
        XCTAssertEqual(model.pendingCount, 0)
        let journal = try WorkflowStore.load(store)
        XCTAssertEqual(journal.jobs.count, 12)
        XCTAssertTrue(journal.jobs.allSatisfy { $0.status == .completed && $0.outputs.count == 32 })
        XCTAssertFalse(FileManager.default.fileExists(atPath: WorkflowReceipt.url(for: store).path))
        await model.finishForTermination()
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        let cpu = Double(clock() - cpuStart) / Double(CLOCKS_PER_SEC)
        getrusage(RUSAGE_SELF, &usage)
        let completedRSS = try currentResidentMiB()
        print(String(format: "Morph persisted batch benchmark: 384 deliveries in %.3f s; process CPU %.3f s; peak RSS %.1f -> %.1f MiB; current RSS %.1f -> %.1f MiB; 32-file detection median %.1f ms / max %.1f ms",
                     elapsed, cpu, baseline, Double(usage.ru_maxrss) / 1_048_576,
                     initialRSS, completedRSS, median(detection), detection.max() ?? 0))
    }

    private func median(_ samples: [Double]) -> Double {
        let sorted = samples.sorted()
        return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
    }

    /// Repeated idle periods reveal work that keeps running after a queue has drained.
    @MainActor
    func testPacedWorkloadAndIdleResources() async throws {
        guard ProcessInfo.processInfo.environment["MORPH_RUN_BENCHMARKS"] == "1" else {
            throw XCTSkip("Enable MORPH_RUN_BENCHMARKS to run the paced stability check.")
        }
        let sample = try PanelSample.create()
        let original = try Data(contentsOf: sample)
        let directory = sample.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: directory) }
        let journal = directory.appendingPathComponent("Morph/workflow-v1.json")
        let model = PanelModel(storeURL: journal)
        XCTAssertNil(model.storageIssue)
        let inputs = try (1...4).map { index in
            let file = directory.appendingPathComponent("Study \(index).png")
            try FileManager.default.copyItem(at: sample, to: file)
            return file
        }
        let extended = ProcessInfo.processInfo.environment["MORPH_EXTENDED_WORKLOAD"] == "1"
        let batchCount = extended ? 450 : 45
        let started = ProcessInfo.processInfo.systemUptime
        var resident: [Double] = []
        var descriptors: [Int] = []
        for batch in 1...batchCount {
            model.receive(inputs)
            var deadline = ContinuousClock.now + .seconds(10)
            while model.isBusy && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(3)) }
            guard model.phase == .ready else { return XCTFail("The paced selection did not become ready.") }
            model.convert(to: .jpeg)
            deadline = ContinuousClock.now + .seconds(30)
            while model.isBusy && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(3)) }
            guard model.phase == .done, model.outputs.count == 4 else { return XCTFail("The paced batch did not finish.") }
            XCTAssertEqual(model.pendingCount, 0)
            try await Task.sleep(for: .seconds(2))
            resident.append(try currentResidentMiB())
            descriptors.append(try FileManager.default.contentsOfDirectory(atPath: "/dev/fd").count)
            if extended && batch.isMultiple(of: 45) {
                FileHandle.standardError.write(Data("Morph workload completed \(batch) of \(batchCount) batches.\n".utf8))
            }
        }
        let final = try WorkflowStore.load(journal)
        XCTAssertEqual(final.jobs.count, 40)
        XCTAssertTrue(final.jobs.allSatisfy { $0.status == .completed && $0.outputs.count == 4 })
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        let published = files.filter { $0.hasSuffix(".jpg") }
        XCTAssertEqual(published.count, batchCount * inputs.count)
        XCTAssertFalse(files.contains(where: { $0.hasPrefix(".morph-") }))
        XCTAssertFalse(FileManager.default.fileExists(atPath: WorkflowReceipt.url(for: journal).path))
        let idleStart = ProcessInfo.processInfo.systemUptime
        let idleCPUStart = clock()
        try await Task.sleep(for: .seconds(3))
        let idleCPU = Double(clock() - idleCPUStart) / Double(CLOCKS_PER_SEC)
        let finished = ProcessInfo.processInfo.systemUptime
        print(String(format: "Morph paced stability benchmark: %d persisted batches, %d deliveries in %.3f s; idle RSS first %.1f / max %.1f / last %.1f MiB; open descriptors first %d / max %d / last %d; final idle CPU %.4f s over %.3f s",
                     batchCount, published.count, finished - started, resident[0], resident.max() ?? 0, resident[batchCount - 1],
                     descriptors[0], descriptors.max() ?? 0, descriptors[batchCount - 1], idleCPU, finished - idleStart))
        await model.finishForTermination()
        for input in inputs { XCTAssertEqual(try Data(contentsOf: input), original) }
        // Reopen the actual copies after sampling so verification does not inflate the workload measurements.
        for name in published {
            let output = directory.appendingPathComponent(name)
            let valid = autoreleasepool {
                guard let source = CGImageSourceCreateWithURL(output as CFURL, nil),
                      CGImageSourceGetType(source) as String? == "public.jpeg",
                      let image = CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
                else { return false }
                return image.width == 320 && image.height == 192 && CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete
            }
            guard valid else { return XCTFail("Could not decode the delivered JPEG at \(name).") }
        }
    }

    private func currentResidentMiB() throws -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: info) / MemoryLayout<integer_t>.size)
        let size = Int(count)
        let result = withUnsafeMutablePointer(to: &info) { pointer in
            pointer.withMemoryRebound(to: integer_t.self, capacity: size) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { throw CocoaError(.fileReadUnknown) }
        return Double(info.resident_size) / 1_048_576
    }

    @MainActor
    func testSelectionToActionablePetals() async throws {
        guard ProcessInfo.processInfo.environment["MORPH_RUN_BENCHMARKS"] == "1" else {
            throw XCTSkip("Enable MORPH_RUN_BENCHMARKS to measure native panel response.")
        }
        _ = NSApplication.shared
        let input = try PanelSample.create()
        let directory = input.deletingLastPathComponent()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = PanelModel(storeURL: directory.appendingPathComponent("Morph/workflow-v1.json"))
        let rect = CGRect(x: 0, y: 0, width: 580, height: 480)
        let window = ConversionWindow(contentRect: rect, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        defer { window.close() }
        let host = NSHostingView(rootView: PanelView(model: model))
        window.contentView = host
        host.frame = rect
        window.orderBack(nil)
        window.displayIfNeeded()
        let key = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            characters: "1", charactersIgnoringModifiers: "1", isARepeat: false, keyCode: 18))
        var samples: [Double] = []
        for _ in 0..<12 {
            let start = ProcessInfo.processInfo.systemUptime
            model.receive([input])
            let deadline = ContinuousClock.now + .seconds(10)
            while ContinuousClock.now < deadline {
                if model.phase == .ready {
                    host.layoutSubtreeIfNeeded()
                    if window.performKeyEquivalent(with: key), model.phase == .running { break }
                }
                try await Task.sleep(for: .milliseconds(2))
            }
            guard model.phase == .running else { return XCTFail("The warm panel did not accept its format shortcut.") }
            samples.append((ProcessInfo.processInfo.systemUptime - start) * 1000)
            while model.isBusy && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(3)) }
            XCTAssertEqual(model.phase, .done)
            let output = try XCTUnwrap(model.outputs.first)
            XCTAssertTrue(try ConversionEngine().targets(for: output).contains(.png))
        }
        await model.finishForTermination()
        print(String(format: "Morph warm selection-to-action benchmark: 12 real JPEG activations; first %.1f ms / median %.1f ms / max %.1f ms",
                     samples[0], median(samples), samples.max() ?? 0))
    }
}
