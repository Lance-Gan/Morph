import AppKit
import ConversionCore
import QuickLook
import SwiftUI

extension OutputFormat {
    var panelTitle: String {
        switch self {
        case .markdown: "Markdown"
        case .pptx: "Slides"
        case .opml: "Outline"
        default: rawValue.uppercased()
        }
    }
    var listTitle: String {
        switch self {
        case .pptx: "PowerPoint (.pptx)"
        case .opml: "Outline (.opml)"
        case .markdown: "Markdown (.md)"
        default: panelTitle
        }
    }
    var panelSymbol: String {
        switch self {
        case .jpeg: "photo"
        case .png: "square.on.square"
        case .pdf: "doc.richtext"
        case .markdown: "text.alignleft"
        case .pptx: "rectangle.on.rectangle.angled"
        case .opml: "list.bullet.indent"
        }
    }
    var panelHint: String {
        switch self {
        case .jpeg: "Save a compressed JPEG with a white background."
        case .png: "Save a lossless PNG."
        case .pdf: "Create a single-page PDF for each image."
        case .markdown: "Extract the document into readable Markdown."
        case .pptx: "Review the outline and export editable PowerPoint slides."
        case .opml: "Export a structured outline as OPML."
        }
    }
    var panelTint: Color {
        switch self {
        case .jpeg: .orange
        case .png: .teal
        case .pdf: .indigo
        case .pptx: .pink
        case .markdown: .blue
        case .opml: .purple
        }
    }
}

extension Notification.Name {
    static let morphShowActivity = Notification.Name("Morph.ShowActivity")
}

private enum PanelSheet: String, Identifiable {
    case activity, options, slides
    var id: String { rawValue }
}

struct PanelView: View {
    @ObservedObject var model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var compact = false
    @State private var dropTarget = false
    @State private var sheet: PanelSheet?
    @State private var preview: URL?
    @State private var recentFormat: OutputFormat?

    private var radial: Bool { model.phase == .ready && !compact }
    private var selection: String {
        model.files.count == 1 ? model.files[0].lastPathComponent : "\(model.files.count) files"
    }
    private var formats: [OutputFormat] {
        let available = model.formats
        var preferred = model.favorites.filter(available.contains)
        if let recentFormat, available.contains(recentFormat), !preferred.contains(recentFormat) { preferred.append(recentFormat) }
        return preferred + available.filter { !preferred.contains($0) }
    }
    private func reason(_ format: OutputFormat) -> String? {
        if model.favorites.contains(format) { return "Favorite" }
        if format == recentFormat { return "Recently used" }
        return nil
    }

    private func loadRecommendation() {
        recentFormat = model.jobs.reversed().first { $0.status == .completed && model.formats.contains($0.format) }?.format
    }

    private var actions: [PetalAction] {
        let choices = formats.prefix(4).enumerated().map { i, f in
            PetalAction(id: "convert-" + f.rawValue, title: f.panelTitle, hint: [reason(f), f.panelHint].compactMap { $0 }.joined(separator: ". "),
                        symbol: f.panelSymbol, tint: f.panelTint, key: Character(String(i + 1))) {
                choose(f)
            }
        }
        return choices + [
            PetalAction(id: "source-preview", title: "Preview", hint: "Quick Look the selected files.",
                        symbol: "eye", tint: .secondary, key: "p") { preview = model.files.first },
            PetalAction(id: "more-actions", title: "More", hint: "View every available action and conversion options.",
                        symbol: "ellipsis", tint: .secondary, key: "m") { compact = true }
        ]
    }

