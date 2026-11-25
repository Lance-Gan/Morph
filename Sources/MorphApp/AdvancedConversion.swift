import AppKit
import QuickLook
@preconcurrency import QuickLookThumbnailing
import ConversionCore
import SwiftUI
import UniformTypeIdentifiers

/// Run only work explicitly requested in the inspector. A closed view cancels its decoder.
private func inspectInBackground<T: Sendable>(_ files: [URL] = [], _ work: @escaping @Sendable () throws -> T) async throws -> T {
    let task = Task.detached(priority: .userInitiated) {
        let scopes = files.filter { $0.startAccessingSecurityScopedResource() }
        defer { scopes.forEach { $0.stopAccessingSecurityScopedResource() } }
        try Task.checkCancellation()
        return try work()
    }
    return try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
}

@MainActor
func copyRecognizedText(_ files: [URL], to pasteboard: NSPasteboard, isCurrent: () -> Bool) async throws -> Bool {
    let text = try await inspectInBackground(files) { try MediaEngine().recognizedText(files) }
    try Task.checkCancellation()
    guard isCurrent() else { throw CancellationError() }
    pasteboard.clearContents()
    return pasteboard.setString(text, forType: .string)
}

enum AdvancedOperation: String, CaseIterable, Sendable {
    case images = "Convert images", merge = "Combine PDF", pages = "Export pages", extract = "Extract PDF"
    case text = "Copy text", slides = "Create slides"

    static func available(for inputs: [URL], media: [URL: MediaInfo], allowsSlides: Bool) -> [Self] {
        var choices = [Self]()
        if (1...MediaEngine.maximumInputCount).contains(inputs.count) {
            let items = inputs.compactMap { media[$0] }
            if items.count == inputs.count {
                let pages = items.reduce(0) { $0 + $1.pageCount }
                if items.allSatisfy({ !$0.isPDF }) { choices.append(.images) }
                if items.count > 1, pages <= MediaEngine.maximumPDFPages { choices.append(.merge) }
                if items.count == 1, items[0].isPDF { choices += [.pages, .extract] }
                if pages <= MediaEngine.maximumOCRPages { choices.append(.text) }
            }
        }
        if allowsSlides { choices.append(.slides) }
        return choices
    }
}

struct AdvancedConversion: View {
    @ObservedObject var model: PanelModel
    @State private var inputs: [URL]
    @State private var info: [URL: MediaInfo] = [:]
    @State private var operations: [AdvancedOperation] = []
    @State private var operation = AdvancedOperation.images
    @State private var encoding = MediaEncoding.jpeg
    @State private var paper = MediaPaper.original
    @State private var pages = ""
    @State private var longEdge = ""
    @State private var outputName = ""
    @State private var quality: Double
    @State private var directory: URL?
    @State private var editingPreset = false
    @State private var presetName = ""
    @State private var previewIndex = 0
    @State private var previewRequest: PreviewRequest?
    @State private var encoded: MediaPreview?
    @State private var previewBytes: Int64?
    @State private var reading = true
    @State private var copying = false
    @State private var taskID: UUID?
    @State private var message = ""
    @State private var reorderToken = UUID()
    let submitted: (UUID) -> Void
    let close: () -> Void

    init(model: PanelModel, inputs: [URL], submitted: @escaping (UUID) -> Void, close: @escaping () -> Void) {
        self.model = model
        _inputs = State(initialValue: inputs)
        _quality = State(initialValue: model.jpegQuality)
        _directory = State(initialValue: model.outputDirectory)
        self.submitted = submitted
        self.close = close
    }

    private struct PreviewRequest: Equatable {
        let inputs: [URL]
        let recipe: MediaRecipe
        let index: Int
        // Re-encode on explicit refresh, including external changes to source bytes.
        let id = UUID()
    }

