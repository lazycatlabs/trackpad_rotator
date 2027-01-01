import SwiftUI

/// The live touch preview: the raw pad next to the pad after the user's orientation.
struct TouchPreviewSection: View {
    @Environment(StatusViewModel.self) private var status
    @Environment(SettingsViewModel.self) private var settings
    var transform: AxisTransform
    var target: DeviceTarget
    /// Shows the trackpad picked in the edge slider settings, with the areas where its slides start and where
    /// double taps count. A click on an edge opens that edge's settings.
    var showsEdgeSliders = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / Metrics.Pad.frameRate)) { _ in
            let device = showsEdgeSliders ? edgeSliderDevice() : pickDevice()
            // Edge sliders on a trackpad that isn't remapped follow its own edges.
            let transform = showsEdgeSliders && device?.matches(target) == false ? AxisTransform() : transform
            HStack(spacing: Spacing.xxl) {
                PadCanvas(title: "Raw (trackpad's view)", device: device, transform: AxisTransform())
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                PadCanvas(title: "Mapped (your view)", device: device, transform: transform,
                          edges: showsEdgeSliders && settings.shownEdgeSliders.on ? settings.shownEdgeSliders[app: settings.shownEdgeApp] : nil,
                          corners: showsEdgeSliders ? settings.shownCorners : nil, edgesAreClickable: showsEdgeSliders)
            }
        }
    }

    /// Prefer the device being touched right now, then any targeted trackpad.
    private func pickDevice() -> DeviceSnapshot? {
        let all = status.liveDevices()
        return all.filter { $0.isTrackpad }.max { $0.lastTouch < $1.lastTouch }
            ?? all.first { $0.matches(target) }
            ?? all.first
    }

    /// The trackpad picked in the edge slider settings. While it isn't connected and has no edge or corner to show,
    /// the preview keeps following the fingers on any other.
    private func edgeSliderDevice() -> DeviceSnapshot? {
        status.liveDevices().first { $0.isTrackpad && $0.info.builtIn == settings.showsBuiltInEdgeSliders }
            ?? (settings.shownEdgeSliders.on || !settings.shownCorners.areAllOff ? nil : pickDevice())
    }
}

private struct PadCanvas: View {
    typealias Pad = Metrics.Pad

    var title: LocalizedStringKey
    var device: DeviceSnapshot?
    var transform: AxisTransform
    var edges: EdgeActions?
    var corners: CornerActions?
    var edgesAreClickable = false

    private static let palette: [Color] = [.blue, .pink, .green, .orange, .purple, .teal, .yellow, .red, .indigo, .mint]

