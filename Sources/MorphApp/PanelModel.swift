import AppKit
import ConversionCore

enum PanelPhase: Equatable {
    case empty, detecting, ready, running, done, failed, cancelled
}

@MainActor
final class PanelModel: ObservableObject {
    @Published private(set) var phase = PanelPhase.empty
    @Published private(set) var files: [URL] = []
    @Published private(set) var formats: [OutputFormat] = []
    @Published private var operations: [AdvancedOperation] = []
    var hasAdvanced: Bool { !operations.isEmpty }
    @Published private(set) var outputs: [URL] = []
    @Published private(set) var detail = ""
    @Published private(set) var currentIndex = 0
    @Published private(set) var stopping = false
    @Published private(set) var isSample = false
    @Published var busyNotice = false
    @Published private(set) var jobs: [WorkflowJob]
    @Published private(set) var favorites: [OutputFormat]
    @Published private(set) var ringPins: [String: [UUID]]
    @Published private(set) var presets: [ConversionPreset]
    @Published private(set) var outputDirectory: URL?
    @Published private(set) var queuePaused: Bool
    @Published private(set) var storageIssue: String?
    @Published var jpegQuality: Double { didSet { persist() } }
    @Published var contentOptions: ContentOptions { didSet { persist() } }

    var onDismiss: (() -> Void)?
    var isBusy: Bool { phase == .detecting || phase == .running }
    var pendingCount: Int { jobs.filter { $0.status.isPending }.count }
    var focusedJob: WorkflowJob? { jobs.first { $0.id == focusedID } }

    private var focusedID: UUID?
    private var detecting: Task<Void, Never>?
    private var worker: Task<Void, Never>?
    private var sampleURL: URL?
    private let storeURL: URL?
    private var lease: WorkflowLease?
    private var shuttingDown = false

    init(storeURL: URL? = nil) {
        var stored = WorkflowStore()
        var writableURL = storeURL
        if let storeURL {
            do {
                lease = try WorkflowLease(for: storeURL)
                stored = try WorkflowStore.load(storeURL)
            } catch let error as CocoaError where error.code == .fileLocking {
                storageIssue = "Another copy of Morph is saving activity. This session is temporary."
                writableURL = nil
            } catch {
                lease = nil
                storageIssue = "Morph could not read its saved activity. This session is temporary."
                writableURL = nil
            }
        }
        self.storeURL = writableURL
        let receiptURL = writableURL.map(WorkflowReceipt.url(for:))
        let receipt = receiptURL.flatMap(WorkflowReceipt.read)
        var recovered = false
        for index in stored.jobs.indices where [.running, .cancelling].contains(stored.jobs[index].status) {
            recovered = true
            if let receipt, receipt.job == stored.jobs[index].id, receipt.index == stored.jobs[index].outputs.count,
               (0..<stored.jobs[index].outputCount).contains(receipt.index), receipt.wasDelivered {
                stored.jobs[index].outputs.append(receipt.output)
            }
            if stored.jobs[index].outputs.count == stored.jobs[index].outputCount {
                stored.jobs[index].status = .completed
                stored.jobs[index].finished = Date()
            } else {
                stored.jobs[index].status = .interrupted
                stored.jobs[index].message = "Morph closed during export. Check the destination, then retry the remaining files."
            }
        }
        jobs = stored.jobs
        queuePaused = stored.paused || stored.jobs.contains { $0.status == .queued }
        favorites = stored.favorites
        presets = stored.presets
        ringPins = stored.ringPins ?? [:]
        outputDirectory = stored.directory
        jpegQuality = stored.jpegQuality
        contentOptions = stored.contentOptions
        if recovered {
            trimHistory()
            if persist(), let receiptURL { try? FileManager.default.removeItem(at: receiptURL) }
        }
    }