    private func recipe() throws -> MediaRecipe {
        let mode: MediaMode
        switch operation {
        case .images: mode = .individual
        case .merge: mode = .merge
        case .pages: mode = .pages
        case .extract: mode = .extract
        default: throw CocoaError(.featureUnsupported)
        }
        let count = inputs.first.flatMap { info[$0]?.pageCount } ?? 1
        let selected = mode == .pages || mode == .extract ? try MediaRecipe.selectedPages(pages, count: count) : nil
        let pixels = longEdge.trimmingCharacters(in: .whitespacesAndNewlines)
        let resize = mode == .individual || (mode == .pages && encoding != .pdf)
        if resize, !pixels.isEmpty, !(1...32000).contains(Int(pixels) ?? 0) {
            throw NSError(domain: "Morph.ImageSize", code: 1, userInfo: [NSLocalizedDescriptionKey: "Enter a longest edge between 1 and 32,000 pixels."])
        }
        let filename = outputName.trimmingCharacters(in: .whitespacesAndNewlines)
        return MediaRecipe(mode: mode, encoding: mode == .merge || mode == .extract ? .pdf : encoding,
                           longEdge: resize ? Int(pixels) : nil, quality: quality, name: filename.isEmpty ? nil : filename,
                           pageCount: count, pages: selected, paper: mode == .merge ? paper : .original)
    }

