import AppKit
import ConversionCore
import SwiftUI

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

/// The drop destination and the visible glass use the same path in top-left coordinates.
enum InPlaceRingLayout {
    static let size = CGSize(width: 360, height: 320)
    static let center = CGPoint(x: size.width / 2, y: size.height / 2)
    static let petalSize = CGSize(width: 106, height: 69)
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

    static func slot(at point: CGPoint, formats: [OutputFormat]) -> Int? {
        let count = visibleCount(formats)
        return (0..<count).first { index in
            let p = position(for: index, count: count)
            let rect = CGRect(x: p.x - petalSize.width / 2, y: p.y - petalSize.height / 2,
                              width: petalSize.width, height: petalSize.height)
            return GlassPetal(angle: angle(for: index, count: count)).path(in: rect).contains(point)
        }
    }

    static func target(at point: CGPoint, formats: [OutputFormat]) -> Int? {
        guard let index = slot(at: point, formats: formats) else { return nil }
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

    static func filtered(_ formats: [OutputFormat], query: String) -> [OutputFormat] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return formats.filter { term.isEmpty || ($0.listTitle + " " + $0.rawValue + " " + $0.pathExtension).localizedCaseInsensitiveContains(term) }
    }
}

/// A rounded, inward-tapering optical lens. Its artwork stays upright at every bearing.
private struct GlassPetal: Shape {
    let angle: Double

    func path(in rect: CGRect) -> Path {
        let radial = CGPoint(x: cos(angle), y: sin(angle))
        func point(_ out: CGFloat, _ across: CGFloat) -> CGPoint {
            CGPoint(x: rect.midX + rect.width / 2 * (out * radial.x - across * radial.y),
                    y: rect.midY + rect.height / 2 * (out * radial.y + across * radial.x))
        }
        var path = Path()
        path.move(to: point(0.98, 0))
        path.addCurve(to: point(0.56, 0.88), control1: point(0.98, 0.44), control2: point(0.91, 0.78))
        path.addCurve(to: point(-0.59, 0.66), control1: point(0.15, 1.00), control2: point(-0.28, 0.88))
        path.addCurve(to: point(-0.98, 0), control1: point(-0.88, 0.48), control2: point(-0.98, 0.25))
        path.addCurve(to: point(-0.59, -0.66), control1: point(-0.98, -0.25), control2: point(-0.88, -0.48))
        path.addCurve(to: point(0.56, -0.88), control1: point(-0.28, -0.88), control2: point(0.15, -1.00))
        path.addCurve(to: point(0.98, 0), control1: point(0.91, -0.78), control2: point(0.98, -0.44))
        path.closeSubpath()
        return path
    }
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
                shape.stroke(.primary.opacity(policy.increased ? 0.85 : 0.35), lineWidth: 1)
            } else {
                shape.stroke(LinearGradient(stops: [
                    .init(color: .white.opacity(0.95), location: 0),
                    .init(color: .white.opacity(0.20), location: 0.39),
                    .init(color: .black.opacity(colorScheme == .light ? 0.38 : 0.24), location: 0.76),
                    .init(color: .white.opacity(0.44), location: 1)
                ], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }
        }
        .overlay {
            if colorScheme == .dark && !policy.increased && !policy.solid {
                shape.stroke(.white.opacity(0.19), lineWidth: 0.8).allowsHitTesting(false)
            }
        }
        .background {
            shape.fill(.black.opacity(colorScheme == .light ? 0.17 : 0.28))
                .blur(radius: 3).offset(y: 2.5).allowsHitTesting(false)
        }
    }
}

struct InPlaceRingView: View {
    @ObservedObject var state: InPlaceRingState
    @Environment(\.accessibilityReduceTransparency) private var solid
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        InPlaceRingContent(state: state, contrast: .init(solid: solid, increased: contrast == .increased))
    }
}

struct InPlaceRingContent: View {
    @ObservedObject var state: InPlaceRingState
    let contrast: InPlaceContrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiate
    @State private var unfolded = false
    @FocusState private var searchFocused: Bool

    private var count: Int { InPlaceRingLayout.visibleCount(state.formats) }

    var body: some View {
        ZStack {
            if let message = state.message {
                Label {
                    Text(message).font(.callout.weight(.semibold)).lineLimit(4)
                } icon: { Image(systemName: state.feedback.symbol).imageScale(.large) }
                .padding(.horizontal, 16).padding(.vertical, 11)
                .modifier(LensSurface(shape: RoundedRectangle(cornerRadius: 19)))
                .frame(maxWidth: 312).accessibilityElement(children: .combine)
            } else if state.showsList {
                formatList
            } else {
                ring
            }
        }
        .frame(width: InPlaceRingLayout.size.width, height: InPlaceRingLayout.size.height)
        .environment(\.inPlaceContrast, contrast)
        .onChange(of: state.showsList) { _, open in if open { searchFocused = true } }
        .accessibilityAction(.escape) { state.cancel() }
    }

    private func unfold() {
        withAnimation(reduceMotion ? nil : .spring(duration: 0.23, bounce: 0.12)) { unfolded = true }
    }

