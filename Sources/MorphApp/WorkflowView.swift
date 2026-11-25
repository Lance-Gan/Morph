import AppKit
import ConversionCore
import SwiftUI
import ServiceManagement

enum WorkflowSection: String, CaseIterable {
    case activity = "Activity"
    case options = "Options"
}

private extension OutputFormat {
    var workflowTitle: String { self == .markdown ? "Markdown" : rawValue.uppercased() }
}

struct WorkflowView: View {
    @ObservedObject var model: PanelModel
    @Environment(\.dismiss) private var dismiss
    @State private var section: WorkflowSection
    @State private var ringScope = RingScope.images
    @State private var presetName = ""
    @State private var presetFormat = OutputFormat.jpeg
    @State private var expandedJob: UUID?
    @AppStorage("disableDragRing") private var disableDragRing = false
    @AppStorage("dragRingModifier") private var dragRingModifier = "Shift"
    @AppStorage("dragDwellEnabled") private var dragDwellEnabled = false
    @AppStorage("showRingHints") private var showRingHints = true
    @AppStorage("finderRingChord") private var finderRingChord = FinderRingChord.controlCommandM.rawValue
    @AppStorage("observeRightHold") private var observeRightHold = false
    @AppStorage("observedRightHoldAt") private var observedRightHoldAt = 0.0
    @State private var loginStatus = SMAppService.mainApp.status
    @State private var loginError: String?