    var body: some View {
        ZStack {
            if radial {
                PetalMenu(files: model.files, actions: actions)
                    .padding(.horizontal, 22).padding(.vertical, 53)
                    .transition(reduceMotion ? .identity : .opacity.combined(with: .scale(scale: 0.96)))
            } else {
                RoundedRectangle(cornerRadius: 24).fill(Color(nsColor: .windowBackgroundColor))
                    .overlay { RoundedRectangle(cornerRadius: 24).stroke(.primary.opacity(0.15)) }
                ScrollView {
                    VStack(alignment: .leading, spacing: 15) {
                        switch model.phase {
                        case .empty: welcome
                        case .ready: targets
                        case .detecting, .running: processing
                        case .failed, .cancelled, .done: result
                        }
                    }
                    .padding(.horizontal, 28).padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }.padding(.top, 56).padding(.bottom, 49)
            }
            VStack(spacing: 0) {
                header
                Spacer(minLength: 0)
                footer
            }.padding(12)
        }
        .frame(minWidth: 450, minHeight: 375)
        .overlay {
            if dropTarget {
                RoundedRectangle(cornerRadius: 24).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [8, 4]))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            compact = false
            model.receive(urls)
            return true
        } isTargeted: { dropTarget = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: radial)
        .onAppear { if model.phase == .ready { loadRecommendation() } }
        .onChange(of: model.phase) { _, phase in
            if phase == .detecting { compact = false; sheet = nil }
            if phase == .ready { loadRecommendation() }
            announce(phase)
        }
        .onReceive(NotificationCenter.default.publisher(for: .morphShowActivity)) { _ in sheet = .activity }
        .quickLookPreview($preview, in: model.files)
        .sheet(item: $sheet) { page in
            switch page {
            case .activity: WorkflowView(model: model, section: .activity)
            case .options: WorkflowView(model: model, section: .options)
            case .slides:
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text("Export slides").font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button("Cancel") { sheet = nil }.keyboardShortcut(.cancelAction)
                    }.padding(18)
                    Divider()
                    SlideConfiguration(model: model) {
                        sheet = nil
                        model.convert(to: .pptx)
                    }
                }.frame(minWidth: 450, idealWidth: 500, minHeight: 320, idealHeight: 410)
            }
        }
        .alert("Reading a selection", isPresented: $model.busyNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Try the new selection again when the current files are ready.")
        }
        .onExitCommand(perform: model.escape)
        .environment(\.locale, Locale(identifier: "en"))
    }

    private func choose(_ format: OutputFormat) {
        if format == .pptx { sheet = .slides } else { model.convert(to: format) }
    }

    private func announce(_ phase: PanelPhase) {
        guard let window = NSApp?.keyWindow else { return }
        let message: String
        switch phase {
        case .ready: message = "Choose from \(model.formats.count) formats."
        case .done: message = "Conversion complete. \(savedCount)."
        case .failed: message = model.detail
        case .cancelled: message = "Conversion cancelled. \(savedCount)."
        default: return
        }
        NSAccessibility.post(element: window, notification: .announcementRequested,
                             userInfo: [.announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    private var header: some View {
        HStack {
            Label("Morph", systemImage: "square.2.layers.3d.fill")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .padding(.horizontal, 13).frame(height: 31)
                .modifier(PanelMaterial(shape: Capsule()))
            Spacer()
            HStack(spacing: 8) {
                Button { sheet = .activity } label: {
                    Label(model.pendingCount > 0 ? "Activity (\(model.pendingCount))" : "Activity", systemImage: "clock.arrow.circlepath")
                }.accessibilityIdentifier("show-activity")
                Divider().frame(height: 14)
                Button { model.onDismiss?() } label: { Image(systemName: "xmark") }
                    .accessibilityLabel("Close window").help("Close window")
            }
            .buttonStyle(.plain).font(.callout.weight(.medium))
            .padding(.horizontal, 12).frame(height: 31)
            .modifier(PanelMaterial(shape: Capsule()))
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "square.and.arrow.down.on.square.fill")
                .font(.system(size: 35, weight: .medium))
                .symbolRenderingMode(.hierarchical).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            Text("Drop files here").font(.system(size: 32, weight: .semibold, design: .rounded))
                .accessibilityAddTraits(.isHeader)
            Text("Choose an output format to save a new copy. Your originals stay in place.")
                .font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Choose files…", action: model.chooseFiles)
                    .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                Button("Try a sample", action: model.trySample)
            }.controlSize(.large).padding(.top, 6)
        }.padding(.vertical, 17)
    }

    private var targets: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(selection).font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            HStack {
                Text("Choose a format").font(.title2.bold()).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { compact = false } label: { Label("Petals", systemImage: "circle.hexagongrid") }
                    .accessibilityLabel("Show petal menu")
            }
            ForEach(Array(formats.enumerated()), id: \.element) { i, f in
                Button { choose(f) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: f.panelSymbol).foregroundStyle(f.panelTint)
                            .frame(width: 28, height: 28)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(f.listTitle).font(.headline)
                                if let reason = reason(f) { Text(reason).font(.caption2).foregroundStyle(.secondary) }
                            }
                            Text(f.panelHint).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(i + 1)").font(.caption.monospaced()).foregroundStyle(.secondary)
                    }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                }.buttonStyle(.bordered)
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [])
                    .accessibilityLabel("Convert to " + f.listTitle).accessibilityHint([reason(f), f.panelHint].compactMap { $0 }.joined(separator: ". "))
                    .accessibilityIdentifier("convert-" + f.rawValue)
            }
            HStack {
                Button("Preview") { preview = model.files.first }.keyboardShortcut("p", modifiers: [])
                Button("Conversion options…") { sheet = .options }.accessibilityIdentifier("show-options")
            }.padding(.top, 4)
        }
    }

    private var progressTitle: String {
        if model.stopping { return "Cancelling…" }
        if model.phase == .detecting { return "Reading files…" }
        if model.focusedJob?.status == .queued { return model.queuePaused ? "Queue paused" : "Waiting in queue" }
        return "Converting…"
    }

    private var processing: some View {
        VStack(alignment: .leading, spacing: 15) {
            Text(progressTitle)
                .font(.title.bold()).accessibilityAddTraits(.isHeader)
            if model.phase == .running, !model.files.isEmpty {
                if model.files.count > 1 {
                    ProgressView(value: Double(model.currentIndex), total: Double(model.files.count))
                    Text("File \(model.currentIndex + 1) of \(model.files.count)").font(.callout.monospacedDigit())
                } else if model.focusedJob?.status != .queued { ProgressView().controlSize(.small) }
                if model.focusedJob?.status == .queued && model.queuePaused {
                    Button("Resume queue") { model.setQueuePaused(false) }
                }
                if model.files.indices.contains(model.currentIndex) {
                    Text(model.files[model.currentIndex].lastPathComponent).lineLimit(2).truncationMode(.middle)
                }
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var savedCount: String { model.outputs.count == 1 ? "1 file saved" : "\(model.outputs.count) files saved" }

    private var result: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(model.phase == .done ? savedCount : model.phase == .failed ? "Conversion failed" : "Cancelled",
                  systemImage: model.phase == .done ? "checkmark.circle.fill" : model.phase == .failed ? "exclamationmark.circle" : "stop.circle")
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
            if !model.detail.isEmpty { Text(model.detail).textSelection(.enabled) }
            ForEach(model.outputs, id: \.self) { url in
                HStack(spacing: 12) {
                    Image(systemName: "doc").foregroundStyle(.secondary).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                        Text(model.isSample && model.outputDirectory == nil ? "Temporary sample folder" : url.deletingLastPathComponent().path(percentEncoded: false))
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                    }.textSelection(.enabled).help(url.path(percentEncoded: false))
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
                        .accessibilityLabel("Show \(url.lastPathComponent) in Finder")
                }.padding(10).background(.quaternary.opacity(0.42), in: RoundedRectangle(cornerRadius: 10))
            }
            if let job = model.focusedJob, job.status.canRetry {
                Button("Retry remaining files") { model.retry(job.id) }.buttonStyle(.borderedProminent)
            }
            if !model.files.isEmpty {
                Button(model.outputs.isEmpty ? "Review files" : "Choose another format") { model.receive(model.files) }
            }
        }
    }

    private var footer: some View {
        HStack {
            if radial {
                Label(model.outputDirectory?.lastPathComponent ?? "Beside originals", systemImage: "folder")
                    .lineLimit(1).truncationMode(.middle)
                    .padding(.horizontal, 10).frame(height: 25).modifier(PanelMaterial(shape: Capsule()))
            } else {
                Label(model.phase == .empty ? "Drag a file in Finder and press your ring modifier" : "Originals are preserved",
                      systemImage: model.phase == .empty ? "cursorarrow" : "doc.on.doc")
            }
            Spacer()
            if model.phase == .running {
                Button("Add files…", action: model.chooseFiles)
            }
            if model.isBusy {
                Button(model.stopping ? "Cancelling…" : "Cancel", action: model.cancelActiveWork).disabled(model.stopping)
            } else if model.phase != .empty {
                Button("Choose files…", action: model.chooseFiles)
            } else {
                Button { sheet = .options } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel("Conversion options")
            }
        }.font(.caption).foregroundStyle(.secondary).padding(.horizontal, 3)
    }
}