    var body: some View {
        let (faceSize, scale) = face(in: CGSize(width: Pad.canvas, height: Pad.canvas))
        VStack(spacing: Spacing.sm) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Canvas { ctx, size in
                draw(in: &ctx, size: size)
            }
            .frame(width: Pad.canvas, height: Pad.canvas)
            .background {
                if let edges { EdgeAreas(edges: edges, size: faceSize, scale: scale, finger: finger) }
                if let corners { CornerAreas(corners: corners, size: faceSize, scale: scale, finger: finger) }
            }
            .overlay {
                if edgesAreClickable { EdgeTargets(size: faceSize, scale: scale) }
            }
            Text(readout).font(.caption.monospaced()).foregroundStyle(.secondary)
                .frame(height: Pad.readoutHeight, alignment: .top)
        }
    }

    private var padSize: (w: Double, h: Double) {
        if let d = device, d.info.width > 0, d.info.height > 0 { return (d.widthMM, d.heightMM) }
        return Pad.defaultSizeMM
    }

    /// Converts a normalized touch to a point relative to the pad centre in the mapped frame (mm).
    private func mapped(_ t: TouchPoint) -> (x: Double, y: Double) {
        let (w, h) = padSize
        let px = (Double(t.x) - 0.5) * w
        let py = (0.5 - Double(t.y)) * h // flip so +y is down
        return transform.apply(px, py)
    }

    /// The pad as you see it, scaled to fit: its size in points, and points per mm.
    private func face(in canvas: CGSize) -> (size: CGSize, scale: Double) {
        let (w, h) = padSize
        let out = transform.apply(w, h)
        let ow = abs(out.x), oh = abs(out.y)
        let scale = min((canvas.width - Pad.inset * 2) / ow, (canvas.height - Pad.inset * 2) / oh)
        return (CGSize(width: ow * scale, height: oh * scale), scale)
    }

    /// The one finger on the pad, in mm from its centre. With more, no slide starts.
    private var finger: (x: Double, y: Double)? {
        let touching = device?.touches.filter(\.isTouching) ?? []
        return touching.count == 1 ? mapped(touching[0]) : nil
    }

    private var readout: String {
        guard let t = device?.touches.first(where: \.isTouching) else { return "no touch" }
        let (w, h) = padSize
        let m = mapped(t)
        let out = transform.apply(w, h)
        let nx = m.x / abs(out.x) + 0.5
        let ny = 0.5 - m.y / abs(out.y)
        return String(format: "x %.2f  y %.2f", nx, ny)
    }

    private func draw(in ctx: inout GraphicsContext, size: CGSize) {
        let (w, h) = padSize
        let (faceSize, scale) = face(in: size)
        let center = CGPoint(x: size.width / 2, y: size.height / 2)
        let rect = CGRect(origin: CGPoint(x: center.x - faceSize.width / 2, y: center.y - faceSize.height / 2), size: faceSize)
        let face = Path(roundedRect: rect, cornerRadius: Radius.lg)

        ctx.fill(face, with: .color(.secondary.opacity(Opacity.fill)))
        ctx.stroke(face, with: .color(.secondary.opacity(Opacity.border)), lineWidth: Metrics.hairline)

        func toView(_ p: (x: Double, y: Double)) -> CGPoint {
            CGPoint(x: center.x + p.x * scale, y: center.y + p.y * scale)
        }

        // Mark the trackpad's own top edge (the edge farthest from you when it's unrotated).
        let topMid = toView(transform.apply(0, -h / 2))
        var edge = Path()
        edge.move(to: toView(transform.apply(-w * Pad.topEdgeHalfLength, -h / 2)))
        edge.addLine(to: toView(transform.apply(w * Pad.topEdgeHalfLength, -h / 2)))
        ctx.stroke(edge, with: .color(.accentColor), style: StrokeStyle(lineWidth: Pad.topEdgeWidth, lineCap: .round))
        let labelPos = CGPoint(x: center.x + (topMid.x - center.x) * Pad.topLabelPosition,
                               y: center.y + (topMid.y - center.y) * Pad.topLabelPosition)
        ctx.draw(Text("pad top").font(.caption2).foregroundColor(.accentColor), at: labelPos)

        // Arrow showing the trackpad's own +X direction.
        let xFrom = toView(transform.apply(-w * Pad.axisHalfLength, h * Pad.axisOffset))
        let xTo = toView(transform.apply(w * Pad.axisHalfLength, h * Pad.axisOffset))
        var arrow = Path()
        arrow.move(to: xFrom)
        arrow.addLine(to: xTo)
        let axisColor = GraphicsContext.Shading.color(.secondary.opacity(Opacity.muted))
        ctx.stroke(arrow, with: axisColor, lineWidth: Pad.axisWidth)
        let head = Pad.axisHeadRadius
        ctx.fill(Path(ellipseIn: CGRect(x: xTo.x - head, y: xTo.y - head, width: head * 2, height: head * 2)), with: axisColor)
        ctx.draw(Text("pad +X").font(.caption2).foregroundColor(.secondary),
                 at: CGPoint(x: (xFrom.x + xTo.x) / 2, y: (xFrom.y + xTo.y) / 2 - Pad.axisLabelLift))

        guard let touches = device?.touches else { return }
        for t in touches where (1...6).contains(t.state) {
            let p = toView(mapped(t))
            let r = min(Pad.touchRadius.upperBound, max(Pad.touchRadius.lowerBound, Double(t.size) * Pad.touchScale))
            let color = Self.palette[Int(abs(t.id)) % Self.palette.count]
            let circle = Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
            ctx.fill(circle, with: .color(color.opacity(t.isTouching ? Opacity.strong : Opacity.faint)))
            ctx.draw(Text("\(t.id)").font(.caption2.bold()).foregroundColor(.white), at: p)
        }
    }
}

