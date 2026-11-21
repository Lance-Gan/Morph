import AppKit
import ConversionCore
import SwiftUI

private extension OutputFormat {
    var title: String { rawValue.uppercased() }
    var symbol: String {
        switch self {
        case .jpeg: "photo"
        case .png: "square.on.square"
        case .pdf: "doc.richtext"
        }
    }
    var caption: String {
        switch self {
        case .jpeg: "适合分享 · 有损压缩，透明区域填白"
        case .png: "无损图像 · 支持透明背景"
        case .pdf: "单页文稿 · 保留原图尺寸"
        }
    }
    var tint: Color {
        switch self {
        case .jpeg: .orange
        case .png: .teal
        case .pdf: .indigo
        }
    }
}

struct PanelView: View {
    @ObservedObject var model: PanelModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dropTarget = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "square.2.layers.3d.fill")
                    .font(.system(size: 21, weight: .medium))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Morph").font(.system(size: 19, weight: .semibold, design: .rounded))
                Spacer()
                Label("本机转换", systemImage: "lock").font(.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 22).padding(.vertical, 13)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 17) {
                    switch model.phase {
                    case .empty: welcome
                    case .ready: targets
                    case .detecting, .running: processing
                    case .done, .failed, .cancelled: result
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(22)
            }
            Divider()
            HStack {
                footerLeading
                Spacer()
                if model.isBusy {
                    Button(model.stopping ? "正在取消…" : "取消", action: model.cancelActiveWork)
                        .disabled(model.stopping)
                } else if model.phase != .empty {
                    Button("选择文件…", action: model.chooseFiles)
                }
            }
            .padding(.horizontal, 22).padding(.vertical, 12)
        }
        .frame(minWidth: 450, minHeight: 375)
        .background(Color(nsColor: .windowBackgroundColor))
        .overlay {
            if dropTarget {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 3, dash: [7, 4]))
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .dropDestination(for: URL.self) { urls, _ in
            guard !urls.isEmpty else { return false }
            model.receive(urls)
            return true
        } isTargeted: { dropTarget = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: model.phase)
        .onExitCommand(perform: model.escape)
        .alert("当前任务仍在处理", isPresented: $model.busyNotice) {
            Button("知道了", role: .cancel) {}
        } message: {
            Text("完成或取消后，可以重新选择文件。")
        }
        .onChange(of: model.phase) { _, phase in
            guard let window = NSApp?.keyWindow else { return }
            let message: String
            switch phase {
            case .ready: message = "请选择目标格式，\(model.formats.count) 个选项。"
            case .done: message = "转换完成，已生成 \(model.outputs.count) 个文件。"
            case .failed: message = model.detail
            case .cancelled: message = "已取消，已生成 \(model.outputs.count) 个文件。"
            default: return
            }
            NSAccessibility.post(element: window, notification: .announcementRequested, userInfo: [
                .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ])
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "doc.on.doc")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)
            Text("转换文件格式").font(.largeTitle.bold())
            Text("将图片或单页 PDF 拖到这里，选择格式后，副本会保存在原文件旁。")
                .font(.body).foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                Button("选择文件…", action: model.chooseFiles).buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                Button("试用图片样例", action: model.trySample)
            }
            .controlSize(.large).padding(.top, 3)
        }
        .padding(.vertical, 7)
    }

    private var targets: some View {
        VStack(alignment: .leading, spacing: 13) {
            sourceName
            Text("转换为").font(.title.bold()).accessibilityAddTraits(.isHeader)
            ForEach(Array(model.formats.enumerated()), id: \.element) { index, format in
                Button { model.convert(to: format) } label: {
                    HStack(spacing: 13) {
                        Image(systemName: format.symbol)
                            .frame(width: 35, height: 35)
                            .foregroundStyle(format.tint)
                            .background(format.tint.opacity(0.13), in: RoundedRectangle(cornerRadius: 9))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(format.title).font(.system(.headline, design: .rounded))
                            Text(format.caption).foregroundStyle(.secondary).font(.caption)
                        }
                        Spacer(minLength: 8)
                        Text("\(index + 1)").font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(minWidth: 21, minHeight: 20)
                            .overlay(RoundedRectangle(cornerRadius: 4).stroke(.secondary.opacity(0.3)))
                            .accessibilityHidden(true)
                    }
                    .padding(10).contentShape(Rectangle())
                }
                .buttonStyle(FormatButtonStyle())
                .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: [])
                .accessibilityLabel("转换为 \(format.title)")
                .accessibilityHint("\(format.caption)。快捷键 \(index + 1)")
                .accessibilityIdentifier("convert-\(format.rawValue)")
            }
        }
    }

    private var sourceName: some View {
        Label {
            Text(model.files.count == 1 ? (model.files.first?.lastPathComponent ?? "") : "已选 \(model.files.count) 个文件")
                .lineLimit(1).truncationMode(.middle)
        } icon: {
            Image(systemName: model.files.count == 1 ? "doc" : "doc.on.doc")
        }
        .font(.callout).foregroundStyle(.secondary)
    }

    private var processing: some View {
        VStack(alignment: .leading, spacing: 16) {
            sourceName
            Text(model.stopping ? "正在取消…" : (model.phase == .detecting ? "正在识别格式…" : "正在转换…"))
                .font(.title.bold()).accessibilityAddTraits(.isHeader)
            if model.phase == .running && model.files.count > 1 {
                ProgressView(value: Double(model.outputs.count), total: Double(model.files.count))
                Text("第 \(model.currentIndex + 1) 个，共 \(model.files.count) 个 · \(model.files[model.currentIndex].lastPathComponent)")
                    .font(.callout).foregroundStyle(.secondary)
            } else {
                ProgressView().controlSize(.small)
            }
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 13) {
            Image(systemName: model.phase == .done ? "checkmark.circle.fill" : model.phase == .failed ? "exclamationmark.triangle" : "stop.circle")
                .font(.title).foregroundStyle(model.phase == .done ? Color.green : .secondary)
                .accessibilityHidden(true)
            Text(model.phase == .done ? "转换完成" : model.phase == .failed ? "无法完成转换" : "已取消")
                .font(.title.bold()).accessibilityAddTraits(.isHeader)
            if !model.detail.isEmpty { Text(model.detail).textSelection(.enabled) }
            if !model.outputs.isEmpty {
                Text("已保存 \(model.outputs.count) 个文件").font(.callout).foregroundStyle(.secondary)
                ForEach(model.outputs, id: \.self) { url in
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(url.lastPathComponent).font(.headline).lineLimit(1).truncationMode(.middle)
                            Text(model.isSample ? "临时文件夹 · Morph 样例" : url.deletingLastPathComponent().path(percentEncoded: false))
                                .font(.caption).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
                        }
                        .textSelection(.enabled)
                        .help(url.path(percentEncoded: false))
                        Spacer()
                        Button("在 Finder 中显示") {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        }
                        .accessibilityLabel("在 Finder 中显示 \(url.lastPathComponent)")
                    }
                    .padding(10)
                    .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            if !model.files.isEmpty {
                Button(model.outputs.isEmpty ? "重新识别文件" : "再选一种格式") { model.receive(model.files) }
            }
        }
    }

    @ViewBuilder private var footerLeading: some View {
        if model.phase == .empty {
            Label("Finder 右键 → 服务 → 用 Morph 转换", systemImage: "cursorarrow.click.2")
                .foregroundStyle(.secondary).font(.caption)
        } else {
            Label(model.isSample ? "样例与副本保存在临时文件夹" : "保留原文件", systemImage: "doc.on.doc")
                .foregroundStyle(.secondary).font(.caption)
        }
    }
}

private struct FormatButtonStyle: ButtonStyle {
    @Environment(\.isFocused) private var isFocused
    @State private var hovered = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 10)
                    .fill(hovered || isFocused ? Color.accentColor.opacity(0.10) : Color(nsColor: .controlBackgroundColor))
            }
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(hovered || isFocused ? Color.accentColor : .secondary.opacity(0.22),
                                  lineWidth: isFocused ? 2 : 1)
            }
            .opacity(configuration.isPressed ? 0.72 : 1)
            .onHover { hovered = $0 }
    }
}