    func chooseFiles() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.prompt = "Choose"
        panel.message = "Choose images, PDFs or Word documents to convert."
        if panel.runModal() == .OK { receive(panel.urls) }
    }

    func receive(_ urls: [URL]) {
        guard phase != .detecting else { busyNotice = true; return }
        guard !urls.isEmpty else { return }
        var seen = Set<URL>()
        let inputs = urls.filter { seen.insert($0.standardizedFileURL).inserted }
        focusedID = nil
        files = inputs
        formats = []
        operations = []
        outputs = []
        stopping = false
        currentIndex = 0
        isSample = inputs.count == 1 && inputs.first == sampleURL
        detail = ""
        phase = .detecting
        detecting = Task.detached(priority: .userInitiated) { [self] in
            do {
                let choices = try Self.inspectSelection(inputs)
                try Task.checkCancellation()
                await detected(choices)
            } catch is CancellationError {
                await detectionFailed(.cancelled, "")
            } catch {
                await detectionFailed(.failed, error.localizedDescription)
            }
        }
    }

    /// Both interfaces inspect the actual bytes before offering an operation.
    nonisolated static func commonTargets(for inputs: [URL]) throws -> [OutputFormat] {
        try inspectSelection(inputs).formats
    }

    struct Capabilities: Sendable {
        let formats: [OutputFormat]
        let scope: RingScope
        let media: [URL: MediaInfo]
        let operations: [AdvancedOperation]

        var hasAdvanced: Bool { !operations.isEmpty }
    }

    nonisolated static func inspectSelection(_ inputs: [URL]) throws -> Capabilities {
        guard !inputs.isEmpty else { return Capabilities(formats: [], scope: .mixed, media: [:], operations: []) }
        var formats = Set(OutputFormat.allCases)
        var scopes = Set<RingScope>()
        var media = [URL: MediaInfo]()
        for input in inputs {
            try Task.checkCancellation()
            do {
                let item = try access(input) { try inspectFile(input) }
                formats.formIntersection(item.formats)
                scopes.insert(item.scope)
                media[input] = item.media
            } catch is CancellationError { throw CancellationError() }
            catch { throw NSError(domain: "Morph.Selection", code: 1, userInfo: [
                NSLocalizedDescriptionKey: message(for: error, source: input)
            ]) }
        }
        let operations = AdvancedOperation.available(for: inputs, media: media, allowsSlides: formats.contains(.pptx))
        return Capabilities(formats: OutputFormat.allCases.filter(formats.contains),
                            scope: scopes.count == 1 ? scopes.first ?? .mixed : .mixed,
                            media: media, operations: operations)
    }

    private nonisolated static func inspectFile(_ input: URL) throws -> (formats: [OutputFormat], scope: RingScope, media: MediaInfo?) {
        let item: MediaInfo
        do {
            item = try MediaEngine().inspect(input)
        } catch let error as CocoaError where error.code == .fileReadNoPermission {
            throw error
        } catch {
            try Task.checkCancellation()
            let document = try ContentEngine().inspect(input)
            guard !document.formats.isEmpty else { throw error }
            return (document.formats, document.isPDF ? .pdfs : .documents, nil)
        }
        if !item.isPDF { return (item.quickFormats, .images, item) }
        try Task.checkCancellation()
        let formats = (try? ContentEngine().targets(for: input)) ?? []
        try Task.checkCancellation()
        return (item.quickFormats + formats, .pdfs, item)
    }

    private func detected(_ choices: Capabilities) {
        if stopping { detectionFailed(.cancelled, ""); return }
        if choices.formats.isEmpty && !choices.hasAdvanced {
            detectionFailed(.failed, "These files have no shared output format. Choose them separately.")
            return
        }
        formats = choices.formats
        operations = choices.operations
        phase = .ready
        detecting = nil
    }

    private func detectionFailed(_ state: PanelPhase, _ message: String) {
        phase = state
        detail = message
        stopping = false
        detecting = nil
    }

    func outlinePreview() async throws -> [String] {
        guard let input = files.first else { return [] }
        let task = Task.detached(priority: .userInitiated) {
            try Self.access(input) { try ContentEngine().outline(for: input) }
        }
        return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    func convert(to format: OutputFormat) {
        enqueue(format, directory: outputDirectory, quality: jpegQuality, options: contentOptions)
    }

    func canApply(_ preset: ConversionPreset) -> Bool {
        guard phase == .ready, !shuttingDown else { return false }
        if let recipe = preset.media {
            return operations.contains(.images) && recipe.mode == .individual && MediaEncoding.available.contains(recipe.encoding)
        }
        return formats.contains(preset.format)
    }

    func apply(_ preset: ConversionPreset) {
        guard canApply(preset) else { return }
        if let recipe = preset.media {
            _ = enqueueMedia(files, recipe: recipe, directory: preset.directory, focus: true)
            return
        }
        enqueue(preset.format, directory: preset.directory, quality: preset.jpegQuality, options: preset.options)
    }

    private func enqueue(_ format: OutputFormat, directory: URL?, quality: Double, options: ContentOptions) {
        guard phase == .ready, formats.contains(format), !shuttingDown else { return }
        let job = WorkflowJob(inputs: files, format: format, directory: directory, jpegQuality: quality, options: options)
        focusedID = job.id
        submit(job)
    }

    /// The floating ring owns its selection independently of the workbench.
    func enqueueOverlay(_ inputs: [URL], format: OutputFormat, scope: RingScope) -> UUID? {
        guard !shuttingDown, !inputs.isEmpty else { return nil }
        let pin = applicablePins(for: scope, inputCount: inputs.count).first { $0.format == format }
        if let recipe = pin?.media {
            return enqueueMedia(inputs, recipe: recipe, directory: pin?.directory)
        }
        return enqueueConfigured(inputs, format: format, directory: pin.map(\.directory) ?? outputDirectory,
                                 quality: pin?.jpegQuality ?? jpegQuality, options: pin?.options ?? contentOptions)
    }

    func enqueueConfigured(_ inputs: [URL], format: OutputFormat, directory: URL?, quality: Double,
                           options: ContentOptions, focus: Bool = false) -> UUID? {
        guard !shuttingDown, !inputs.isEmpty else { return nil }
        let job = WorkflowJob(inputs: inputs, format: format, directory: directory, jpegQuality: quality, options: options)
        if focus { focusedID = job.id }
        submit(job)
        return job.id
    }

    func enqueueMedia(_ inputs: [URL], recipe: MediaRecipe, directory: URL?, focus: Bool = false) -> UUID? {
        guard !shuttingDown, !inputs.isEmpty, recipe.outputCount(for: inputs) > 0,
              let format = OutputFormat(rawValue: recipe.encoding.rawValue) else { return nil }
        var job = WorkflowJob(inputs: inputs, format: format, directory: directory,
                              jpegQuality: recipe.quality, options: contentOptions)
        job.media = recipe
        if focus { focusedID = job.id }
        submit(job)
        return job.id
    }

    func pinnedPresets(for scope: RingScope) -> [ConversionPreset] {
        (ringPins[scope.rawValue] ?? []).compactMap { id in presets.first { $0.id == id } }
    }

    func pin(_ preset: ConversionPreset, to scope: RingScope) {
        var pins = pinnedPresets(for: scope)
        if let previous = pins.firstIndex(where: { $0.format == preset.format }) {
            pins[previous] = preset
        } else {
            pins.append(preset)
        }
        ringPins[scope.rawValue] = pins.map(\.id)
        persist()
    }

    func unpin(_ id: UUID, from scope: RingScope) {
        ringPins[scope.rawValue]?.removeAll { $0 == id }
        persist()
    }

    func movePin(_ id: UUID, in scope: RingScope, by offset: Int) {
        guard var pins = ringPins[scope.rawValue], let index = pins.firstIndex(of: id),
              pins.indices.contains(index + offset) else { return }
        pins.swapAt(index, index + offset)
        ringPins[scope.rawValue] = pins
        persist()
    }

    private func applicablePins(for scope: RingScope, inputCount: Int) -> [ConversionPreset] {
        pinnedPresets(for: scope).filter { $0.media == nil || inputCount <= MediaEngine.maximumInputCount }
    }

    func ringFormats(_ available: [OutputFormat], scope: RingScope, inputCount: Int) -> [OutputFormat] {
        let pins = applicablePins(for: scope, inputCount: inputCount).filter {
            available.contains($0.format) || (scope == .images && $0.media?.mode == .individual)
        }.map(\.format)
        var result = pins
        for format in favorites + available where available.contains(format) && !result.contains(format) { result.append(format) }
        return result
    }

    func ringTitle(for format: OutputFormat, scope: RingScope, inputCount: Int) -> String {
        applicablePins(for: scope, inputCount: inputCount).first { $0.format == format }?.name ?? format.panelTitle
    }

    func saveImagePreset(name: String, recipe: MediaRecipe, directory: URL?) {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, recipe.mode == .individual,
              let format = OutputFormat(rawValue: recipe.encoding.rawValue) else { return }
        let preset = ConversionPreset(name: title, format: format, directory: directory, jpegQuality: recipe.quality,
                                      options: contentOptions, media: recipe)
        presets.append(preset)
        pin(preset, to: .images)
    }

    private func submit(_ job: WorkflowJob) {
        jobs.append(job)
        refreshSelection(job)
        persist()
        pump()
    }

    private func pump() {
        guard !shuttingDown, worker == nil, !queuePaused,
              let index = jobs.firstIndex(where: { $0.status == .queued }) else { return }
        let job = jobs[index]
        guard job.outputs.count < job.outputCount else { return }
        let cursor = job.outputs.count
        let input = job.inputs[job.media?.inputIndex(forOutput: cursor) ?? cursor]
        jobs[index].status = .running
        refreshSelection(jobs[index])
        let saved = persist()
        let receiptURL = saved ? storeURL.map(WorkflowReceipt.url(for:)) : nil
        worker = Task.detached(priority: .userInitiated) { [self] in
            do {
                try Task.checkCancellation()
                let prepare: (@Sendable (URL, URL) throws -> Void)?
                if let receiptURL {
                    prepare = { staged, output in
                        try WorkflowReceipt(job: job.id, index: job.outputs.count, staged: staged,
                                            output: output).write(to: receiptURL)
                    }
                } else { prepare = nil }
                let output = try LocalFileIO.$willPublish.withValue(prepare) {
                    if let recipe = job.media {
                        let scoped = (job.inputs + [job.directory].compactMap { $0 }).filter { $0.startAccessingSecurityScopedResource() }
                        defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
                        return try MediaEngine().deliver(job.inputs, recipe: recipe, outputIndex: cursor, directory: job.directory)
                    }
                    return try Self.access(input) {
                        try Self.access(job.directory) {
                            if job.format.isContent {
                                return try ContentEngine().convert(input, to: job.format, directory: job.directory, options: job.options)
                            }
                            return try ConversionEngine().convert(input, to: job.format, directory: job.directory, jpegQuality: job.jpegQuality)
                        }
                    }
                }
                await completedItem(job.id, output: output, failure: nil)
            } catch is CancellationError {
                await completedItem(job.id, output: nil, failure: nil)
            } catch {
                await completedItem(job.id, output: nil, failure: Self.message(for: error, source: input))
            }
        }
    }

    private func completedItem(_ id: UUID, output: URL?, failure: String?) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        worker = nil
        var job = jobs[index]
        if let output { job.outputs.append(output) }
        if job.outputs.count == job.outputCount {
            job.status = .completed
        } else if shuttingDown {
            job.status = .interrupted
        } else if job.status == .cancelling || (output == nil && failure == nil) {
            job.status = .cancelled
        } else if let failure {
            job.status = .failed
            job.message = failure
        } else {
            job.status = .queued
        }
        if !job.status.isPending { job.finished = Date() }
        // The in-place receipt consumes the first terminal snapshot, including its reason.
        jobs[index] = job
        refreshSelection(job)
        if !job.status.isPending { trimHistory() }
        if persist(), let storeURL {
            try? FileManager.default.removeItem(at: WorkflowReceipt.url(for: storeURL))
        }
        pump()
    }

    private func refreshSelection(_ job: WorkflowJob) {
        guard job.id == focusedID else { return }
        outputs = job.outputs
        currentIndex = min(job.outputs.count, job.outputCount - 1)
        stopping = job.status == .cancelling
        detail = job.message
        switch job.status {
        case .queued, .running, .cancelling: phase = .running
        case .failed, .interrupted: phase = .failed
        case .completed: phase = .done
        case .cancelled: phase = .cancelled
        }
    }

    func focus(_ id: UUID) {
        guard let job = jobs.first(where: { $0.id == id }) else { return }
        focusedID = id
        refreshSelection(job)
    }

    func cancel(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }) else { return }
        switch jobs[index].status {
        case .running:
            jobs[index].status = .cancelling
            worker?.cancel()
        case .queued:
            jobs[index].status = .cancelled
            jobs[index].finished = Date()
        default: return
        }
        refreshSelection(jobs[index])
        trimHistory()
        persist()
    }

    func retry(_ id: UUID) {
        guard let index = jobs.firstIndex(where: { $0.id == id }), jobs[index].status.canRetry else { return }
        jobs[index].status = .queued
        jobs[index].finished = nil
        jobs[index].message = ""
        refreshSelection(jobs[index])
        persist()
        pump()
    }

    func cancelActiveWork() {
        if phase == .detecting {
            stopping = true
            detecting?.cancel()
        } else if let focusedID { cancel(focusedID) }
    }

    func setQueuePaused(_ paused: Bool) {
        queuePaused = paused
        persist()
        pump()
    }

    func toggleFavorite(_ format: OutputFormat) {
        if favorites.contains(format) { favorites.removeAll { $0 == format } }
        else { favorites.append(format) }
        persist()
    }

    func chooseOutputDirectory() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.canCreateDirectories = true
        panel.prompt = "Choose Folder"
        panel.message = "Save future conversions in this folder."
        if panel.runModal() == .OK { setOutputDirectory(panel.url) }
    }

    func setOutputDirectory(_ url: URL?) { outputDirectory = url; persist() }

    func savePreset(named name: String, format: OutputFormat) {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        presets.append(ConversionPreset(name: name, format: format, directory: outputDirectory,
                                        jpegQuality: jpegQuality, options: contentOptions))
        persist()
    }

    func removePreset(_ id: UUID) {
        presets.removeAll { $0.id == id }
        for scope in RingScope.allCases { ringPins[scope.rawValue]?.removeAll { $0 == id } }
        persist()
    }

    func clearHistory() { jobs.removeAll { !$0.status.isPending }; persist() }

    private func trimHistory() {
        let finished = jobs.filter { !$0.status.isPending && $0.status != .interrupted }
        guard finished.count > 40 else { return }
        let oldest = finished.sorted { ($0.finished ?? $0.created) < ($1.finished ?? $1.created) }.dropLast(40)
        let ids = Set(oldest.map(\.id))
        if !ids.isEmpty { jobs.removeAll { ids.contains($0.id) } }
    }

    @discardableResult
    private func persist() -> Bool {
        guard let storeURL, lease != nil else { return false }
        let store = WorkflowStore(jobs: jobs, paused: queuePaused, favorites: favorites, presets: presets, ringPins: ringPins,
                                  directory: outputDirectory, jpegQuality: jpegQuality, contentOptions: contentOptions)
        do { try store.save(to: storeURL); storageIssue = nil; return true }
        catch {
            storageIssue = "Activity could not be saved. Check the available space and folder permissions."
            return false
        }
    }

    private nonisolated static func access<T>(_ url: URL?, _ work: () throws -> T) rethrows -> T {
        let scoped = url?.startAccessingSecurityScopedResource() ?? false
        defer { if scoped { url?.stopAccessingSecurityScopedResource() } }
        return try work()
    }

    nonisolated static func message(for error: Error, source: URL) -> String {
        if let denied = error as? CocoaError, denied.code == .fileReadNoPermission {
            let desktop = FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask).first
            let onDesktop = desktop.map { source.standardizedFileURL.pathComponents.starts(with: $0.standardizedFileURL.pathComponents) } ?? false
            let advice = onDesktop
                ? "Check Desktop access in Files & Folders and the file’s permissions."
                : "Check Sharing & Permissions in Finder’s Get Info window."
            return "Read access denied. \(advice)\n\(source.lastPathComponent)"
        }
        let reason = (error as? LocalizedError)?.errorDescription ?? "Check that the file is readable and the destination folder is writable."
        return "\(source.lastPathComponent) — \(reason)"
    }

    func escape() {
        if isBusy { cancelActiveWork() } else { onDismiss?() }
    }

    func shutdown() {
        shuttingDown = true
        detecting?.cancel()
        worker?.cancel()
        persist()
    }

    func finishForTermination() async {
        let currentWorker = worker
        let currentDetection = detecting
        shutdown()
        await currentWorker?.value
        await currentDetection?.value
        persist()
        lease = nil
    }

    func trySample() {
        guard phase != .detecting else { return }
        do {
            if let sampleURL, FileManager.default.fileExists(atPath: sampleURL.path) {
                receive([sampleURL]); return
            }
            let url = try PanelSample.create()
            sampleURL = url
            receive([url])
        } catch { detectionFailed(.failed, "The sample could not be created. Check your available disk space.") }
    }
}