/// Where a finger can land to start a slide on each edge that has an action, to scale.
/// An area lights up while the finger is in it.
private struct EdgeAreas: View {
    var edges: EdgeActions
    var size: CGSize
    var scale: Double
    var finger: (x: Double, y: Double)?

    var body: some View {
        let halfWidth = size.width / scale / 2, halfHeight = size.height / scale / 2
        ZStack {
            area("Left edge area", "preview.left", edges.left, .leading, distance: finger.map { $0.x + halfWidth })
            area("Right edge area", "preview.right", edges.right, .trailing, distance: finger.map { halfWidth - $0.x })
            area("Top edge area", "preview.top", edges.top, .top, distance: finger.map { $0.y + halfHeight })
            area("Bottom edge area", "preview.bottom", edges.bottom, .bottom, distance: finger.map { halfHeight - $0.y })
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: Radius.lg))
    }

    /// `distance` is how far the finger is from this edge, in mm.
    @ViewBuilder private func area(_ label: LocalizedStringKey, _ identifier: String, _ setting: EdgeSetting,
                                   _ edge: Alignment, distance: Double?) -> some View {
        if setting.action != .off {
            let depth = setting.width * scale
            let isSide = edge == .leading || edge == .trailing
            let isLit = distance.map { $0 < setting.width } ?? false
            Color.accentColor.opacity(isLit ? Opacity.muted : Opacity.faint)
                .frame(width: isSide ? depth : nil, height: isSide ? nil : depth)
                .accessibilityElement()
                .accessibilityLabel(Text("\(Text(label)), \(setting.width.formatted()) mm"))
                .accessibilityIdentifier(identifier)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: edge)
        }
    }
}

/// Where a double tap counts in each corner that has an action, to scale and in another colour than the edges.
/// An area lights up while the finger is in it.
private struct CornerAreas: View {
    var corners: CornerActions
    var size: CGSize
    var scale: Double
    var finger: (x: Double, y: Double)?

    var body: some View {
        ZStack {
            area("Top left corner area", .topLeft, .topLeading)
            area("Top right corner area", .topRight, .topTrailing)
            area("Bottom left corner area", .bottomLeft, .bottomLeading)
            area("Bottom right corner area", .bottomRight, .bottomTrailing)
        }
        .frame(width: size.width, height: size.height)
        .clipShape(.rect(cornerRadius: Radius.lg))
    }

    @ViewBuilder private func area(_ label: LocalizedStringKey, _ corner: Corner, _ alignment: Alignment) -> some View {
        if corners[corner].action != .off {
            let side = CornerTapTracker.size * scale
            let touched = finger.flatMap {
                CornerTapTracker.corner(at: $0, halfWidth: size.width / scale / 2, halfHeight: size.height / scale / 2)
            }
            Color.orange.opacity(touched == corner ? Opacity.strong : Opacity.border)
                .frame(width: side, height: side)
                .accessibilityElement()
                .accessibilityLabel(Text("\(Text(label)), \(CornerTapTracker.size.formatted()) mm"))
                .accessibilityIdentifier("preview.\(corner.rawValue)")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
        }
    }
}

/// Makes the pad's edges clickable, including those that are off: a click opens that edge's settings.
/// Nothing here follows the fingers, so the preview's redraws don't reach it or an open popover.
private struct EdgeTargets: View {
    @Environment(SettingsViewModel.self) private var settings
    var size: CGSize
    var scale: Double
    @State private var mouse: CGPoint?

    var body: some View {
        @Bindable var settings = settings
        let actions = $settings.shownEdgeSliders[app: settings.shownEdgeApp]
        // Clicks count a little outside the pad too.
        let pad = CGRect(origin: CGPoint(x: Metrics.Pad.inset, y: Metrics.Pad.inset), size: size)
        ZStack {
            EdgeTarget(title: "Left", identifier: "left", edge: .leading, pad: pad, scale: scale, mouse: mouse, setting: actions.left)
            EdgeTarget(title: "Right", identifier: "right", edge: .trailing, pad: pad, scale: scale, mouse: mouse, setting: actions.right)
            EdgeTarget(title: "Top", identifier: "top", edge: .top, pad: pad, scale: scale, mouse: mouse, setting: actions.top)
            EdgeTarget(title: "Bottom", identifier: "bottom", edge: .bottom, pad: pad, scale: scale, mouse: mouse, setting: actions.bottom)
        }
        .frame(width: size.width + Metrics.Pad.inset * 2, height: size.height + Metrics.Pad.inset * 2)
        // Followed here because `onHover` on a target ignores its shape and lights up the wrong edge.
        .onContinuousHover { phase in
            if case .active(let location) = phase { mouse = location } else { mouse = nil }
        }
    }
}

