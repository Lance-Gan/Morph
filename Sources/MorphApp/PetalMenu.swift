import AppKit
import ConversionCore
import ImageIO
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

struct PetalAction: Identifiable {
    let id: String
    let title: String
    let hint: String
    let symbol: String
    let tint: Color
    let key: Character
    let perform: () -> Void
}

/// The hub is a cancellation zone. Hit testing uses the same geometry as the buttons.
struct PetalLayout {
    let size: CGSize
    let count: Int
    let node = CGSize(width: 108, height: 60)
    var center: CGPoint { CGPoint(x: size.width / 2, y: size.height / 2) }

    func position(_ index: Int) -> CGPoint {
        let angle = Double(index) * 2 * .pi / Double(count) - .pi / 2
        return CGPoint(x: center.x + cos(angle) * orbit.width / 2,
                       y: center.y + sin(angle) * orbit.height / 2)
    }

    var orbit: CGRect {
        let rx = min(135, (size.width - node.width) / 2 - 9)
        let ry = min(104, (size.height - node.height) / 2 - 5)
        return CGRect(x: center.x - rx, y: center.y - ry, width: rx * 2, height: ry * 2)
    }

    func target(at point: CGPoint) -> Int? {
        (0..<count).first { index in
            let anchor = position(index)
            let dx = (anchor.x - point.x) / (node.width / 2 + 6)
            let dy = (anchor.y - point.y) / (node.height / 2 + 7)
            return dx * dx + dy * dy <= 1
        }
    }

    func next(from index: Int?, direction: CGVector) -> Int? {
        let origin = index.map(position) ?? center
        let candidates = (0..<count).compactMap { candidate -> (Int, Double)? in
            let p = position(candidate)
            let dx = p.x - origin.x, dy = p.y - origin.y
            let forward = dx * direction.dx + dy * direction.dy
            guard forward > 1 else { return nil }
            let sideways = abs(dx * direction.dy - dy * direction.dx)
            return (candidate, hypot(dx, dy) + sideways * 2)
        }
        return candidates.min { $0.1 < $1.1 }?.0 ?? index
    }
}

struct PanelMaterial<S: Shape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        if reduceTransparency || contrast == .increased {
            content.background(Color(nsColor: .windowBackgroundColor), in: shape)
                .overlay { shape.stroke(.primary.opacity(contrast == .increased ? 0.70 : 0.26), lineWidth: 1) }
        } else if #available(macOS 26, *) {
            content.glassEffect(.regular.interactive(), in: shape)
                .overlay {
                    shape.stroke(LinearGradient(colors: [.white.opacity(0.52), .white.opacity(0.12), .black.opacity(0.16)],
                                                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.75)
                        .allowsHitTesting(false)
                }
                .shadow(color: .black.opacity(0.14), radius: 3, y: 2)
        } else {
            content.background(.regularMaterial, in: shape)
                .overlay { shape.stroke(.primary.opacity(0.16), lineWidth: 1) }
        }
    }
}

