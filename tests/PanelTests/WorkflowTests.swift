import AppKit
import ConversionCore
import CoreGraphics
import Foundation
import ImageIO
import PDFKit
import SwiftUI
import Vision
import XCTest
@testable import MorphApp

@MainActor
final class WorkflowTests: XCTestCase {
    private func temporaryDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-Workflow-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        return directory
    }

    private func wait(until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(10)
        while !condition() && ContinuousClock.now < deadline { try await Task.sleep(for: .milliseconds(5)) }
        XCTAssertTrue(condition(), "Timed out waiting for workflow state")
    }

    private func image(in folder: URL, named name: String) throws -> URL {
        let generated = try PanelSample.create()
        defer { try? FileManager.default.removeItem(at: generated.deletingLastPathComponent()) }
        let input = folder.appendingPathComponent(name)
        try FileManager.default.copyItem(at: generated, to: input)
        return input
    }

    func testPinnedRecipeResizesBesideSourceAndRestoresItsRingOrder() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let source = try image(in: folder, named: "Client asset.png")
        let original = try Data(contentsOf: source)
        let journal = folder.appendingPathComponent("session.json")
        let model = PanelModel(storeURL: journal)
        model.saveImagePreset(name: "Client JPEG", recipe: MediaRecipe(mode: .individual, encoding: .jpeg,
                                                                      longEdge: 100, quality: 0.85), directory: folder)
        model.savePreset(named: "Proof PDF", format: .pdf)
        let preset = try XCTUnwrap(model.presets.last)
        model.pin(preset, to: .images)
        model.movePin(preset.id, in: .images, by: -1)
        XCTAssertEqual(model.ringFormats([.jpeg, .pdf], scope: .images, inputCount: 1), [.pdf, .jpeg])
        XCTAssertEqual(model.ringTitle(for: .jpeg, scope: .images, inputCount: 1), "Client JPEG")
        _ = try XCTUnwrap(model.enqueueOverlay([source], format: .jpeg, scope: .images))
        try await wait { model.jobs.last?.status == .completed }
        let output = try XCTUnwrap(model.jobs.last?.outputs.first)
        let stream = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        let decoded = try XCTUnwrap(CGImageSourceCreateImageAtIndex(stream, 0, nil))
        XCTAssertEqual(max(decoded.width, decoded.height), 100)
        XCTAssertEqual(try Data(contentsOf: source), original)
        await model.finishForTermination()
        let reopened = PanelModel(storeURL: journal)
        XCTAssertEqual(reopened.ringFormats([.png, .pdf], scope: .images, inputCount: 1), [.pdf, .jpeg, .png])
        XCTAssertEqual(reopened.ringTitle(for: .jpeg, scope: .images, inputCount: 1), "Client JPEG")
        XCTAssertEqual(reopened.ringFormats([.pptx], scope: .documents, inputCount: 1), [.pptx])
    }

    func testDecodedFileTypesSelectRingPresetsEvenWithMisleadingExtensions() throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let disguisedImage = try image(in: folder, named: "Source.pdf")
        let realPDF = try ConversionEngine().convert(disguisedImage, to: .pdf)
        let disguisedPDF = folder.appendingPathComponent("Brief.png")
        try FileManager.default.moveItem(at: realPDF, to: disguisedPDF)
        let image = try PanelModel.inspectSelection([disguisedImage])
        let pdf = try PanelModel.inspectSelection([disguisedPDF])
        let mixed = try PanelModel.inspectSelection([disguisedImage, disguisedPDF])
        XCTAssertEqual(image.scope, .images)
        XCTAssertEqual(pdf.scope, .pdfs)
        XCTAssertEqual(mixed.scope, .mixed)
        XCTAssertTrue(image.formats.contains(.pdf))
        XCTAssertTrue(pdf.formats.contains(.pptx))
        XCTAssertTrue(mixed.hasAdvanced)
    }

    func testImagePresetRunsOnJPEGAndRejectsOversizedImageSelection() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let png = try image(in: folder, named: "Coast.png")
        let jpeg = try ConversionEngine().convert(png, to: .jpeg)
        let original = try Data(contentsOf: jpeg)
        let model = PanelModel()
        model.saveImagePreset(name: "Small JPEG", recipe: .init(encoding: .jpeg, longEdge: 24), directory: nil)
        let preset = try XCTUnwrap(model.presets.first)
        model.receive([jpeg])
        try await wait { model.phase == .ready }
        XCTAssertFalse(model.formats.contains(.jpeg))
        XCTAssertTrue(model.canApply(preset))
        model.apply(preset)
        try await wait { model.phase == .done }
        let output = try XCTUnwrap(model.outputs.first)
        let stream = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(stream, 0, nil))
        XCTAssertEqual(CGImageSourceGetType(stream) as String?, "public.jpeg")
        XCTAssertEqual(max(image.width, image.height), 24)
        XCTAssertNotEqual(output, jpeg)
        XCTAssertEqual(try Data(contentsOf: jpeg), original)

        let many = try (0...MediaEngine.maximumInputCount).map { index in
            let url = folder.appendingPathComponent("Image-\(index).png")
            try FileManager.default.linkItem(at: png, to: url)
            return url
        }
        model.receive(many)
        try await wait { model.phase == .ready }
        XCTAssertTrue(model.formats.contains(.jpeg))
        XCTAssertFalse(model.canApply(preset))
        model.apply(preset)
        XCTAssertEqual(model.jobs.count, 1)
    }

    func testReplacingPinnedFormatPreservesItsPositionAfterRestart() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let journal = folder.appendingPathComponent("session.json")
        let model = PanelModel(storeURL: journal)
        model.saveImagePreset(name: "Original JPEG", recipe: .init(encoding: .jpeg), directory: nil)
        model.savePreset(named: "Proof PDF", format: .pdf)
        let pdf = try XCTUnwrap(model.presets.last)
        model.pin(pdf, to: .images)
        model.saveImagePreset(name: "Client JPEG", recipe: .init(encoding: .jpeg, longEdge: 24), directory: nil)
        XCTAssertEqual(model.pinnedPresets(for: .images).map(\.name), ["Client JPEG", "Proof PDF"])
        await model.finishForTermination()
        let reopened = PanelModel(storeURL: journal)
        XCTAssertEqual(reopened.pinnedPresets(for: .images).map(\.name), ["Client JPEG", "Proof PDF"])
        XCTAssertEqual(reopened.ringFormats([.pdf, .png], scope: .images, inputCount: 1), [.jpeg, .pdf, .png])
    }

    func testMediaPlanJournalsActualOutputsAcrossMergeAndReorderedPageExport() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let inputs = try ["One.png", "Two.png", "Three.png"].map { try image(in: folder, named: $0) }
        let originals = try inputs.map { try Data(contentsOf: $0) }
        let journal = folder.appendingPathComponent("session.json")
        let model = PanelModel(storeURL: journal)
        _ = try XCTUnwrap(model.enqueueMedia(inputs, recipe: .init(mode: .merge, encoding: .pdf), directory: folder))
        try await wait { model.jobs.last?.status == .completed }
        let pdf = try XCTUnwrap(model.jobs.last?.outputs.first)
        XCTAssertEqual(PDFDocument(url: pdf)?.pageCount, 3)
        XCTAssertEqual(model.jobs.last?.outputCount, 1)
        let pages = MediaRecipe(mode: .pages, encoding: .png, pageCount: 3, pages: [3, 1])
        model.setQueuePaused(true)
        _ = try XCTUnwrap(model.enqueueMedia([pdf], recipe: pages, directory: folder))
        await model.finishForTermination()
        let reopened = PanelModel(storeURL: journal)
        XCTAssertEqual(reopened.jobs.last?.outputCount, 2)
        reopened.setQueuePaused(false)
        try await wait { reopened.jobs.last?.status == .completed }
        let files = try XCTUnwrap(reopened.jobs.last?.outputs)
        XCTAssertEqual(files.count, 2)
        XCTAssertTrue(files[0].lastPathComponent.contains("003"))
        XCTAssertTrue(files[1].lastPathComponent.contains("001"))
        XCTAssertEqual(try inputs.map { try Data(contentsOf: $0) }, originals)
    }

    func testPausedQueueRestoresFrozenPreferencesAndRealFiles() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try image(in: folder, named: "City study.png")
        let destination = folder.appendingPathComponent("Team exports")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        let store = folder.appendingPathComponent("private/workflow-v1.json")
        let first = PanelModel(storeURL: store)
        first.setQueuePaused(true)
        first.setOutputDirectory(destination)
        first.jpegQuality = 0.65
        first.toggleFavorite(.jpeg)
        first.savePreset(named: "Team review", format: .jpeg)
        first.receive([file])
        try await wait { first.phase == .ready }
        first.convert(to: .jpeg)
        first.setOutputDirectory(nil)
        first.jpegQuality = 1
        first.receive([file])
        try await wait { first.phase == .ready }
        first.convert(to: .pdf)
        XCTAssertEqual(first.pendingCount, 2)
        await first.finishForTermination()

        let reopened = PanelModel(storeURL: store)
        XCTAssertTrue(reopened.queuePaused)
        XCTAssertEqual(reopened.pendingCount, 2)
        XCTAssertEqual(reopened.favorites, [.jpeg])
        let preset = try XCTUnwrap(reopened.presets.first)
        XCTAssertEqual(preset.jpegQuality, 0.65)
        reopened.setQueuePaused(false)
        try await wait { reopened.pendingCount == 0 }
        XCTAssertEqual(reopened.jobs.map(\.status), [.completed, .completed])
        XCTAssertEqual(reopened.jobs[0].outputs.first?.deletingLastPathComponent().path, destination.path)
        XCTAssertEqual(reopened.jobs[1].outputs.first?.deletingLastPathComponent().path, folder.path)
        reopened.receive([file])
        try await wait { reopened.phase == .ready }
        reopened.apply(preset)
        try await wait { reopened.phase == .done }
        let result = try XCTUnwrap(reopened.outputs.first)
        XCTAssertEqual(result.lastPathComponent, "City study (2).jpg")
        XCTAssertTrue(try ConversionEngine().targets(for: result).contains(.png))
        XCTAssertEqual(reopened.jobs.last?.jpegQuality, 0.65)
        let attrs = try FileManager.default.attributesOfItem(atPath: store.path)
        XCTAssertEqual((attrs[.posixPermissions] as? NSNumber)?.uint16Value, 0o600)
        reopened.clearHistory()
        reopened.removePreset(preset.id)
        XCTAssertTrue(try WorkflowStore.load(store).jobs.isEmpty)
        XCTAssertTrue(try WorkflowStore.load(store).presets.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.path))
    }

    func testPauseAfterCurrentFileThenCancelAndRetryRemaining() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try image(in: folder, named: "one.png")
        let second = try image(in: folder, named: "two.png")
        let model = PanelModel()
        model.receive([first, second])
        try await wait { model.phase == .ready }
        model.convert(to: .jpeg)
        model.setQueuePaused(true)
        try await wait { model.jobs.first?.status == .queued && model.outputs.count == 1 }
        let id = try XCTUnwrap(model.focusedJob?.id)
        model.cancel(id)
        XCTAssertEqual(model.phase, .cancelled)
        model.retry(id)
        model.setQueuePaused(false)
        try await wait { model.phase == .done }
        XCTAssertEqual(model.outputs.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("one (2).jpg").path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: first.path))
        XCTAssertTrue(FileManager.default.fileExists(atPath: second.path))
    }

    func testNewSelectionDuringExportGetsItsOwnJobAndPreservesFirstOutput() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try image(in: folder, named: "First.png")
        let second = try image(in: folder, named: "Second.png")
        let model = PanelModel()
        model.receive([first])
        try await wait { model.phase == .ready }
        model.convert(to: .jpeg)
        model.receive([second])
        try await wait { model.phase == .ready }
        model.convert(to: .pdf)
        try await wait { model.pendingCount == 0 }
        XCTAssertEqual(model.outputs.map(\.lastPathComponent), ["Second.pdf"])
        XCTAssertEqual(model.jobs.map(\.outputs).flatMap { $0 }.map(\.lastPathComponent), ["First.jpg", "Second.pdf"])
    }

    func testFailureRetrySingleMissingInputAndInterruptedShutdown() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let first = try image(in: folder, named: "First.png")
        let store = folder.appendingPathComponent("session.json")
        let saved = try Data(contentsOf: first)
        let model = PanelModel(storeURL: store)
        model.receive([first])
        try await wait { model.phase == .ready }
        try FileManager.default.removeItem(at: first)
        model.convert(to: .jpeg)
        try await wait { model.phase == .failed }
        try saved.write(to: first)
        let id = try XCTUnwrap(model.focusedJob?.id)
        model.retry(id)
        try await wait { model.phase == .done }
        XCTAssertEqual(model.outputs.count, 1)

        let files = try (0..<12).map { index in
            let target = folder.appendingPathComponent("batch-\(index).png")
            try saved.write(to: target)
            return target
        }
        model.receive(files)
        try await wait { model.phase == .ready }
        model.convert(to: .jpeg)
        await model.finishForTermination()
        let reopened = PanelModel(storeURL: store)
        let interrupted = try XCTUnwrap(reopened.jobs.last)
        XCTAssertEqual(interrupted.status, .interrupted)
        XCTAssertTrue(interrupted.outputs.count <= 1)
        for url in files { XCTAssertEqual(try Data(contentsOf: url), saved) }
        XCTAssertFalse(try FileManager.default.contentsOfDirectory(atPath: folder.path).contains { $0.hasPrefix(".morph-") })
    }

    func testContentSizeLimitKeepsSinglePageRasterFormats() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let image = try image(in: folder, named: "leaf.png")
        let pdf = try ConversionEngine().convert(image, to: .pdf)
        // Extend the whitespace before xref. All object offsets stay valid; update the xref pointer.
        var data = try Data(contentsOf: pdf)
        let pointer = try XCTUnwrap(data.range(of: Data("startxref".utf8), options: .backwards))
        let trailer = try XCTUnwrap(String(data: data[pointer.upperBound...], encoding: .ascii))
        let xref = try XCTUnwrap(trailer.split(whereSeparator: \.isWhitespace).first.flatMap { Int($0) })
        let padding = Data(repeating: 32, count: 48 * 1024 * 1024)
        data.replaceSubrange(pointer.upperBound..., with: Data("\n\(xref + padding.count)\n%%EOF\n".utf8))
        data.insert(contentsOf: padding, at: xref)
        try data.write(to: pdf)
        let model = PanelModel()
        model.receive([pdf])
        try await wait { !model.isBusy }
        XCTAssertEqual(model.phase, .ready)
        XCTAssertEqual(Set(model.formats), [.png, .jpeg])
    }

    func testRecoveryClaimsOnlyTheExactPublishedFileAcrossCrashWindow() throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let file = try image(in: folder, named: "Snapshot.png")
        for replaced in [false, true] {
            let store = folder.appendingPathComponent("case-\(replaced)/workflow.json")
            let job = WorkflowJob(inputs: [file], format: .jpeg, directory: nil, jpegQuality: 0.9,
                                  options: .init(), status: .running)
            // Recreate a process exit after exclusive publication and before the queue save.
            try WorkflowStore(jobs: [job]).save(to: store)
            let receipt = WorkflowReceipt.url(for: store)
            let output = try LocalFileIO.$willPublish.withValue({ staged, output in
                try WorkflowReceipt(job: job.id, index: 0, staged: staged, output: output).write(to: receipt)
            }) {
                try ConversionEngine().convert(file, to: .jpeg)
            }
            if replaced { try Data("A different file".utf8).write(to: output, options: .atomic) }
            let recovered = PanelModel(storeURL: store)
            XCTAssertEqual(recovered.jobs.first?.status, replaced ? .interrupted : .completed)
            XCTAssertEqual(recovered.jobs.first?.outputs, replaced ? [] : [output])
            XCTAssertFalse(FileManager.default.fileExists(atPath: receipt.path))
        }
    }

    func testHistoryLimitPreservesPendingAndInterruptedJobs() throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = folder.appendingPathComponent("workflow.json")
        let file = folder.appendingPathComponent("fixture.png")
        func job(_ status: JobStatus) -> WorkflowJob {
            WorkflowJob(inputs: [file], format: .jpeg, directory: nil, jpegQuality: 0.9, options: .init(), status: status)
        }
        let active = job(.queued), old = job(.interrupted)
        let toCancel = (0..<45).map { _ in job(.queued) }
        try WorkflowStore(jobs: [active, old] + toCancel, paused: true).save(to: store)
        let model = PanelModel(storeURL: store)
        for queued in toCancel { model.cancel(queued.id) }
        XCTAssertEqual(model.jobs.count, 42)
        XCTAssertTrue(model.jobs.contains { $0.id == old.id })
        XCTAssertTrue(model.jobs.contains { $0.id == active.id })
        XCTAssertTrue(model.jobs.contains { $0.id == toCancel.last?.id })
        let secondInstance = PanelModel(storeURL: store)
        XCTAssertNotNil(secondInstance.storageIssue)
        secondInstance.clearHistory()
        XCTAssertEqual(try WorkflowStore.load(store).jobs.count, 42)
    }

    func testRevokedDestinationFailsSafelyAndRecoversWhenAccessReturns() async throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let input = try image(in: folder, named: "Access.png")
        let original = try Data(contentsOf: input)
        let destination = folder.appendingPathComponent("Exports")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: false)
        try FileManager.default.setAttributes([.posixPermissions: 0o500], ofItemAtPath: destination.path)
        let model = PanelModel()
        model.setOutputDirectory(destination)
        model.receive([input])
        try await wait { model.phase == .ready }
        model.convert(to: .jpeg)
        try await wait { !model.isBusy }
        XCTAssertEqual(model.phase, .failed)
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: destination.path).isEmpty)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: destination.path)
        let id = try XCTUnwrap(model.focusedJob?.id)
        model.retry(id)
        try await wait { model.phase == .done }
        XCTAssertEqual(model.outputs.count, 1)
        XCTAssertEqual(try Data(contentsOf: input), original)
    }

    func testUnreadableSourceExplainsReadAccessAndRecoversAfterAccessReturns() async throws {
        let files = FileManager.default
        let folder = try temporaryDirectory()
        defer { try? files.removeItem(at: folder) }
        let source = try image(in: folder, named: "Coast.png")
        let original = try Data(contentsOf: source)
        let before = try files.attributesOfItem(atPath: source.path)
        let model = PanelModel()
        model.receive([source])
        try await wait { model.phase == .ready }
        try files.setAttributes([.posixPermissions: 0], ofItemAtPath: source.path)
        defer { try? files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: source.path) }
        try XCTSkipIf(files.isReadableFile(atPath: source.path), "This process can still read the inaccessible fixture.")

        let expected = "Read access denied. Check Sharing & Permissions in Finder’s Get Info window.\nCoast.png"
        model.convert(to: .jpeg)
        try await wait { model.jobs.first?.status == .failed }
        XCTAssertEqual(model.jobs.first?.message, expected)
        XCTAssertTrue(model.outputs.isEmpty)
        model.receive([source])
        try await wait { model.phase == .failed }
        XCTAssertEqual(model.detail, expected)
        XCTAssertTrue(model.formats.isEmpty)
        XCTAssertEqual(model.jobs.count, 1)
        XCTAssertEqual(try files.contentsOfDirectory(atPath: folder.path), ["Coast.png"])

        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: source.path)
        model.receive([source])
        try await wait { model.phase == .ready }
        XCTAssertTrue(model.formats.contains(.jpeg))
        model.convert(to: .jpeg)
        try await wait { model.phase == .done }
        let output = try XCTUnwrap(model.outputs.first)
        let decoded = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(decoded) as String?, "public.jpeg")
        XCTAssertNotNil(CGImageSourceCreateImageAtIndex(decoded, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary))
        XCTAssertEqual(CGImageSourceGetStatusAtIndex(decoded, 0), .statusComplete)
        XCTAssertEqual(try Data(contentsOf: source), original)
        XCTAssertEqual(try files.attributesOfItem(atPath: source.path)[.systemFileNumber] as? NSNumber,
                       before[.systemFileNumber] as? NSNumber)
    }

    func testDesktopReadDenialNamesTheRelevantSettingOnlyForDesktopItems() throws {
        let desktop = try XCTUnwrap(FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first)
        let source = desktop.appendingPathComponent("Field study/Coast.heic")
        let sibling = desktop.deletingLastPathComponent()
            .appendingPathComponent(desktop.lastPathComponent + " archive/Coast.heic")
        let denied = CocoaError(.fileReadNoPermission)
        let message = PanelModel.message(for: denied, source: source)
        XCTAssertEqual(message, "Read access denied. Check Desktop access in Files & Folders and the file’s permissions.\nCoast.heic")
        XCTAssertFalse(message.contains(source.deletingLastPathComponent().path))
        XCTAssertFalse(PanelModel.message(for: denied, source: sibling).contains("Desktop access"))
        XCTAssertFalse(PanelModel.message(for: CocoaError(.fileReadNoSuchFile), source: source).contains("Desktop access"))
    }

    func testAdvancedExportToAnotherFolderWhileSourceFolderRemainsReadOnly() async throws {
        let files = FileManager.default
        let root = try temporaryDirectory()
        defer { try? files.removeItem(at: root) }
        let sourceFolder = root.appendingPathComponent("Read only", isDirectory: true)
        let destination = root.appendingPathComponent("Exports", isDirectory: true)
        for folder in [sourceFolder, destination] {
            try files.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        }
        let source = sourceFolder.appendingPathComponent("Harbor.heic")
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("fixtures/red-white-64x32.heic")
        let original = try Data(contentsOf: fixture)
        try original.write(to: source, options: .withoutOverwriting)
        let existing = destination.appendingPathComponent("Harbor.jpg")
        let sentinel = Data("existing file".utf8)
        try sentinel.write(to: existing, options: .withoutOverwriting)
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: sourceFolder.path)
        defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: sourceFolder.path) }

        let model = PanelModel()
        let ring = InPlaceOverlay(model: model)
        defer { ring.dismiss() }
        let first = try XCTUnwrap(model.enqueueOverlay([source], format: .jpeg, scope: .images))
        ring.observeJob(first)
        try await wait { model.jobs.first?.status == .failed }
        XCTAssertTrue(ring.state.message?.contains("denied write access") == true)
        XCTAssertTrue(model.jobs[0].outputs.isEmpty)

        let recipe = MediaRecipe(mode: .individual, encoding: .jpeg)
        let preview = try MediaEngine().preview([source], recipe: recipe, index: 0)
        let second = try XCTUnwrap(model.enqueueMedia([source], recipe: recipe, directory: destination))
        ring.observeJob(second)
        try await wait { model.jobs.last?.status == .completed }
        let output = try XCTUnwrap(ring.state.outputs.first)
        XCTAssertEqual(output.path, destination.appendingPathComponent("Harbor (2).jpg").path)
        let jpeg = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
        XCTAssertEqual(CGImageSourceGetType(jpeg) as String?, "public.jpeg")
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(jpeg, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary))
        XCTAssertEqual(CGImageSourceGetStatusAtIndex(jpeg, 0), .statusComplete)
        XCTAssertEqual(image.width, 64)
        XCTAssertEqual(image.height, 32)
        XCTAssertEqual(try Data(contentsOf: output).count, preview.byteCount)
        XCTAssertEqual(try Data(contentsOf: existing), sentinel)
        XCTAssertEqual(try Data(contentsOf: source), original)
        XCTAssertEqual(try files.contentsOfDirectory(atPath: sourceFolder.path), ["Harbor.heic"])
        XCTAssertEqual(Set(try files.contentsOfDirectory(atPath: destination.path)), ["Harbor.jpg", "Harbor (2).jpg"])
        XCTAssertEqual(try files.attributesOfItem(atPath: sourceFolder.path)[.posixPermissions] as? NSNumber, 0o500)
        XCTAssertNil(model.outputDirectory)
        XCTAssertEqual(model.jobs.map(\.status), [.failed, .completed])
    }

    func testPartiallyPublishedRingBatchRetriesOnlyRemainingFileAfterRelaunch() async throws {
        let files = FileManager.default
        let folder = try temporaryDirectory()
        defer { try? files.removeItem(at: folder) }
        let protected = folder.appendingPathComponent("Read only", isDirectory: true)
        try files.createDirectory(at: protected, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: protected.path) }
        let fixture = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("fixtures/red-white-64x32.heic")
        let original = try Data(contentsOf: fixture)
        let inputs = [folder.appendingPathComponent("Morning.heic"), protected.appendingPathComponent("Harbor.heic")]
        let outputs = inputs.map { $0.deletingPathExtension().appendingPathExtension("png") }
        for input in inputs { try original.write(to: input, options: .withoutOverwriting) }
        try files.setAttributes([.posixPermissions: 0o500], ofItemAtPath: protected.path)

        let journal = folder.appendingPathComponent("Workflow/session.json")
        let first = PanelModel(storeURL: journal)
        let overlay = InPlaceOverlay(model: first)
        defer { overlay.dismiss() }
        let id = try XCTUnwrap(first.enqueueOverlay(inputs, format: .png, scope: .images))
        overlay.observeJob(id)
        try await wait { first.jobs.first?.status == .failed }
        let failed = try XCTUnwrap(first.jobs.first)
        XCTAssertEqual(failed.outputCount, 2)
        XCTAssertEqual(failed.outputs.map(\.path), [outputs[0].path])
        XCTAssertTrue(failed.message.contains("Harbor.heic"))
        XCTAssertTrue(failed.message.contains("denied write access"))
        XCTAssertTrue(overlay.state.feedback == .failure)
        XCTAssertFalse(overlay.state.compactReceipt)
        XCTAssertEqual(overlay.state.message, "Saved 1 of 2. " + failed.message)
        try verifyPartialReceipt(overlay.state, expected: "Saved 1 of 2. " + failed.message)
        XCTAssertFalse(files.fileExists(atPath: outputs[1].path))
        let publishedBytes = try Data(contentsOf: outputs[0])
        let publishedInode = try XCTUnwrap(files.attributesOfItem(atPath: outputs[0].path)[.systemFileNumber] as? NSNumber)
        await first.finishForTermination()

        try files.setAttributes([.posixPermissions: 0o700], ofItemAtPath: protected.path)
        let reopened = PanelModel(storeURL: journal)
        XCTAssertEqual(reopened.jobs.first?.id, id)
        XCTAssertEqual(reopened.jobs.first?.status, .failed)
        reopened.retry(id)
        try await wait { reopened.jobs.first?.status == .completed }
        XCTAssertEqual(reopened.jobs.count, 1)
        XCTAssertEqual(reopened.jobs.first?.outputs.map(\.path), outputs.map(\.path))
        XCTAssertEqual(try Data(contentsOf: outputs[0]), publishedBytes)
        XCTAssertEqual(try files.attributesOfItem(atPath: outputs[0].path)[.systemFileNumber] as? NSNumber, publishedInode)
        for (input, output) in zip(inputs, outputs) {
            XCTAssertEqual(try Data(contentsOf: input), original)
            let image = try XCTUnwrap(CGImageSourceCreateWithURL(output as CFURL, nil))
            XCTAssertEqual(CGImageSourceGetType(image) as String?, "public.png")
            let raster = try XCTUnwrap(CGImageSourceCreateImageAtIndex(image, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary))
            XCTAssertEqual(raster.width, 64)
            XCTAssertEqual(raster.height, 32)
            XCTAssertEqual(CGImageSourceGetStatusAtIndex(image, 0), .statusComplete)
            let names = try files.contentsOfDirectory(atPath: input.deletingLastPathComponent().path)
            XCTAssertEqual(names.filter { $0.hasSuffix(".png") }, [output.lastPathComponent])
            XCTAssertFalse(names.contains { $0.hasPrefix(".morph-") })
        }
        await reopened.finishForTermination()
        let saved = try WorkflowStore.load(journal)
        XCTAssertEqual(saved.jobs.first?.status, .completed)
        XCTAssertEqual(saved.jobs.first?.outputs.map(\.path), outputs.map(\.path))
    }

    private func verifyPartialReceipt(_ state: InPlaceRingState, expected: String) throws {
        let directory = try ProcessInfo.processInfo.environment["MORPH_PARTIAL_CAPTURE_DIR"].map { path in
            let url = URL(fileURLWithPath: path).appendingPathComponent(UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        func words(_ text: String) -> String { text.lowercased().filter { $0.isLetter || $0.isNumber } }
        for appearance in [ColorScheme.light, .dark] {
            // A synchronous render of the real queue-driven warning, with a controlled solid accessibility surface.
            let content = InPlaceRingContent(state: state, contrast: .init(solid: true, increased: true), reduceMotion: true)
                .background(appearance == .light ? Color.white : .black).environment(\.colorScheme, appearance)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            let image = try XCTUnwrap(renderer.cgImage)
            if let directory {
                let name = appearance == .light ? "partial-save-light.png" : "partial-save-dark.png"
                let data = try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
                try data.write(to: directory.appendingPathComponent(name), options: .withoutOverwriting)
            }
            let request = VNRecognizeTextRequest()
            request.recognitionLanguages = ["en-US"]
            request.usesLanguageCorrection = false
            try VNImageRequestHandler(cgImage: image).perform([request])
            let visible = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: " ")
            XCTAssertTrue(words(visible).contains(words(expected)), "The complete warning must fit in \(appearance): \(visible)")
        }
    }

    func testUnreadableJournalIsPreserved() throws {
        let folder = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("workflow.json")
        let original = Data("incomplete fixture".utf8)
        try original.write(to: url)
        let model = PanelModel(storeURL: url)
        XCTAssertNotNil(model.storageIssue)
        model.toggleFavorite(.jpeg)
        XCTAssertEqual(try Data(contentsOf: url), original)
    }
}