    init(model: PanelModel, section: WorkflowSection = .activity) {
        self.model = model
        _section = State(initialValue: section)
        _presetFormat = State(initialValue: model.formats.first ?? .jpeg)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Picker("Workspace", selection: $section) {
                    ForEach(WorkflowSection.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .labelsHidden().pickerStyle(.segmented).frame(width: 192)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(16)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let issue = model.storageIssue {
                        Label(issue, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    }
                    if section == .activity { activity } else { options }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 400, idealWidth: 510, minHeight: 350, idealHeight: 480)
    }

    @ViewBuilder private var activity: some View {
        HStack {
            Text(model.queuePaused ? "Queue paused" : "Conversion queue")
                .font(.title2.bold()).accessibilityAddTraits(.isHeader)
            Spacer()
            Button(model.queuePaused ? "Resume" : "Pause") { model.setQueuePaused(!model.queuePaused) }
                .help("Pauses between files. A file already in progress will finish.")
        }
        if model.queuePaused {
            Text("Queued files will start when you resume. A file in progress can finish.")
                .font(.callout).foregroundStyle(.secondary)
        }
        if model.jobs.isEmpty {
            ContentUnavailableView("No recent conversions", systemImage: "clock",
                                   description: Text("Choose a file and an output format to begin."))
        } else {
            ForEach(model.jobs.reversed()) { job in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline) {
                        Button {
                            expandedJob = expandedJob == job.id ? nil : job.id
                        } label: {
                            Label(job.inputs.first?.lastPathComponent ?? "Conversion",
                                  systemImage: expandedJob == job.id ? "chevron.down" : "chevron.right")
                                .lineLimit(1).truncationMode(.middle)
                        }
                        .buttonStyle(.plain).font(.headline)
                        Spacer()
                        Text(job.media?.displayName ?? job.format.workflowTitle).font(.caption.weight(.medium))
                    }
                    HStack {
                        Text("\(job.status.rawValue.capitalized) · \(job.outputs.count) of \(job.outputCount) saved")
                            .font(.caption).foregroundStyle(.secondary)
                        Spacer()
                        if job.status.canRetry {
                            Button("Retry remaining") { model.retry(job.id) }.controlSize(.small)
                        } else if job.status.isPending {
                            Button("Cancel") { model.cancel(job.id) }
                                .controlSize(.small).disabled(job.status == .cancelling)
                        }
                    }
                    if !job.message.isEmpty { Text(job.message).font(.callout).textSelection(.enabled) }
                    if expandedJob == job.id {
                        Text(job.created.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Locale(identifier: "en")))).font(.caption).foregroundStyle(.secondary)
                        ForEach(job.outputs, id: \.self) { url in
                            Button {
                                NSWorkspace.shared.activateFileViewerSelecting([url])
                            } label: {
                                Label(url.lastPathComponent, systemImage: "folder")
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            .accessibilityLabel("Reveal \(url.lastPathComponent) in Finder")
                        }
                    }
                }
                Divider()
            }
            Button("Clear finished activity") { model.clearHistory() }
                .disabled(model.jobs.allSatisfy { $0.status.isPending })
                .help("Removes local activity records. Saved files stay in their folders.")
        }
    }

    @ViewBuilder private var options: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Finder file ring").font(.headline)
            Toggle("Show the ring during file drags", isOn: Binding(get: { !disableDragRing }, set: { disableDragRing = !$0 }))
            Picker("Drag modifier", selection: $dragRingModifier) {
                Text("Shift").tag("Shift")
                Text("Option").tag("Option")
            }.disabled(disableDragRing)
            Text("Drag a file, press the modifier, then drop on a format. With files selected in Finder, press ⇧⌘M.")
                .font(.callout).foregroundStyle(.secondary)
            Toggle("Open after a pause during a file drag", isOn: $dragDwellEnabled)
                .disabled(disableDragRing)
                .help("Drag at least 18 points, then hold still briefly. Release on a format to convert.")
            Toggle("Show pointer hints", isOn: $showRingHints)
            Picker("Finder selection shortcut", selection: $finderRingChord) {
                ForEach(FinderRingChord.allCases, id: \.self) { chord in Text(chord.rawValue).tag(chord.rawValue) }
            }
            Toggle("Open Morph at login", isOn: Binding(get: { loginStatus == .enabled || loginStatus == .requiresApproval }, set: { enabled in
                do {
                    if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                    loginError = nil
                } catch { loginError = error.localizedDescription }
                loginStatus = SMAppService.mainApp.status
            }))
            if loginStatus == .requiresApproval { Button("Open Login Items Settings") { SMAppService.openSystemSettingsLoginItems() } }
            if let loginError { Text(loginError).font(.caption) }
            DisclosureGroup("Right-click experiment") {
                VStack(alignment: .leading, spacing: 4) {
                    Toggle("Observe a Finder right-button hold", isOn: $observeRightHold)
                    Text("Finder keeps its contextual menu. This diagnostic records the time of a hold without reading a file or starting a conversion.")
                    if observeRightHold && observedRightHoldAt > 0 {
                        Text("Last hold: \(Date(timeIntervalSince1970: observedRightHoldAt).formatted(date: .omitted, time: .standard))")
                    }
                }.font(.callout)
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 8) {
            Text("Save copies to").font(.headline)
            HStack {
                Label(model.outputDirectory?.lastPathComponent ?? "Source folder", systemImage: "folder")
                    .lineLimit(1).truncationMode(.middle)
                    .help(model.outputDirectory?.path ?? "Beside each input file")
                Spacer()
                if model.outputDirectory != nil {
                    Button("Reset") { model.setOutputDirectory(nil) }
                }
                Button("Choose…", action: model.chooseOutputDirectory)
            }
            HStack {
                Text("JPEG quality")
                Slider(value: $model.jpegQuality, in: 0.1...1, step: 0.05).accessibilityLabel("JPEG quality")
                Text(model.jpegQuality.formatted(.percent.precision(.fractionLength(0)))).monospacedDigit()
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 8) {
            Text("Favorite formats").font(.headline)
            LazyVGrid(columns: [.init(.adaptive(minimum: 112), alignment: .leading)], alignment: .leading) {
                ForEach(OutputFormat.allCases, id: \.self) { format in
                    let favorite = model.favorites.contains(format)
                    Button { model.toggleFavorite(format) } label: {
                        Label(format.workflowTitle, systemImage: favorite ? "star.fill" : "star")
                    }
                    .accessibilityValue(favorite ? "Favorite" : "Not selected")
                    .tint(favorite ? .accentColor : .secondary)
                }
            }
        }
        Divider()
        VStack(alignment: .leading, spacing: 10) {
            Text("Conversion presets").font(.headline)
            Text("Save an output format with the current folder and export settings.").font(.callout).foregroundStyle(.secondary)
            HStack {
                TextField("Preset name", text: $presetName)
                Picker("Format", selection: $presetFormat) {
                    ForEach(OutputFormat.allCases, id: \.self) { Text($0.workflowTitle).tag($0) }
                }.labelsHidden().fixedSize()
                Button("Save") {
                    model.savePreset(named: presetName, format: presetFormat)
                    presetName = ""
                }.disabled(presetName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Picker("Customize ring for", selection: $ringScope) {
                ForEach(RingScope.allCases, id: \.self) { scope in Text(scope.rawValue).tag(scope) }
            }
            let pinned = model.pinnedPresets(for: ringScope)
            ForEach(Array(pinned.enumerated()), id: \.element.id) { position, preset in
                HStack {
                    Text("\(position + 1). \(preset.name)")
                    Spacer()
                    Button { model.movePin(preset.id, in: ringScope, by: -1) } label: { Image(systemName: "arrow.up") }
                        .accessibilityLabel("Move \(preset.name) earlier").disabled(position == 0)
                    Button { model.movePin(preset.id, in: ringScope, by: 1) } label: { Image(systemName: "arrow.down") }
                        .accessibilityLabel("Move \(preset.name) later").disabled(position == pinned.count - 1)
                    Button("Unpin") { model.unpin(preset.id, from: ringScope) }
                }
            }
            ForEach(model.presets) { preset in
                HStack {
                    VStack(alignment: .leading) {
                        Text(preset.name).font(.body.weight(.medium))
                        Text("\(preset.format.workflowTitle) · \(preset.directory?.lastPathComponent ?? "Source folder")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if !pinned.contains(where: { $0.id == preset.id }) && (preset.media == nil || ringScope == .images) {
                        Button("Pin") { model.pin(preset, to: ringScope) }
                            .accessibilityLabel("Pin \(preset.name) to \(ringScope.rawValue)")
                    }
                    Button("Run") { model.apply(preset); dismiss() }
                        .disabled(model.phase != .ready || !model.formats.contains(preset.format))
                        .accessibilityLabel("Run \(preset.name)")
                    Button { model.removePreset(preset.id) } label: { Image(systemName: "trash") }
                        .accessibilityLabel("Delete \(preset.name)")
                }
            }
        }
    }
}