struct SourceArtwork: View {
    let url: URL
    @State private var image: NSImage?
    @State private var kind = "File"
    let multiple: Bool
    var compact = false
    var body: some View {
        VStack(spacing: 5) {
            Group {
                if let image {
                    Image(nsImage: image).resizable().scaledToFit()
                } else {
                    Image(systemName: multiple ? "doc.on.doc.fill" : "doc.fill")
                        .symbolRenderingMode(.hierarchical).font(.system(size: compact ? 19 : 34))
                }
            }
            .frame(width: compact ? 44 : 74, height: compact ? 25 : 43)
            .clipShape(RoundedRectangle(cornerRadius: 5))
            .accessibilityHidden(true)
            if !multiple && !compact {
                Text(kind).font(.caption2.weight(.medium)).foregroundStyle(.secondary)
            }
        }
        .task(id: url) {
            image = nil
            kind = "File"
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let limit = (compact ? 12 : 128) * 1024 * 1024
            let task = Task.detached(priority: .utility) { () -> (CGImage?, String) in
                guard let data = try? LocalFileIO.read(url, limit: limit) else { return (nil, "Unavailable") }
                let document: String
                if data.starts(with: "%PDF-".utf8) { document = "PDF" }
                else if data.starts(with: [0x50, 0x4b, 0x03, 0x04]) { document = "DOCX" }
                else { document = "Document" }
                guard let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
                      let id = CGImageSourceGetType(source) as String? else { return (nil, document) }
                let options: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 160
                ]
                let label = (UTType(id)?.preferredFilenameExtension ?? "Image").uppercased()
                return (CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary), label == "JPG" ? "JPEG" : label)
            }
            let (bitmap, label) = await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                task.cancel()
            }
            guard !Task.isCancelled else { return }
            kind = label
            if let bitmap {
                image = NSImage(cgImage: bitmap, size: .zero)
            } else if label != "Unavailable" {
                let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: 80, height: 60),
                                                            scale: 2, representationTypes: .all)
                let thumbnails = QLThumbnailGenerator.shared
                let cancel: @MainActor @Sendable () -> Void = { thumbnails.cancel(request) }
                let result = try? await withTaskCancellationHandler {
                    try Task.checkCancellation()
                    return try await thumbnails.generateBestRepresentation(for: request)
                } onCancel: {
                    Task { @MainActor in cancel() }
                }
                if !Task.isCancelled { image = result?.nsImage ?? NSWorkspace.shared.icon(forFile: url.path) }
            }
        }
    }
}

/// AppKit keeps the mouse sequence with the hub even after the pointer leaves its bounds.
/// Reserving this view for drags also keeps a movable panel from intercepting the gesture.
private struct HubDrag: NSViewRepresentable {
    let moved: (CGPoint) -> Void
    let ended: (CGPoint) -> Void

    final class TrackingView: NSView {
        var moved: ((CGPoint) -> Void)?
        var ended: ((CGPoint) -> Void)?
        private var origin: CGPoint?
        private var dragging = false
        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        private func offset(_ event: NSEvent) -> CGPoint {
            let p = convert(event.locationInWindow, from: nil)
            return CGPoint(x: p.x - bounds.midX, y: p.y - bounds.midY)
        }
        override func mouseDown(with event: NSEvent) {
            origin = offset(event)
            dragging = false
        }
        override func mouseDragged(with event: NSEvent) {
            guard let origin else { return }
            let point = offset(event)
            if hypot(point.x - origin.x, point.y - origin.y) >= 6 { dragging = true }
            if dragging { moved?(point) }
        }
        override func mouseUp(with event: NSEvent) {
            if dragging { ended?(offset(event)) }
            origin = nil
            dragging = false
        }
    }
    func makeNSView(context: Context) -> TrackingView {
        let view = TrackingView()
        view.setAccessibilityElement(false)
        return view
    }
    func updateNSView(_ view: TrackingView, context: Context) {
        view.moved = moved
        view.ended = ended
    }
}