private struct SlideConfiguration: View {
    @ObservedObject var model: PanelModel
    let export: () -> Void
    @State private var outline: [String]?
    @State private var error = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(model.files.first?.lastPathComponent ?? "Document")
                .font(.headline).lineLimit(1).truncationMode(.middle)
            if model.files.count > 1 {
                Text("Previewing the first of \(model.files.count) documents. These settings apply to each presentation.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            HStack {
                Picker("Style", selection: $model.contentOptions.style) {
                    Text("Studio").tag(SlideStyle.studio)
                    Text("Paper").tag(SlideStyle.paper)
                }
                Picker("Density", selection: $model.contentOptions.density) {
                    Text("Standard").tag(SlideDensity.standard)
                    Text("Concise").tag(SlideDensity.concise)
                }
            }
            Text("Document outline").font(.headline)
            if let outline {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(outline.enumerated()), id: \.offset) { index, title in
                            HStack(alignment: .firstTextBaseline) {
                                Text("\(index + 1)").monospacedDigit().foregroundStyle(.secondary)
                                Text(title).textSelection(.enabled)
                            }
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                if outline.isEmpty { Text("No readable headings were found.").foregroundStyle(.secondary) }
            } else if !error.isEmpty {
                Text(error).foregroundStyle(.secondary).textSelection(.enabled)
            } else { ProgressView("Reading document…").controlSize(.small) }
            Spacer(minLength: 0)
            HStack {
                Text("Editable PowerPoint · Local export").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Export slides", action: export).buttonStyle(.borderedProminent)
                    .disabled(outline?.isEmpty != false)
            }
        }.padding(18)
        .task(id: model.files.first) {
            do { outline = try await model.outlinePreview() }
            catch {
                if !Task.isCancelled {
                    self.error = (error as? LocalizedError)?.errorDescription
                        ?? "The outline could not be read. Check that the document opens and try again."
                }
            }
        }
    }
}