    private var pageChoices: Int {
        switch operation {
        case .merge: inputs.reduce(0) { $0 + (info[$1]?.pageCount ?? 0) }
        case .extract, .pages: (try? recipe().pages?.count) ?? 0
        default: inputs.count
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("File actions").font(.title2.weight(.semibold))
                Spacer()
                Button { close() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Close file actions").buttonStyle(.plain).keyboardShortcut(.cancelAction)
            }.padding(18)
            Divider()
            if reading { ProgressView("Checking selection…").frame(maxWidth: .infinity, maxHeight: .infinity) }
            else {
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            Text(inputs.count == 1 ? inputs[0].lastPathComponent : "\(inputs.count) selected files")
                                .lineLimit(1).truncationMode(.middle).foregroundStyle(.secondary)
                            if !operations.isEmpty {
                                Picker("Action", selection: $operation) {
                                    ForEach(operations, id: \.self) { Text($0.rawValue).tag($0) }
                                }
                                if operation == .slides {
                                    PresentationEditor(files: inputs, initial: model.contentOptions) { options in
                                        if let id = model.enqueueConfigured(inputs, format: .pptx, directory: directory,
                                                                           quality: quality, options: options) { submitted(id) }
                                    }
                                } else if operation == .text {
                                    Text("Recognize text locally and copy it to the system clipboard.").foregroundStyle(.secondary)
                                    Button(copying ? "Reading text…" : "Copy recognized text") {
                                        message = ""
                                        copying = true
                                        taskID = UUID()
                                    }.disabled(copying)
                                } else { mediaControls }
                            }
                            if !message.isEmpty { Text(message).font(.callout).textSelection(.enabled).id("actionMessage") }
                        }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .onChange(of: encoded != nil) { _, ready in
                        if ready { reader.scrollTo("encodedPreview", anchor: .bottom) }
                    }
                    .onChange(of: message) { _, message in
                        if !message.isEmpty { reader.scrollTo("actionMessage", anchor: .bottom) }
                    }
                }
                if !operations.isEmpty && operation != .text && operation != .slides {
                    Divider()
                    mediaFooter
                }
            }
        }
        .frame(minWidth: 360, minHeight: 330)
        .task { await inspect() }
        .onChange(of: operation) { _, next in
            if next == .pages { encoding = .png }
            if next == .images && encoding == .pdf { encoding = .jpeg }
            invalidatePreview()
            copying = false
            taskID = nil
        }
        .onChange(of: try? recipe()) { _, _ in invalidatePreview() }
        .onChange(of: inputs) { _, _ in invalidatePreview() }
        .onChange(of: previewIndex) { _, _ in previewRequest = nil; encoded = nil }
        .task(id: previewRequest) {
            guard let request = previewRequest else { return }
            do {
                let (result, size) = try await inspectInBackground(request.inputs) {
                    let preview = try MediaEngine().preview(request.inputs, recipe: request.recipe, index: request.index)
                    let bytes: Int64?
                    if request.recipe.mode == .individual {
                        bytes = try request.inputs[request.index].resourceValues(forKeys: [.fileSizeKey]).fileSize.map(Int64.init)
                    } else { bytes = nil }
                    return (preview, bytes)
                }
                guard !Task.isCancelled, previewRequest == request else { return }
                previewBytes = size
                encoded = result
            } catch {
                guard !Task.isCancelled, previewRequest == request else { return }
                message = error.localizedDescription
                previewRequest = nil
            }
        }
        .task(id: taskID) {
            guard let id = taskID else { return }
            let selection = inputs
            do {
                let copied = try await copyRecognizedText(selection, to: .general) { id == taskID }
                guard id == taskID else { return }
                message = copied ? "Text copied." : "The clipboard could not be updated."
            } catch {
                if !Task.isCancelled, id == taskID { message = error.localizedDescription }
            }
            if id == taskID { copying = false }
        }
    }

    private var mediaFooter: some View {
        let validation = Result { try recipe() }
        let settings = try? validation.get()
        return VStack(alignment: .leading, spacing: 8) {
            if case let .failure(error) = validation {
                Label(error.localizedDescription, systemImage: "exclamationmark.circle")
                    .font(.callout).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Button(encoded == nil ? "Preview result" : "Refresh preview") {
                    if let settings { requestPreview(settings) }
                }.disabled(settings == nil || (previewRequest != nil && encoded == nil))
                Spacer()
                Button("Export") {
                    if let settings, let id = model.enqueueMedia(inputs, recipe: settings, directory: directory) { submitted(id) }
                }
                .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                .disabled(settings == nil)
            }
        }.padding(14)
    }

    private func inspect() async {
        let selection = inputs
        do {
            // The shared selection inspector manages each input's security scope.
            let capabilities = try await inspectInBackground { try PanelModel.inspectSelection(selection) }
            guard !Task.isCancelled else { return }
            info = capabilities.media
            operations = capabilities.operations
            if let first = operations.first { operation = first } else { message = "No advanced actions are available for this selection." }
        } catch { if !Task.isCancelled { message = error.localizedDescription } }
        reading = false
    }

    @ViewBuilder private var mediaControls: some View {
        if operation == .merge {
            Text("Page order").font(.headline)
            ForEach(Array(inputs.enumerated()), id: \.element) { index, url in
                HStack {
                    Image(systemName: "line.3.horizontal").foregroundStyle(.tertiary)
                    Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                    Text(url.lastPathComponent).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button { inputs.swapAt(index, index - 1) } label: { Image(systemName: "arrow.up") }
                        .disabled(index == 0).accessibilityLabel("Move \(url.lastPathComponent) earlier")
                    Button { inputs.swapAt(index, index + 1) } label: { Image(systemName: "arrow.down") }
                        .disabled(index + 1 == inputs.count).accessibilityLabel("Move \(url.lastPathComponent) later")
                }
                .draggable(reorderToken.uuidString + "/" + String(index)) { Text(url.lastPathComponent) }
                .dropDestination(for: String.self) { items, _ in
                    guard let value = items.first, value.hasPrefix(reorderToken.uuidString + "/"),
                          let from = Int(value.dropFirst(37)), inputs.indices.contains(from),
                          from != index else { return false }
                    inputs.move(fromOffsets: IndexSet(integer: from), toOffset: from < index ? index + 1 : index)
                    return true
                }
            }
            if info.values.allSatisfy({ !$0.isPDF }) {
                Picker("Page size", selection: $paper) {
                    Text("Original size").tag(MediaPaper.original)
                    Text("A4").tag(MediaPaper.a4)
                    Text("US Letter").tag(MediaPaper.letter)
                }
            }
        }
        if operation == .pages || operation == .extract {
            LabeledContent("Pages") {
                TextField("Pages", text: $pages, prompt: Text("All, or 3, 1–2")).labelsHidden()
            }
            if let first = inputs.first, let count = info[first]?.pageCount { Text("\(count) source pages").font(.caption).foregroundStyle(.secondary) }
        }
        if operation == .images || operation == .pages {
            Picker("Format", selection: $encoding) {
                ForEach((operation == .pages ? [MediaEncoding.png, .jpeg, .pdf] : [.jpeg, .png]).filter(MediaEncoding.available.contains), id: \.self) { item in
                    Text(item.label).tag(item)
                }
            }.pickerStyle(.segmented)
            if encoding != .pdf {
                LabeledContent("Longest edge") {
                    HStack {
                        TextField("Longest edge", text: $longEdge, prompt: Text("Original size")).labelsHidden()
                            .accessibilityIdentifier("media-long-edge")
                        Text("px").foregroundStyle(.secondary)
                    }
                }
                if encoding == .jpeg {
                    HStack {
                        Slider(value: $quality, in: 0.1...1, step: 0.01) { Text("JPEG quality") }
                        Text(quality.formatted(.percent)).monospacedDigit()
                    }
                    Text("JPEG uses lossy compression and a white background.").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        LabeledContent("Output name") {
            TextField("Output name", text: $outputName, prompt: Text("Use source name")).labelsHidden()
        }
        HStack {
            Label(directory?.lastPathComponent ?? "Source folder", systemImage: "folder").lineLimit(1)
            Spacer()
            if directory != nil { Button("Reset") { directory = nil } }
            Button("Choose…") {
                let picker = NSOpenPanel()
                picker.canChooseFiles = false
                picker.canChooseDirectories = true
                picker.canCreateDirectories = true
                picker.prompt = "Choose folder"
                if picker.runModal() == .OK { directory = picker.url }
            }
        }
        if operation == .images {
            DisclosureGroup("Save as a ring preset", isExpanded: $editingPreset) {
                HStack {
                    TextField("Preset name", text: $presetName, prompt: Text("Client JPEG"))
                    Button("Save and pin") {
                        do {
                            var settings = try recipe()
                            settings.name = nil
                            model.saveImagePreset(name: presetName, recipe: settings, directory: directory)
                            message = "Pinned to the image ring."
                            editingPreset = false
                        } catch { message = error.localizedDescription }
                    }.disabled(presetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (try? recipe()) == nil)
                }
            }
        }
        if pageChoices > 1 {
            Stepper("Preview \(previewIndex + 1) of \(pageChoices)", value: $previewIndex, in: 0...(pageChoices - 1))
        }
        if let encoded {
            HStack(alignment: .top, spacing: 10) {
                sample(sourcePreviewIsPDF ? "Source render · 144 dpi" : "Original", encoded.before, encoded.originalWidth, encoded.originalHeight)
                sample(previewRequest?.recipe.encoding == .pdf ? "PDF render · 144 dpi" : "Encoded", encoded.after, encoded.width, encoded.height)
            }
            let outputBytes = ByteCountFormatter.string(fromByteCount: Int64(encoded.byteCount), countStyle: .file)
            VStack(alignment: .leading, spacing: 3) {
                if let previewBytes {
                    let inputBytes = ByteCountFormatter.string(fromByteCount: previewBytes, countStyle: .file)
                    Text("\(inputBytes) original · \(outputBytes) encoded")
                } else { Text("\(outputBytes) encoded") }
                if previewRequest?.recipe.encoding != .pdf {
                    Text(encoded.outputColor.replacingOccurrences(of: "kCGColorSpace", with: "") +
                         (encoded.hasAlpha ? " · Alpha channel" : " · Opaque"))
                }
            }.font(.caption).foregroundStyle(.secondary).id("encodedPreview")
        } else if previewRequest != nil {
            HStack { ProgressView().controlSize(.small); Text("Encoding preview…"); Button("Cancel") { previewRequest = nil } }
        }
    }

    private var sourcePreviewIsPDF: Bool {
        guard let request = previewRequest else { return false }
        if request.recipe.mode == .merge {
            var page = request.index
            for url in request.inputs {
                guard let source = info[url] else { return false }
                if page < source.pageCount { return source.isPDF }
                page -= source.pageCount
            }
            return false
        }
        let index = request.recipe.inputIndex(forOutput: request.index)
        return request.inputs.indices.contains(index) && info[request.inputs[index]]?.isPDF == true
    }

    private func sample(_ title: String, _ image: CGImage, _ width: Int, _ height: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Image(decorative: image, scale: 1).resizable().scaledToFit().frame(maxWidth: .infinity)
                .frame(height: 100).background(.quaternary, in: RoundedRectangle(cornerRadius: 8))
            Text("\(title) · \(width) × \(height)").font(.caption).monospacedDigit()
        }.accessibilityElement(children: .combine)
    }

    private func requestPreview(_ recipe: MediaRecipe) {
        encoded = nil
        previewBytes = nil
        message = ""
        previewRequest = PreviewRequest(inputs: inputs, recipe: recipe, index: previewIndex)
    }

    private func invalidatePreview() {
        previewRequest = nil
        encoded = nil
        previewIndex = min(previewIndex, max(0, pageChoices - 1))
        message = ""
    }
}

/// A preview owns a private directory containing one validated PowerPoint export.
final class DeckDraft: Sendable {
    let url: URL
    let byteCount: Int64
    private let directory: URL

    init(input: URL, options: ContentOptions) throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Morph-Deck-Preview-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        do {
            let result = try ContentEngine().convert(input, to: .pptx, directory: folder, options: options)
            try Task.checkCancellation()
            guard let size = try result.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 0 else {
                throw CocoaError(.fileReadCorruptFile)
            }
            url = result
            byteCount = Int64(size)
            directory = folder
        } catch {
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}

struct PresentationEditor: View {
    let files: [URL]
    let submit: (ContentOptions) -> Void
    @State private var options: ContentOptions
    @State private var modes: [SlideMode] = []
    @State private var titles: [String] = []
    @State private var failure: String?
    @State private var preparing = true
    @State private var preparedOutline: OutlineRequest?
    @State private var draftID: UUID?
    @State private var draft: DeckDraft?
    @State private var draftError: String?
    @State private var originalPage: CGImage?
    @State private var encodedPage: CGImage?
    @State private var quickLook: URL?

    private var exportOptions: ContentOptions {
        var recipe = options
        if files.count == 1 && options.mode != .visualCopy { recipe.editedTitles = titles }
        return recipe
    }

    private var outlineRequest: OutlineRequest? {
        guard modes.contains(options.mode) else { return nil }
        return OutlineRequest(files: files, options: options)
    }

    private func discardDraft() {
        draftID = nil
        quickLook = nil
        originalPage = nil
        encodedPage = nil
        draft = nil
        draftError = nil
    }

    private func firstPage(of url: URL) async -> CGImage? {
        let generator = QLThumbnailGenerator.shared
        let request = QLThumbnailGenerator.Request(fileAt: url, size: .init(width: 300, height: 190),
                                                   scale: 2, representationTypes: .thumbnail)
        return await withTaskCancellationHandler {
            try? await generator.generateBestRepresentation(for: request).cgImage
        } onCancel: { generator.cancel(request) }
    }

    init(files: [URL], initial: ContentOptions, submit: @escaping (ContentOptions) -> Void) {
        self.files = files
        self.submit = submit
        var clean = initial
        clean.editedTitles = []
        _options = State(initialValue: clean)
    }

    private func label(_ mode: SlideMode) -> String {
        switch mode { case .faithful: "Faithful"; case .presentation: "Presentation"; case .visualCopy: "Visual Copy" }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if !modes.isEmpty {
                Picker("Mode", selection: $options.mode) {
                    ForEach(modes, id: \.self) { mode in Text(label(mode)).tag(mode) }
                }.pickerStyle(.segmented)
            }
            switch options.mode {
            case .faithful:
                Text("Editable reflow. Review columns, figures and inferred headings.").font(.callout)
            case .presentation:
                Text("Select source passages and evidence to fit a slide limit. Review the outline before exporting.").font(.callout)
                Stepper("Up to \(options.targetSlides) slides", value: $options.targetSlides, in: 1...60)
                Picker("Audience", selection: $options.audience) {
                    Text("General").tag(SlideAudience.general)
                    Text("Technical").tag(SlideAudience.technical)
                }
                Picker("Purpose", selection: $options.purpose) {
                    Text("Briefing").tag(SlidePurpose.briefing)
                    Text("Evidence review").tag(SlidePurpose.evidenceReview)
                }
            case .visualCopy:
                Text("Each PDF page becomes a slide image. Its text, figures and tables stay together as pixels.").font(.callout)
            }
            if options.mode != .visualCopy {
                HStack {
                    Picker("Style", selection: $options.style) {
                        Text("Studio").tag(SlideStyle.studio)
                        Text("Paper").tag(SlideStyle.paper)
                    }
                    Picker("Density", selection: $options.density) {
                        Text("Standard").tag(SlideDensity.standard)
                        Text("Concise").tag(SlideDensity.concise)
                    }
                }
            }
            Divider()
            if files.count > 1 { Text("Outline for the first of \(files.count) documents.").font(.caption) }
            if preparing {
                ProgressView("Preparing outline…").controlSize(.small)
            } else if let failure {
                Text(failure).font(.callout).textSelection(.enabled)
            } else {
                Text("\(titles.count) slides").font(.headline)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 5) {
                        ForEach(titles.indices, id: \.self) { index in
                            HStack {
                                Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                                if files.count == 1 && options.mode != .visualCopy {
                                    TextField("Slide \(index + 1) title", text: Binding(
                                        get: { titles.indices.contains(index) ? titles[index] : "" },
                                        set: { value in if titles.indices.contains(index) { titles[index] = value } }
                                    ))
                                        .accessibilityIdentifier("slide-title-\(index + 1)")
                                } else { Text(titles[index]) }
                            }
                        }
                    }
                }.frame(maxHeight: 170)
            }
            if let draft {
                HStack(alignment: .top) {
                    if let originalPage { thumbnail(originalPage, title: "Source") }
                    if let encodedPage { thumbnail(encodedPage, title: "First slide") }
                }
                HStack {
                    Text("\(ByteCountFormatter.string(fromByteCount: draft.byteCount, countStyle: .file)) · PPTX")
                        .font(.caption).foregroundStyle(.secondary)
                    Button("Open preview") { quickLook = draft.url }
                }
            } else if draftID != nil {
                HStack {
                    ProgressView("Generating PowerPoint preview…").controlSize(.small)
                    Button("Cancel preview") { discardDraft() }
                }
            } else if let draftError { Text(draftError).font(.caption).textSelection(.enabled) }
            HStack {
                Button(draft == nil ? "Preview deck" : "Refresh preview") {
                    discardDraft()
                    draftID = UUID()
                }.disabled(draftID != nil && draft == nil)
                Spacer()
                Button("Export PowerPoint") { submit(exportOptions) }.buttonStyle(.borderedProminent)
            }.disabled(preparing || preparedOutline != outlineRequest || titles.isEmpty || failure != nil)
        }
        .quickLookPreview($quickLook)
        .onChange(of: exportOptions) { _, _ in discardDraft() }
        .onChange(of: files) { _, _ in discardDraft() }
        .onDisappear { discardDraft() }
        .task(id: draftID) {
            guard let id = draftID, let input = files.first else { return }
            let snapshot = exportOptions
            do {
                let result = try await inspectInBackground([input]) { try DeckDraft(input: input, options: snapshot) }
                guard !Task.isCancelled, draftID == id, exportOptions == snapshot else { return }
                let source = await firstPage(of: input)
                let slide = await firstPage(of: result.url)
                guard !Task.isCancelled, draftID == id, exportOptions == snapshot else { return }
                originalPage = source
                encodedPage = slide
                draft = result
            } catch {
                guard !Task.isCancelled, draftID == id else { return }
                draftError = error.localizedDescription
                draftID = nil
            }
        }
        .task(id: files) {
            let urls = files
            do {
                let supportedModes = try await inspectInBackground(urls) {
                    var allowed = SlideMode.allCases
                    for url in urls {
                        let supported = try ContentEngine().presentationModes(for: url)
                        allowed = allowed.filter(supported.contains)
                    }
                    return allowed
                }
                guard !Task.isCancelled else { return }
                modes = supportedModes
                if !modes.contains(options.mode) { options.mode = .faithful }
            } catch { if !Task.isCancelled { failure = error.localizedDescription; preparing = false } }
        }
        .task(id: outlineRequest) {
            guard let request = outlineRequest, let file = request.files.first else { return }
            titles = []
            failure = nil
            preparing = true
            do {
                let generated = try await inspectInBackground([file]) { try ContentEngine().slideOutline(for: file, options: request.options) }
                guard !Task.isCancelled, outlineRequest == request else { return }
                titles = generated
                preparedOutline = request
            } catch {
                guard !Task.isCancelled else { return }
                failure = error.localizedDescription
            }
            preparing = false
        }
    }

    private func thumbnail(_ image: CGImage, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Image(decorative: image, scale: 2).resizable().scaledToFit().frame(maxWidth: .infinity).frame(height: 80)
            Text(title).font(.caption).foregroundStyle(.secondary)
        }
    }

    struct OutlineRequest: Equatable, Sendable {
        let files: [URL]
        let options: ContentOptions

        init(files: [URL], options: ContentOptions) {
            self.files = files
            // Rendering a new theme keeps the reviewed outline. Only planning
            // inputs may replace the titles the author has edited.
            var plan = ContentOptions(mode: options.mode)
            if options.mode != .visualCopy { plan.density = options.density }
            if options.mode == .presentation {
                plan.audience = options.audience
                plan.purpose = options.purpose
                plan.targetSlides = options.targetSlides
            }
            self.options = plan
        }
    }
}

