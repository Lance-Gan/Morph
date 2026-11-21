import AppKit
import ConversionCore
import ImageIO
import UniformTypeIdentifiers

enum PanelPhase: Equatable {
    case empty, detecting, ready, running, done, failed, cancelled
}

@MainActor
final class PanelModel: ObservableObject {
    @Published private(set) var phase = PanelPhase.empty
    @Published private(set) var files: [URL] = []
    @Published private(set) var formats: [OutputFormat] = []
    @Published private(set) var outputs: [URL] = []
    @Published private(set) var detail = ""
    @Published private(set) var currentIndex = 0
    @Published private(set) var stopping = false
    @Published private(set) var isSample = false
    @Published var busyNotice = false
    var onDismiss: (() -> Void)?

    var isBusy: Bool { phase == .detecting || phase == .running }

    private var task: Task<Void, Never>?
    private var sampleURL: URL?

    func chooseFiles() {
        guard !isBusy else { busyNotice = true; return }
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "选择"
        panel.message = "选择要在本机转换的图片或单页 PDF"
        if panel.runModal() == .OK { receive(panel.urls) }
    }

    func receive(_ urls: [URL]) {
        guard !isBusy else { busyNotice = true; return }
        guard !urls.isEmpty else { return }
        var seen = Set<URL>()
        let inputs = urls.filter { seen.insert($0).inserted }
        files = inputs
        formats = []
        outputs = []
        stopping = false
        currentIndex = 0
        isSample = inputs.count == 1 && inputs.first == sampleURL
        detail = ""
        phase = .detecting
        task = Task.detached(priority: .userInitiated) { [self] in
            let engine = ConversionEngine()
            var common = Set(OutputFormat.allCases)
            var current = inputs[0]
            do {
                for input in inputs {
                    current = input
                    try Task.checkCancellation()
                    let allowed = try Self.access(input) { try engine.targets(for: input) }
                    common.formIntersection(allowed)
                }
                try Task.checkCancellation()
                let choices = OutputFormat.allCases.filter(common.contains)
                await detected(choices)
            } catch is CancellationError {
                await finish(.cancelled)
            } catch {
                await finish(.failed, detail: "“\(current.lastPathComponent)” · \(error.localizedDescription)")
            }
        }
    }

    private func detected(_ choices: [OutputFormat]) {
        if stopping {
            finish(.cancelled)
        } else if choices.isEmpty {
            finish(.failed, detail: files.count == 1 ? "这个文件没有可用的目标格式。请选择 PNG、JPEG、HEIC 或单页 PDF。" : "这些文件没有共同的目标格式。请分开选择。")
        } else {
            formats = choices
            finish(.ready)
        }
    }

    func convert(to format: OutputFormat) {
        guard phase == .ready, formats.contains(format) else { return }
        let inputs = files
        phase = .running
        currentIndex = 0
        task = Task.detached(priority: .userInitiated) { [self] in
            let engine = ConversionEngine()
            var current = inputs[0]
            do {
                for (index, input) in inputs.enumerated() {
                    current = input
                    try Task.checkCancellation()
                    await starting(index)
                    let output = try Self.access(input) { try engine.convert(input, to: format) }
                    await delivered(output)
                }
                await finish(.done)
            } catch is CancellationError {
                await finish(.cancelled)
            } catch {
                await finish(.failed, detail: "“\(current.lastPathComponent)” · \(error.localizedDescription)")
            }
        }
    }

    private nonisolated static func access<T>(_ input: URL, _ work: () throws -> T) rethrows -> T {
        let scoped = input.startAccessingSecurityScopedResource()
        defer { if scoped { input.stopAccessingSecurityScopedResource() } }
        return try work()
    }

    private func starting(_ index: Int) { currentIndex = index }

    private func delivered(_ output: URL) { outputs.append(output) }

    private func finish(_ state: PanelPhase, detail message: String = "") {
        detail = message
        phase = state
        stopping = false
        task = nil
    }

    func cancelActiveWork() {
        guard isBusy else { return }
        stopping = true
        task?.cancel()
    }

    func escape() {
        if isBusy { cancelActiveWork() } else { onDismiss?() }
    }

    func trySample() {
        guard !isBusy else { return }
        do {
            if let sampleURL, FileManager.default.fileExists(atPath: sampleURL.path) {
                receive([sampleURL])
                return
            }
            let url = try PanelSample.create()
            sampleURL = url
            receive([url])
        } catch {
            finish(.failed, detail: "无法创建本机样例。\(error.localizedDescription)")
        }
    }
}

/// A small, locally generated landscape. The sample and its derived files live together.
private enum PanelSample {
    static func create() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Morph-Sample-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let url = directory.appendingPathComponent("山形样例.png")
        let width = 320, height = 192
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
            throw CocoaError(.fileWriteUnknown)
        }
        ctx.setFillColor(red: 0.98, green: 0.89, blue: 0.73, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        ctx.setFillColor(red: 0.91, green: 0.42, blue: 0.24, alpha: 1)
        ctx.fillEllipse(in: CGRect(x: 206, y: 97, width: 58, height: 58))
        for (peak, color) in [(CGPoint(x: 62, y: 120), CGColor(srgbRed: 0.32, green: 0.55, blue: 0.51, alpha: 1)),
                              (CGPoint(x: 178, y: 92), CGColor(srgbRed: 0.12, green: 0.36, blue: 0.36, alpha: 1))] {
            ctx.setFillColor(color)
            ctx.move(to: CGPoint(x: peak.x - 160, y: 0))
            ctx.addLine(to: peak)
            ctx.addLine(to: CGPoint(x: peak.x + 160, y: 0))
            ctx.fillPath()
        }
        guard let image = ctx.makeImage(),
              let writer = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(writer, image, nil)
        guard CGImageDestinationFinalize(writer) else { throw CocoaError(.fileWriteUnknown) }
        return url
    }
}
