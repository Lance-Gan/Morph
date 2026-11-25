// Developer-only process fixture. All writes stay in the explicitly supplied, initially empty test directory.
import ConversionCore
import CoreGraphics
import CryptoKit
import Darwin
import Foundation
import ImageIO

@main
struct MediaRecoveryCheck {
    @MainActor
    static func main() async throws {
        let arguments = CommandLine.arguments
        guard arguments.count == 3, ["interrupt", "recover"].contains(arguments[1]) else { throw CocoaError(.fileReadInvalidFileName) }
        let folder = URL(fileURLWithPath: arguments[2], isDirectory: true)
        let fm = FileManager.default
        let source = folder.appendingPathComponent("Test charts.pdf")
        let store = folder.appendingPathComponent("Activity/workflow.json")
        let receipt = WorkflowReceipt.url(for: store)
        if arguments[1] == "interrupt" {
            guard try fm.contentsOfDirectory(atPath: folder.path).isEmpty else { throw CocoaError(.fileWriteFileExists) }
            var box = CGRect(x: 0, y: 0, width: 80, height: 50)
            guard let context = CGContext(source as CFURL, mediaBox: &box, nil) else { throw CocoaError(.fileWriteUnknown) }
            for gray in [0.2, 0.5, 0.8] {
                context.beginPDFPage(nil)
                context.setFillColor(gray: gray, alpha: 1)
                context.fill(box)
                context.endPDFPage()
            }
            context.closePDF()
            let recipe = MediaRecipe(mode: .pages, encoding: .png, pageCount: 3, pages: [3, 1, 2])
            let job = WorkflowJob(inputs: [source], format: .png, directory: nil, jpegQuality: 0.9, options: .init(),
                                  media: recipe, status: .running)
            try WorkflowStore(jobs: [job]).save(to: store)
            _ = try LocalFileIO.$willPublish.withValue({ staged, output in
                try WorkflowReceipt(job: job.id, index: 0, staged: staged, output: output).write(to: receipt)
            }) {
                try MediaEngine().deliver([source], recipe: recipe, outputIndex: 0, directory: nil)
            }
            // Abrupt exit in the real interval after exclusive rename and before saving the queue cursor.
            _exit(73)
        }
        let before = try SHA256.hash(data: Data(contentsOf: source))
        let model = PanelModel(storeURL: store)
        guard model.storageIssue == nil, let job = model.jobs.first, job.status == .interrupted,
              job.outputs.count == 1, job.outputs[0].lastPathComponent.contains("003"),
              !fm.fileExists(atPath: receipt.path) else { throw CocoaError(.fileReadCorruptFile) }
        let firstOutput = try Data(contentsOf: job.outputs[0])
        model.retry(job.id)
        let deadline = ContinuousClock.now + .seconds(20)
        while model.jobs.first?.status.isPending == true, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }
        await model.finishForTermination()
        let stored = try WorkflowStore.load(store)
        guard let finished = stored.jobs.first, finished.status == .completed, finished.outputs.count == 3,
              try Data(contentsOf: finished.outputs[0]) == firstOutput,
              try SHA256.hash(data: Data(contentsOf: source)) == before else { throw CocoaError(.fileReadCorruptFile) }
        for (index, page) in ["003", "001", "002"].enumerated() {
            let file = finished.outputs[index]
            guard file.lastPathComponent == "Test charts — page \(page).png",
                  let src = CGImageSourceCreateWithURL(file as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(src, 0, nil), image.width == 160, image.height == 100 else {
                throw CocoaError(.fileReadCorruptFile)
            }
        }
        guard try fm.contentsOfDirectory(atPath: folder.path).filter({ $0.hasSuffix(".png") }).count == 3,
              !fm.fileExists(atPath: receipt.path) else { throw CocoaError(.fileReadCorruptFile) }
        print("Recovered 1 verified page, resumed 2 remaining pages in 3,1,2 order. All 3 decode. Source SHA-256 and first output match.")
    }
}