@MainActor
final class FileInspectorController: NSObject {
    private var window: FileActionPanel?
    private var sourcePID: pid_t?

    @objc private func environmentChanged(_ notification: Notification) {
        guard window != nil else { return }
        if notification.name == NSWorkspace.activeSpaceDidChangeNotification {
            close()
        } else if NSApp.modalWindow == nil, let sourcePID,
                  let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier != sourcePID {
            close()
        }
    }

    func show(model: PanelModel, inputs: [URL], at point: CGPoint, submitted: @escaping (UUID) -> Void) {
        close()
        guard !inputs.isEmpty, let screen = NSScreen.screens.first(where: { $0.frame.contains(point) }) ?? NSScreen.main else { return }
        let available = screen.visibleFrame
        let size = NSSize(width: min(480, available.width - 12), height: min(590, available.height - 12))
        let panel = FileActionPanel(contentRect: CGRect(origin: .zero, size: size), styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView, .resizable],
                                    backing: .buffered, defer: false)
        panel.title = "Morph File Options"
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isMovableByWindowBackground = true
        panel.level = .popUpMenu
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isReleasedWhenClosed = false
        panel.contentView = NSHostingView(rootView: AdvancedConversion(model: model, inputs: inputs) { [weak self] id in
            self?.close()
            submitted(id)
        } close: { [weak self] in self?.close() })
        panel.handleKey = { [weak self] key in
            guard key.keyCode == 53 else { return false }
            self?.close()
            return true
        }
        panel.setFrame(PanelPlacement.frame(size: size, anchor: point, screen: available), display: false)
        window = panel
        sourcePID = NSWorkspace.shared.frontmostApplication?.processIdentifier
        for name in [NSWorkspace.didActivateApplicationNotification, NSWorkspace.activeSpaceDidChangeNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(environmentChanged(_:)), name: name, object: nil)
        }
        panel.makeKeyAndOrderFront(nil)
    }

    func close() {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        sourcePID = nil
        window?.orderOut(nil)
        window?.contentView = nil
        window?.close()
        window = nil
    }
}
