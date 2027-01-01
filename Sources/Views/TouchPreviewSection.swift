import SwiftUI

/// The live touch preview: the raw pad next to the pad after the user's orientation.
struct TouchPreviewSection: View {
    @Environment(StatusViewModel.self) private var status
    @Environment(SettingsViewModel.self) private var settings
    var transform: AxisTransform
    var target: DeviceTarget
    /// Shows the trackpad picked in the edge slider settings, with the areas where its slides start.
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
                          edges: showsEdgeSliders ? settings.shownEdgeSliders[app: settings.shownEdgeApp] : nil)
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

    private func edgeSliderDevice() -> DeviceSnapshot? {
        status.liveDevices().first { $0.isTrackpad && $0.info.builtIn == settings.showsBuiltInEdgeSliders }
    }
}

private struct PadCanvas: View {
    typealias Pad = Metrics.Pad

    var title: LocalizedStringKey
    var device: DeviceSnapshot?
    var transform: AxisTransform
    var edges: EdgeActions?

    private static let palette: [Color] = [.blue, .pink, .green, .orange, .purple, .teal, .yellow, .red, .indigo, .mint]

    var body: some View {
        VStack(spacing: Spacing.sm) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Canvas { ctx, size in
                draw(in: &ctx, size: size)
            }
            .frame(width: Pad.canvas, height: Pad.canvas)
            .background {
                if let edges {
                    let (size, scale) = face(in: CGSize(width: Pad.canvas, height: Pad.canvas))
                    EdgeAreas(edges: edges, size: size, scale: scale, finger: finger)
                }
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
