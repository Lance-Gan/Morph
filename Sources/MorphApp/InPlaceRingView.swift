import AppKit
import ConversionCore
import SwiftUI
import QuickLook

enum InPlaceFeedback {
    case info, progress, success, failure

    var symbol: String {
        switch self {
        case .info: "info.circle"
        case .progress: "hourglass"
        case .success: "checkmark.circle.fill"
        case .failure: "exclamationmark.triangle.fill"
        }
    }
}

struct InPlaceContrast: Equatable {
    var solid = false
    var increased = false
}

private extension EnvironmentValues {
    @Entry var inPlaceContrast = InPlaceContrast()
}

enum RingDesign: String, CaseIterable {
    case capsules, orbit, beads

    static let configured = ProcessInfo.processInfo.environment["MORPH_RING_DESIGN"]
        .flatMap(Self.init(rawValue:)) ?? .capsules

    var nodeSize: CGSize {
        switch self {
        case .capsules: CGSize(width: 104, height: 54)
        case .orbit: CGSize(width: 94, height: 52)
        case .beads: CGSize(width: 71, height: 71)
        }
    }

    func path(in rect: CGRect) -> Path {
        self == .beads ? Circle().path(in: rect) : Capsule().path(in: rect)
    }
}

enum RingMotion {
    static let unfold = Animation.spring(duration: 0.22, bounce: 0.05)
    static let focus = Animation.easeOut(duration: 0.1)
    static let collapse = Animation.easeOut(duration: 0.15)
    static let ink = Animation.timingCurve(0.30, 0.06, 0.36, 0.98, duration: 0.24)
    static let reveal = Animation.easeOut(duration: 0.17)
}

struct ReceiptCheck: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.12, y: rect.minY + rect.height * 0.53))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.39, y: rect.minY + rect.height * 0.78))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.91, y: rect.minY + rect.height * 0.19))
        return path
    }
}

/// The drop destination and the visible glass use the same path in top-left coordinates.
enum InPlaceRingLayout {
    static let size = CGSize(width: 360, height: 320)
    static let center = CGPoint(x: size.width / 2, y: size.height / 2)
    static func advancedZone(for count: Int) -> CGRect {
        CGRect(x: count == 0 ? center.x - 47 : 186, y: count < 3 ? 213 : 287, width: 94, height: 29)
    }
    static let receiptSize = CGSize(width: 312, height: 62)
    static let limit = 6

    static func angle(for index: Int, count: Int) -> Double {
        if count == 2 { return index == 0 ? .pi : 0 }
        return Double(index) * 2 * .pi / Double(max(1, count)) - .pi / 2
    }

    static func position(for index: Int, count: Int) -> CGPoint {
        let angle = angle(for: index, count: count)
        return CGPoint(x: center.x + cos(angle) * 117, y: center.y + sin(angle) * 92)
    }

    static func visibleCount(_ formats: [OutputFormat]) -> Int { min(formats.count, limit) }

    static func slot(at point: CGPoint, formats: [OutputFormat], design: RingDesign = .configured) -> Int? {
        let count = visibleCount(formats)
        return (0..<count).first { index in
            let p = position(for: index, count: count)
            let petalSize = design.nodeSize
            let rect = CGRect(x: p.x - petalSize.width / 2, y: p.y - petalSize.height / 2,
                              width: petalSize.width, height: petalSize.height)
            return design.path(in: rect).contains(point)
        }
    }

    static func target(at point: CGPoint, formats: [OutputFormat], design: RingDesign = .configured) -> Int? {
        guard let index = slot(at: point, formats: formats, design: design) else { return nil }
        return formats.count > limit && index == limit - 1 ? nil : index
    }