    @ViewBuilder private var ring: some View {
        Group {
            if #available(macOS 26, *) {
                GlassEffectContainer(spacing: 6) { controls }
            } else { controls }
        }
        .task {
            await Task.yield()
            if !Task.isCancelled { unfold() }
        }
        .onDisappear { unfolded = false }
        .onContinuousHover { phase in
            switch phase {
            case let .active(point):
                let index = InPlaceRingLayout.target(at: point, formats: state.formats)
                if state.highlighted != index { state.highlighted = index }
            case .ended: state.highlighted = nil
            }
        }
    }

    private var controls: some View {
        ZStack {
            hub.position(InPlaceRingLayout.center)
            ForEach(0..<count, id: \.self) { index in
                let point = InPlaceRingLayout.position(for: index, count: count)
                petal(index)
                    .position(unfolded || reduceMotion ? point : InPlaceRingLayout.center)
            }
            if !state.formats.isEmpty && state.formats.count <= InPlaceRingLayout.limit {
                Button { state.showsList = true } label: {
                    Label("List view", systemImage: "list.bullet")
                        .font(.caption.weight(.semibold)).padding(.horizontal, 10).frame(height: 25)
                        .modifier(LensSurface(shape: Capsule()))
                }.buttonStyle(.plain).accessibilityIdentifier("in-place-list")
                    .position(x: InPlaceRingLayout.center.x, y: count < 3 ? 221 : 304)
            }
        }
        .frame(width: InPlaceRingLayout.size.width, height: InPlaceRingLayout.size.height)
    }

    private var hub: some View {
        Button { state.cancel() } label: {
            VStack(spacing: 4) {
                if let url = state.previewURL {
                    SourceArtwork(url: url, multiple: false, compact: true)
                        .accessibilityHidden(true)
                } else {
                    Image(systemName: "doc.on.doc.fill")
                        .symbolRenderingMode(.hierarchical).font(.system(size: 20, weight: .medium))
                        .accessibilityHidden(true)
                }
                Text(state.name.isEmpty ? "Selected files" : state.name)
                    .font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    .allowsTightening(true).minimumScaleFactor(0.88).truncationMode(.middle)
                Text("Cancel").font(.system(size: 10, weight: .medium)).foregroundStyle(.primary.opacity(0.76))
            }
            .padding(.horizontal, 7).frame(width: 108, height: 70)
            .modifier(LensSurface(shape: RoundedRectangle(cornerRadius: 25, style: .continuous)))
            .contentShape(RoundedRectangle(cornerRadius: 25))
        }.buttonStyle(.plain)
        .accessibilityLabel("Cancel conversion for " + state.name)
        .accessibilityIdentifier("in-place-cancel")
        .help("Drag back to the center or press Escape to cancel.")
    }

    private func petal(_ index: Int) -> some View {
        let more = state.formats.count > InPlaceRingLayout.limit && index == count - 1
        let format = state.formats[index]
        let selected = state.highlighted == index
        let angle = InPlaceRingLayout.angle(for: index, count: count)
        let shape = GlassPetal(angle: angle)
        return Button {
            if more { state.showsList = true } else { state.select(format) }
        } label: {
            VStack(spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: more ? "ellipsis" : format.panelSymbol)
                        .font(.system(size: 11, weight: .bold))
                        .frame(width: 20, height: 17)
                        .background((more ? Color.secondary : format.panelTint).opacity(contrast.increased ? 0 : 0.29),
                                    in: RoundedRectangle(cornerRadius: 5))
                    if !more {
                        Text("\(index + 1)").font(.system(size: 9, weight: .bold, design: .monospaced))
                            .frame(width: 12, height: 12)
                            .overlay { RoundedRectangle(cornerRadius: 3).stroke(.primary.opacity(0.40), lineWidth: 0.65) }
                    }
                }
                Text(more ? "More" : format.panelTitle)
                    .font(.system(size: 15, weight: .semibold, design: .rounded)).lineLimit(1)
            }
            .offset(x: cos(angle) * 2, y: sin(angle) * 2)
            .frame(width: InPlaceRingLayout.petalSize.width, height: InPlaceRingLayout.petalSize.height)
            .modifier(LensSurface(shape: shape, tint: selected ? .accentColor.opacity(0.52) : nil))
            .overlay {
                if selected {
                    shape.stroke(Color.primary, lineWidth: contrast.increased || differentiate ? 3 : 1.8)
                }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .scaleEffect(selected && !reduceMotion ? 1.045 : 1)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.09), value: selected)
        .accessibilityLabel(more ? "More formats" : "Convert to " + format.listTitle)
        .accessibilityHint(more ? "Open the searchable format list." : format.panelHint + " Shortcut \(index + 1).")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .accessibilityIdentifier(more ? "in-place-more" : "in-place-" + format.rawValue)
        .help(more ? "Show all formats" : format.panelHint)
    }

    private var formatList: some View {
        let results = InPlaceRingLayout.filtered(state.formats, query: state.query)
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
                                    Text(format.listTitle)
                                    Spacer()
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