struct PetalMenu: View {
    let files: [URL]
    let actions: [PetalAction]
    @State private var hovered: Int?
    @State private var keyboardSelection: Int?
    @FocusState private var ringFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var expanded = false
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        GeometryReader { proxy in
            let layout = PetalLayout(size: proxy.size, count: actions.count)
            group(layout)
                .frame(width: proxy.size.width, height: proxy.size.height)
                .coordinateSpace(name: "petal-menu")
                .focusable().focusEffectDisabled().focused($ringFocused)
                .onKeyPress(keys: [.upArrow, .downArrow, .leftArrow, .rightArrow, .return]) { press in
                    guard press.modifiers.intersection([.command, .option, .control, .shift]).isEmpty else { return .ignored }
                    if press.key == .return {
                        guard let index = keyboardSelection ?? hovered, actions.indices.contains(index) else { return .ignored }
                        actions[index].perform()
                    } else {
                        let vector: CGVector
                        switch press.key {
                        case .leftArrow: vector = CGVector(dx: -1, dy: 0)
                        case .rightArrow: vector = CGVector(dx: 1, dy: 0)
                        case .upArrow: vector = CGVector(dx: 0, dy: -1)
                        default: vector = CGVector(dx: 0, dy: 1)
                        }
                        hovered = nil
                        keyboardSelection = layout.next(from: keyboardSelection, direction: vector)
                    }
                    return .handled
                }
                .onContinuousHover(coordinateSpace: .named("petal-menu")) { phase in
                    switch phase {
                    case let .active(point): hovered = layout.target(at: point)
                    case .ended: hovered = nil
                    }
                }
        }
        .onAppear {
            ringFocused = true
            withAnimation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.88)) {
                expanded = true
            }
        }
        .onDisappear { expanded = false }
    }

    @ViewBuilder private func group(_ layout: PetalLayout) -> some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 4) { nodes(layout) }
        } else {
            nodes(layout)
        }
    }

    private func nodes(_ layout: PetalLayout) -> some View {
        ZStack {
            Ellipse().stroke(.secondary.opacity(0.28), style: StrokeStyle(lineWidth: 1, dash: [2, 4]))
                .frame(width: layout.orbit.width, height: layout.orbit.height).position(layout.center)
                .allowsHitTesting(false).accessibilityHidden(true)
            if let first = files.first {
                VStack(spacing: 5) {
                    SourceArtwork(url: first, multiple: files.count > 1)
                    Text(files.count == 1 ? first.lastPathComponent : "\(files.count) files")
                        .font(.callout.weight(.semibold)).lineLimit(2).truncationMode(.middle)
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 8).frame(width: 126, height: 108)
                .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 23))
                .contentShape(RoundedRectangle(cornerRadius: 23))
                .overlay { RoundedRectangle(cornerRadius: 23).stroke(.primary.opacity(0.20)) }
                .shadow(color: .black.opacity(0.16), radius: 7, y: 3)
                .accessibilityElement(children: .combine)
                .help("Drag from the file to an action, or click an action.")
                .overlay {
                    HubDrag { offset in
                        hovered = layout.target(at: CGPoint(x: layout.center.x + offset.x, y: layout.center.y + offset.y))
                    } ended: { offset in
                        hovered = nil
                        let point = CGPoint(x: layout.center.x + offset.x, y: layout.center.y + offset.y)
                        if let index = layout.target(at: point) { actions[index].perform() }
                    }.accessibilityHidden(true)
                }
                .position(layout.center)
            }
            ForEach(Array(actions.enumerated()), id: \.element.id) { index, action in
                let p = layout.position(index)
                let selected = hovered == index || (hovered == nil && keyboardSelection == index)
                let shape = UnevenRoundedRectangle(
                    topLeadingRadius: p.x >= layout.center.x && p.y >= layout.center.y ? 10 : 28,
                    bottomLeadingRadius: p.x >= layout.center.x && p.y < layout.center.y ? 10 : 28,
                    bottomTrailingRadius: p.x < layout.center.x && p.y < layout.center.y ? 10 : 28,
                    topTrailingRadius: p.x < layout.center.x && p.y >= layout.center.y ? 10 : 28)
                Button(action: action.perform) {
                    VStack(spacing: 4) {
                        Image(systemName: action.symbol).font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(action.tint)
                        HStack(spacing: 5) {
                            Text(action.title).font(.callout.weight(.semibold))
                            Text(String(action.key).uppercased()).font(.caption2.monospaced().weight(.medium))
                                .foregroundStyle(.secondary).frame(minWidth: 14, minHeight: 14)
                                .overlay { RoundedRectangle(cornerRadius: 3).stroke(.secondary.opacity(0.4), lineWidth: 0.65) }
                        }.lineLimit(1)
                    }
                    .frame(width: layout.node.width, height: layout.node.height)
                    .contentShape(shape)
                    .modifier(PanelMaterial(shape: shape))
                    .overlay { if selected { shape.stroke(Color.accentColor, lineWidth: contrast == .increased ? 3 : 2) } }
                }
                .buttonStyle(.plain)
                .keyboardShortcut(KeyEquivalent(action.key), modifiers: [])
                .accessibilityLabel(action.id.hasPrefix("convert-") ? "Convert to " + action.title : action.title)
                .accessibilityHint("\(action.hint) Shortcut \(String(action.key).uppercased()).")
                .accessibilityIdentifier(action.id)
                .help(action.hint)
                .scaleEffect(selected && !reduceMotion ? 1.045 : 1)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: selected)
                .opacity(expanded ? 1 : 0)
                .position(expanded || reduceMotion ? p : layout.center)
            }
        }
    }
}