    static func next(from index: Int?, direction: CGVector, formats: [OutputFormat]) -> Int? {
        let count = visibleCount(formats)
        guard count > 0 else { return nil }
        let current = index.flatMap { (0..<count).contains($0) ? $0 : nil }
        let origin = current.map { position(for: $0, count: count) } ?? center
        let nearest = (0..<count).compactMap { candidate -> (Int, CGFloat)? in
            let goal = position(for: candidate, count: count)
            let dx = goal.x - origin.x, dy = goal.y - origin.y
            guard dx * direction.dx + dy * direction.dy > 1 else { return nil }
            let across = abs(dx * direction.dy - dy * direction.dx)
            return (candidate, hypot(dx, dy) + across * 2)
        }.min { $0.1 < $1.1 }
        return nearest?.0 ?? current
    }

    static func filtered(_ formats: [OutputFormat], query: String, titles: [OutputFormat: String] = [:]) -> [OutputFormat] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return formats }
        return formats.filter { format in
            [titles[format], format.listTitle, format.rawValue, format.pathExtension]
                .compactMap { $0 }.contains { $0.localizedCaseInsensitiveContains(term) }
        }
    }
}

private struct NodeShape: Shape {
    let design: RingDesign
    func path(in rect: CGRect) -> Path { design.path(in: rect) }
}

private struct LensSurface<S: Shape>: ViewModifier {
    let shape: S
    var tint: Color?
    @Environment(\.inPlaceContrast) private var policy
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        Group {
            if policy.solid || policy.increased {
                content.background(Color(nsColor: .windowBackgroundColor), in: shape)
            } else if #available(macOS 26, *) {
                content.glassEffect(.regular.tint(tint).interactive(), in: shape)
            } else {
                content.background(.regularMaterial, in: shape)
            }
        }
        .overlay {
            if policy.increased || policy.solid {
                shape.stroke(.primary.opacity(policy.increased ? 0.80 : 0.32), lineWidth: 1)
            } else {
                shape.stroke(LinearGradient(colors: [
                    .white.opacity(0.78), .white.opacity(0.04),
                    .black.opacity(colorScheme == .light ? 0.24 : 0.05), .white.opacity(0.24)
                ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            }
        }
        .background {
            shape.fill(.black.opacity(colorScheme == .light ? 0.14 : 0.21))
                .blur(radius: 3).offset(y: 2.25)
                .allowsHitTesting(false)
        }
    }
}

private extension View {
    @ViewBuilder func ringHelp(_ hint: String, showTooltip: Bool) -> some View {
        if showTooltip {
            help(hint).accessibilityHint(hint)
        } else {
            accessibilityHint(hint)
        }
    }
}

extension InPlaceRingState {
    var advancedHelp: String { isKeyboard ? "Conversion options (,)" : "Release here for conversion options." }
    var cancelHelp: String { isKeyboard ? "Press Escape to cancel." : "Release in the center to cancel." }

    func petalAccessibility(for format: OutputFormat, at index: Int, more: Bool) -> (label: String, hint: String) {
        if more { return ("More formats", "Open the searchable format list.") }
        let label = presetName(for: format).map { "Apply " + $0 } ?? "Convert to " + format.listTitle
        let action = isKeyboard ? "Shortcut \(index + 1)." : "Release here to convert."
        return (label, format.panelHint + " " + action)
    }
}

struct InPlaceRingView: View {
    @ObservedObject var state: InPlaceRingState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        InPlaceRingContent(state: state, contrast: .init(solid: solid, increased: contrast == .increased),
                           reduceMotion: reduceMotion)
    }
}

struct InPlaceRingContent: View {
    @AppStorage("showRingHints") private var showRingHints = true
    @ObservedObject var state: InPlaceRingState
    let contrast: InPlaceContrast
    let reduceMotion: Bool
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @State private var unfolded = false
    @FocusState private var searchFocused: Bool

    private var count: Int { InPlaceRingLayout.visibleCount(state.formats) }
    private var advancedZone: CGRect { InPlaceRingLayout.advancedZone(for: count) }