/// One clickable edge: dashed while it does nothing, highlighted under the mouse and while its settings are open.
private struct EdgeTarget: View {
    typealias Pad = Metrics.Pad

    @Environment(SettingsViewModel.self) private var settings
    var title: LocalizedStringKey
    var identifier: String
    var edge: Edge
    /// The pad within this view.
    var pad: CGRect
    var scale: Double
    var mouse: CGPoint?
    @Binding var setting: EdgeSetting
    @State private var isOpen = false

    var body: some View {
        let depth = setting.width * scale
        let area = strip(depth: depth).intersection(Path(roundedRect: pad, cornerRadius: Radius.lg))
        let target = strip(depth: max(depth, Pad.edgeTargetDepth), outset: Pad.inset)
        let action = settings.shownEdgeSliders.on ? setting.action : .off
        Button { isOpen = true } label: {
            ZStack {
                Color.clear
                if isOpen || mouse.map({ target.contains($0) }) == true {
                    area.fill(Color.accentColor.opacity(Opacity.faint))
                    area.stroke(Color.accentColor, lineWidth: Metrics.hairline)
                } else if action == .off {
                    area.stroke(.secondary.opacity(Opacity.muted), style: StrokeStyle(lineWidth: Metrics.hairline, dash: Pad.edgeOffDash))
                }
            }
            .contentShape(target)
        }
        .buttonStyle(.plain)
        .contentShape([.accessibility, .focusEffect], target)
        .accessibilityLabel("\(Text(title)) edge")
        .accessibilityValue(action.title)
        .accessibilityHint("Opens this edge's settings")
        .accessibilityIdentifier("preview.target.\(identifier)")
        .popover(isPresented: $isOpen, attachmentAnchor: .rect(.rect(area.boundingRect)), arrowEdge: edge) {
            EdgeSettingsPage(title: title, identifier: "preview.settings.\(identifier)",
                             sideways: edge == .top || edge == .bottom, setting: $setting)
        }
    }

    /// A strip along this edge. Its ends are cut at 45°, so strips never overlap
    /// and a corner belongs to the nearest edge.
    private func strip(depth: Double, outset: Double = 0) -> Path {
        let outer = ends(in: pad.insetBy(dx: -outset, dy: -outset))
        let inner = ends(in: pad.insetBy(dx: depth, dy: depth))
        return Path { path in
            path.addLines([outer.0, outer.1, inner.1, inner.0])
            path.closeSubpath()
        }
    }

    /// Both ends of this edge of a rectangle.
    private func ends(in rect: CGRect) -> (CGPoint, CGPoint) {
        switch edge {
        case .leading: (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.minX, y: rect.maxY))
        case .trailing: (CGPoint(x: rect.maxX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.maxY))
        case .top: (CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY))
        case .bottom: (CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.maxY))
        }
    }
}

/// The popover of an edge clicked in the preview: the same controls as its row in the edge slider settings,
/// and the trackpad's switch, since an edge does nothing while that is off.
private struct EdgeSettingsPage: View {
    @Environment(SettingsViewModel.self) private var settings
    var title: LocalizedStringKey
    var identifier: String
    var sideways: Bool
    @Binding var setting: EdgeSetting

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: Spacing.md) {
            Toggle(settings.showsBuiltInEdgeSliders ? "Edge sliders on the built‑in trackpad" : "Edge sliders on the Magic Trackpad",
                   isOn: $settings.shownEdgeSliders.on)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("preview.settings.on")
            EdgeRow(title: title, identifier: identifier, sideways: sideways, setting: $setting)
                .disabled(!settings.shownEdgeSliders.on)
        }
        .padding(Spacing.xl)
        .frame(width: Metrics.Pad.edgeSettingsWidth)
    }
}