    var body: some View {
        Group {
            if #available(macOS 26, *) {
                GlassEffectContainer(spacing: state.design == .orbit ? 28 : 13) { surface }
            } else { surface }
        }
        .frame(width: state.compactReceipt ? InPlaceRingLayout.receiptSize.width : InPlaceRingLayout.size.width,
               height: state.compactReceipt ? InPlaceRingLayout.receiptSize.height : InPlaceRingLayout.size.height)
        .id(state.session)
        .environment(\.inPlaceContrast, contrast)
        .onChange(of: state.showsList) { _, open in if open { searchFocused = true } }
        .accessibilityAction(.escape) { state.cancel() }
    }

    @Namespace private var glass
    @ViewBuilder private var surface: some View {
        ZStack {
            if let message = state.message {
                receipt(message)
                    .modifier(RingIdentity(id: state.selectedFormat?.rawValue ?? "hub", namespace: glass, motion: !reduceMotion))
            } else if state.showsList {
                formatList
            } else {
                ring
            }
        }
        .animation(reduceMotion ? nil : RingMotion.collapse, value: state.selectedFormat)
    }

    private func unfold() {
        withAnimation(reduceMotion ? nil : RingMotion.unfold) { unfolded = true }
    }

    @ViewBuilder private var ring: some View {
        controls
        .task {
            await Task.yield()
            if !Task.isCancelled { unfold() }
        }
        .onDisappear { unfolded = false }
        .onContinuousHover { phase in
            switch phase {
            case let .active(point):
                let index = InPlaceRingLayout.target(at: point, formats: state.formats, design: state.design)
                if state.highlighted != index { state.highlighted = index }
            case .ended: state.highlighted = nil
            }
        }
    }

    private var controls: some View {
        ZStack {
            if state.design == .orbit {
                Ellipse().strokeBorder(.regularMaterial, lineWidth: 18)
                    .frame(width: 242, height: 194)
                    .accessibilityHidden(true).allowsHitTesting(false)
                    .position(InPlaceRingLayout.center)
            }
            hub.modifier(RingIdentity(id: "hub", namespace: glass, motion: !reduceMotion))
                .position(InPlaceRingLayout.center)
            ForEach(0..<count, id: \.self) { index in
                let point = InPlaceRingLayout.position(for: index, count: count)
                // The action accepts the final target from the first frame.
                ZStack {
                    petal(index)
                        .offset(x: unfolded || reduceMotion ? 0 : (InPlaceRingLayout.center.x - point.x) * 0.74,
                                y: unfolded || reduceMotion ? 0 : (InPlaceRingLayout.center.y - point.y) * 0.74)
                }
                .position(point)
            }
            if !state.formats.isEmpty {
                Button { state.showsList = true } label: {
                    Label("Formats", systemImage: "list.bullet")
                        .font(.caption.weight(.medium)).frame(width: 81, height: 29)
                        .modifier(LensSurface(shape: Capsule()))
                }.buttonStyle(.plain).accessibilityIdentifier("in-place-list")
                    .position(x: 134, y: advancedZone.midY)
            }
            if state.offersAdvanced {
                Button { state.advanced() } label: {
                    Label("Advanced", systemImage: "slider.horizontal.3")
                        .font(.caption.weight(.medium))
                        .frame(width: advancedZone.width, height: advancedZone.height)
                        .modifier(LensSurface(shape: Capsule(), tint: state.advancedHighlighted ? .accentColor.opacity(0.28) : nil))
                }.buttonStyle(.plain).accessibilityIdentifier("in-place-advanced")
                    .ringHelp(state.advancedHelp, showTooltip: showRingHints)
                    .position(x: advancedZone.midX, y: advancedZone.midY)
            }
        }
        .frame(width: InPlaceRingLayout.size.width, height: InPlaceRingLayout.size.height)
    }

    private var hub: some View {
        Button { state.cancel() } label: {
            HStack(spacing: 4) {
                Image(systemName: "xmark").font(.system(size: 12, weight: .semibold))
                if state.fileCount > 1 {
                    Text("\(state.fileCount)").font(.caption.weight(.semibold).monospacedDigit())
                }
            }
            .frame(minWidth: 36, minHeight: 36).padding(.horizontal, state.fileCount > 1 ? 5 : 0)
            .modifier(LensSurface(shape: Capsule()))
            .contentShape(Capsule())
        }.buttonStyle(.plain)
        .accessibilityLabel("Cancel conversion for " + state.name)
        .accessibilityIdentifier("in-place-cancel")
        .ringHelp(state.cancelHelp, showTooltip: showRingHints)
    }

    private func petal(_ index: Int) -> some View {
        let more = state.formats.count > InPlaceRingLayout.limit && index == count - 1
        let format = state.formats[index]
        let accessibility = state.petalAccessibility(for: format, at: index, more: more)
        let selected = state.highlighted == index
        let shape = NodeShape(design: state.design)
        return Button {
            if more { state.showsList = true } else { state.select(format) }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: more ? "ellipsis" : format.panelSymbol)
                    .font(.system(size: 13, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                Text(more ? "More" : state.titles[format] ?? format.panelTitle)
                    .font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    .truncationMode(.tail).padding(.horizontal, 5)
            }
            .frame(width: state.design.nodeSize.width, height: state.design.nodeSize.height)
            .overlay(alignment: .trailing) {
                if state.isKeyboard && !more && state.design != .beads {
                    Text("\(index + 1)").font(.system(size: 9, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary).padding(.trailing, 7).accessibilityHidden(true)
                }
            }
            .modifier(LensSurface(shape: shape, tint: selected ? .accentColor.opacity(0.42) : nil))
            .modifier(RingIdentity(id: format.rawValue, namespace: glass, motion: !reduceMotion))
            .overlay {
                if selected {
                    shape.stroke(contrast.increased || differentiate ? Color.primary : Color.accentColor.opacity(0.84),
                                 lineWidth: contrast.increased || differentiate ? 2.5 : 1.2)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .scaleEffect(selected && !reduceMotion ? 1.045 : 1)
        .animation(reduceMotion ? nil : RingMotion.focus, value: selected)
        .accessibilityLabel(accessibility.label)
        .ringHelp(accessibility.hint, showTooltip: showRingHints)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(more ? "in-place-more" : "in-place-" + format.rawValue)
    }

    @ViewBuilder private func receipt(_ message: String) -> some View {
        if state.feedback == .success {
            SavedCapsule(state: state, message: message, reduceMotion: reduceMotion)
                .id(state.session)
        } else {
            Label {
                Text(message).font(.callout.weight(.medium)).lineLimit(4)
            } icon: {
                if state.feedback == .progress {
                    ProgressView().controlSize(.small)
                } else { Image(systemName: state.feedback.symbol) }
            }
            .padding(.horizontal, 15).padding(.vertical, 10)
            .modifier(LensSurface(shape: RoundedRectangle(cornerRadius: 18)))
            .frame(maxWidth: 302).accessibilityElement(children: .combine)
        }
    }

    private var formatList: some View {
        let results = state.filteredFormats
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Button {
                    state.query = ""
                    state.showsList = false
                } label: { Image(systemName: "chevron.backward") }
                .buttonStyle(.plain).accessibilityLabel("Back to format ring")
                Text("Choose a format").font(.headline)
                Spacer()
                Button { state.cancel() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain).accessibilityLabel("Close")
            }.padding(.horizontal, 3)
            HStack {
                Image(systemName: "magnifyingglass").accessibilityHidden(true)
                TextField("Search formats", text: $state.query).textFieldStyle(.plain).focused($searchFocused)
            }.padding(8).background(.primary.opacity(0.065), in: RoundedRectangle(cornerRadius: 8))
            if results.isEmpty {
                Text("No matching formats").font(.callout).padding(.vertical, 9)
            } else {
                ScrollView {
                    VStack(spacing: 3) {
                        ForEach(results, id: \.self) { format in
                            let selected = state.highlighted.flatMap { state.formats.indices.contains($0) ? state.formats[$0] : nil } == format
                            Button { state.select(format) } label: {
                                HStack {
                                    Image(systemName: format.panelSymbol).frame(width: 22)
                                    Text(state.presetName(for: format) ?? format.listTitle)
                                        .lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    if state.presetName(for: format) != nil {
                                        Text(format.panelTitle).font(.caption).foregroundStyle(.secondary)
                                    }
                                    if selected { Image(systemName: "return").accessibilityHidden(true) }
                                }
                                .padding(.horizontal, 8).frame(height: 29)
                                .background(.primary.opacity(selected ? 0.13 : 0), in: RoundedRectangle(cornerRadius: 7))
                                .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityAddTraits(selected ? [.isSelected] : [])
                        }
                    }
                }.frame(height: CGFloat(min(results.count, 5)) * 32)
            }
        }
        .padding(14).frame(width: 244)
        .modifier(LensSurface(shape: RoundedRectangle(cornerRadius: 21)))
        .onAppear { searchFocused = true }
        .accessibilityIdentifier("in-place-format-list")
    }
}

private struct RingIdentity: ViewModifier {
    let id: String
    let namespace: Namespace.ID
    let motion: Bool
    func body(content: Content) -> some View {
        if #available(macOS 26, *), motion {
            content.glassEffectID(id, in: namespace)
        } else { content }
    }
}

private struct SavedCapsule: View {
    @ObservedObject var state: InPlaceRingState
    let message: String
    let reduceMotion: Bool
    @Environment(\.inPlaceContrast) private var contrast
    @Environment(\.colorScheme) private var colorScheme
    @State private var ink: CGFloat = 0
    @State private var expanded = false
    @State private var preview: URL?
    @State private var drawingToken = UUID()

    var body: some View {
        HStack(spacing: 0) {
            ReceiptCheck().trim(from: 0, to: reduceMotion ? 1 : ink)
                .stroke(contrast.increased ? Color.primary : (colorScheme == .light ? Color(red: 0.05, green: 0.39, blue: 0.29) : .mint),
                        style: StrokeStyle(lineWidth: 3.25, lineCap: .round, lineJoin: .round))
                .frame(width: 21, height: 21).frame(width: 42, height: 42)
                .accessibilityHidden(true)
            if expanded || reduceMotion {
                Text(message).font(.callout.weight(.semibold)).lineLimit(2)
                    .truncationMode(.middle).frame(maxWidth: 184, alignment: .leading)
                if !state.outputs.isEmpty {
                    Menu {
                        Button("Preview") { preview = state.outputs.first }
                        Button("Reveal in Finder") { state.resultAction(.reveal) }
                        if state.outputs.count == 1 {
                            Button("Open") { state.resultAction(.open) }
                        }
                        Button(state.outputs.count == 1 ? "Copy File" : "Copy Files") { state.resultAction(.copy) }
                        Divider()
                        Button("Dismiss") { state.cancel() }
                    } label: {
                        Image(systemName: "ellipsis.circle").font(.system(size: 17))
                            .frame(width: 32, height: 32)
                    }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                        .fixedSize().accessibilityLabel("Saved file actions")
                        .accessibilityIdentifier("saved-file-actions")
                }
            }
        }
        .padding(.trailing, (expanded || reduceMotion) ? 7 : 0)
        .clipShape(Capsule())
        .modifier(LensSurface(shape: Capsule()))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(message)
        .onHover { state.receiptInteraction($0) }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in
            state.receiptInteraction(true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in
            state.receiptInteraction(preview != nil)
        }
        .quickLookPreview($preview, in: state.outputs)
        .onChange(of: preview) { _, url in state.receiptInteraction(url != nil) }
        .onAppear { draw() }
        .onChange(of: reduceMotion) { _, reduced in if reduced { drawingToken = UUID(); expanded = true } }
        .onDisappear { drawingToken = UUID() }
    }

    private func draw() {
        guard !reduceMotion else { expanded = true; return }
        let token = UUID()
        drawingToken = token
        withAnimation(RingMotion.ink, completionCriteria: .removed) {
            ink = 1
        } completion: {
            guard token == drawingToken else { return }
            withAnimation(RingMotion.reveal) { expanded = true }
        }
    }
}
