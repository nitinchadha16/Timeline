import PencilKit
import SwiftUI

/// What touches on the board do.
enum BoardMode: Hashable { case draw, shapes, connect }

/// What is selected in shapes mode.
enum BoardSelection: Hashable { case shape(UUID), text(UUID), connector(UUID) }

// MARK: - Board (ink + shapes layer)

/// One note page: PencilKit ink underneath, shapes / connectors / refined text on top.
struct NoteBoard: View {
    @Binding var page: NotePage
    @Binding var drawing: PKDrawing
    @Binding var selection: BoardSelection?
    var mode: BoardMode
    var tools: ScribbleToolState
    var clearToken: Int
    var undoToken: Int
    var onInkChange: () -> Void

    @AppStorage(SettingsKey.pencilOnly) private var pencilOnly = false
    @State private var drag: DragState?
    @State private var pendingConnector: (from: UUID, to: CGPoint)?

    private enum DragState {
        case move(BoardSelection, offset: CGSize)
        case resize(UUID, anchor: CGPoint)
        case none
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                RuledLines()
                ScribbleCanvas(drawing: $drawing,
                               tool: tools.tool, ink: tools.ink, width: tools.width(for: tools.tool),
                               pencilOnly: pencilOnly && UIDevice.current.userInterfaceIdiom == .pad,
                               clearToken: clearToken, undoToken: undoToken,
                               onChange: onInkChange,
                               onPencilDoubleTap: tools.toggleEraser)
                    .allowsHitTesting(mode == .draw)
                overlay
                    .contentShape(Rectangle())
                    .allowsHitTesting(mode != .draw)
                    .gesture(boardGesture)
            }
            .onAppear { page.canvasSize = geo.size }
            .onChange(of: geo.size) { _, size in page.canvasSize = size }
        }
        .clipped()
    }

    // MARK: Drawing the layer

    private var overlay: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for c in page.connectors { drawConnector(c, in: &ctx) }
                if let pending = pendingConnector, let from = page.shapes.first(where: { $0.id == pending.from }) {
                    let start = BoardGeometry.boundaryPoint(of: from, toward: pending.to)
                    BoardGeometry.arrow(from: start, to: pending.to, in: &ctx, color: Theme.violet, dashed: true)
                }
                for s in page.shapes {
                    let path = BoardGeometry.path(s.kind, in: s.frame)
                    let color = ScribbleInk(rawValue: s.ink)?.swatch ?? Theme.violet
                    ctx.fill(path, with: .color(color.opacity(0.08)))
                    ctx.stroke(path, with: .color(color), lineWidth: 2.5)
                    if selection == .shape(s.id) {
                        ctx.stroke(Path(s.frame.insetBy(dx: -6, dy: -6)),
                                   with: .color(Theme.violet), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        let h = BoardGeometry.handleRect(for: s)
                        ctx.fill(Path(ellipseIn: h), with: .color(Theme.violet))
                        ctx.stroke(Path(ellipseIn: h), with: .color(.white), lineWidth: 2)
                    }
                }
            }
            ForEach(page.shapes.filter { !$0.label.isEmpty }) { s in
                Text(s.label)
                    .font(Theme.body(min(16, max(11, s.size.height / 5)), 650))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .frame(width: max(20, s.size.width - 12), height: max(14, s.size.height - 8))
                    .position(s.center)
                    .allowsHitTesting(false)
            }
            ForEach(page.texts) { t in
                Text(t.text)
                    .font(.custom(BoardGeometry.refinedFontName, size: t.fontSize))
                    .foregroundStyle(ScribbleInk(rawValue: t.ink)?.swatch ?? Theme.textPrimary)
                    .fixedSize()
                    .padding(2)
                    .overlay {
                        if selection == .text(t.id) {
                            RoundedRectangle(cornerRadius: 4)
                                .strokeBorder(Theme.violet, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        }
                    }
                    .offset(x: t.origin.x - 2, y: t.origin.y - 2)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func drawConnector(_ c: BoardConnector, in ctx: inout GraphicsContext) {
        guard let a = page.shapes.first(where: { $0.id == c.from }),
              let b = page.shapes.first(where: { $0.id == c.to }) else { return }
        let start = BoardGeometry.boundaryPoint(of: a, toward: b.center)
        let end = BoardGeometry.boundaryPoint(of: b, toward: a.center)
        let selected = selection == .connector(c.id)
        BoardGeometry.arrow(from: start, to: end, in: &ctx,
                            color: selected ? Theme.violet : (ScribbleInk(rawValue: c.ink)?.swatch ?? Theme.textPrimary),
                            lineWidth: selected ? 3.5 : 2.2)
    }

    // MARK: Gestures

    private var boardGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .onChanged { value in
                switch mode {
                case .shapes: shapesDragChanged(value)
                case .connect: connectDragChanged(value)
                case .draw: break
                }
            }
            .onEnded { value in
                switch mode {
                case .shapes: shapesDragEnded(value)
                case .connect: connectDragEnded(value)
                case .draw: break
                }
            }
    }

    private func shapesDragChanged(_ value: DragGesture.Value) {
        if drag == nil {
            let p = value.startLocation
            if case .shape(let id) = selection, let s = page.shapes.first(where: { $0.id == id }),
               BoardGeometry.handleRect(for: s).insetBy(dx: -14, dy: -14).contains(p) {
                drag = .resize(id, anchor: CGPoint(x: s.frame.minX, y: s.frame.minY))
            } else if let hit = hitTest(p) {
                selection = hit
                drag = .move(hit, offset: offset(of: hit, from: p))
            } else {
                drag = DragState.none
            }
        }
        guard let drag else { return }
        let p = value.location
        switch drag {
        case .move(.shape(let id), let off):
            if let i = page.shapes.firstIndex(where: { $0.id == id }) {
                page.shapes[i].center = CGPoint(x: p.x + off.width, y: p.y + off.height)
            }
        case .move(.text(let id), let off):
            if let i = page.texts.firstIndex(where: { $0.id == id }) {
                page.texts[i].origin = CGPoint(x: p.x + off.width, y: p.y + off.height)
            }
        case .resize(let id, let anchor):
            if let i = page.shapes.firstIndex(where: { $0.id == id }) {
                let w = max(36, p.x - anchor.x), h = max(28, p.y - anchor.y)
                page.shapes[i].size = CGSize(width: w, height: h)
                page.shapes[i].center = CGPoint(x: anchor.x + w / 2, y: anchor.y + h / 2)
            }
        default:
            break
        }
    }

    private func shapesDragEnded(_ value: DragGesture.Value) {
        let moved = hypot(value.translation.width, value.translation.height) > 4
        if case .some(.none) = drag, !moved { selection = nil }
        drag = nil
    }

    private func connectDragChanged(_ value: DragGesture.Value) {
        if pendingConnector == nil {
            guard let from = shape(at: value.startLocation) else { return }
            pendingConnector = (from.id, value.location)
        } else {
            pendingConnector?.to = value.location
        }
    }

    private func connectDragEnded(_ value: DragGesture.Value) {
        defer { pendingConnector = nil }
        guard let pending = pendingConnector, let target = shape(at: value.location),
              target.id != pending.from else { return }
        let exists = page.connectors.contains { $0.from == pending.from && $0.to == target.id }
        if !exists {
            page.connectors.append(BoardConnector(from: pending.from, to: target.id, ink: tools.ink.rawValue))
        }
    }

    // MARK: Hit testing

    private func shape(at p: CGPoint) -> BoardShape? {
        page.shapes.last { $0.frame.insetBy(dx: -8, dy: -8).contains(p) }
    }

    private func hitTest(_ p: CGPoint) -> BoardSelection? {
        if let t = page.texts.last(where: { BoardGeometry.frame(of: $0).insetBy(dx: -6, dy: -6).contains(p) }) {
            return .text(t.id)
        }
        if let s = shape(at: p) { return .shape(s.id) }
        for c in page.connectors.reversed() {
            guard let a = page.shapes.first(where: { $0.id == c.from }),
                  let b = page.shapes.first(where: { $0.id == c.to }) else { continue }
            let start = BoardGeometry.boundaryPoint(of: a, toward: b.center)
            let end = BoardGeometry.boundaryPoint(of: b, toward: a.center)
            if BoardGeometry.distance(from: p, toSegment: start, end) < 12 { return .connector(c.id) }
        }
        return nil
    }

    private func offset(of hit: BoardSelection, from p: CGPoint) -> CGSize {
        switch hit {
        case .shape(let id):
            guard let s = page.shapes.first(where: { $0.id == id }) else { return .zero }
            return CGSize(width: s.center.x - p.x, height: s.center.y - p.y)
        case .text(let id):
            guard let t = page.texts.first(where: { $0.id == id }) else { return .zero }
            return CGSize(width: t.origin.x - p.x, height: t.origin.y - p.y)
        case .connector:
            return .zero
        }
    }
}

// MARK: - Geometry

enum BoardGeometry {
    /// A neat handwriting face that ships with iOS, used for refined handwriting.
    static let refinedFontName = "Noteworthy-Light"

    static func path(_ kind: ShapeKind, in r: CGRect) -> Path {
        switch kind {
        case .rectangle:
            return Path(r)
        case .rounded:
            return Path(roundedRect: r, cornerRadius: min(r.width, r.height) * 0.28)
        case .ellipse:
            return Path(ellipseIn: r)
        case .diamond:
            var p = Path()
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.closeSubpath()
            return p
        case .triangle:
            var p = Path()
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
            return p
        case .parallelogram:
            let inset = r.width * 0.18
            var p = Path()
            p.move(to: CGPoint(x: r.minX + inset, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - inset, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
            p.closeSubpath()
            return p
        }
    }

    /// Where a line from the shape's center toward `p` leaves the shape's outline.
    static func boundaryPoint(of s: BoardShape, toward p: CGPoint) -> CGPoint {
        let dx = p.x - s.center.x, dy = p.y - s.center.y
        guard dx != 0 || dy != 0 else { return s.center }
        let a = s.size.width / 2, b = s.size.height / 2
        let t: CGFloat
        switch s.kind {
        case .ellipse:
            t = 1 / sqrt(pow(dx / a, 2) + pow(dy / b, 2))
        case .diamond:
            t = 1 / (abs(dx) / a + abs(dy) / b)
        default:
            t = min(dx == 0 ? .infinity : a / abs(dx), dy == 0 ? .infinity : b / abs(dy))
        }
        return CGPoint(x: s.center.x + dx * t, y: s.center.y + dy * t)
    }

    static func arrow(from a: CGPoint, to b: CGPoint, in ctx: inout GraphicsContext,
                      color: Color, lineWidth: CGFloat = 2.2, dashed: Bool = false) {
        var line = Path()
        line.move(to: a)
        line.addLine(to: b)
        ctx.stroke(line, with: .color(color),
                   style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, dash: dashed ? [6, 5] : []))
        let angle = atan2(b.y - a.y, b.x - a.x)
        let length: CGFloat = 12
        var head = Path()
        head.move(to: b)
        head.addLine(to: CGPoint(x: b.x - length * cos(angle - .pi / 7), y: b.y - length * sin(angle - .pi / 7)))
        head.addLine(to: CGPoint(x: b.x - length * cos(angle + .pi / 7), y: b.y - length * sin(angle + .pi / 7)))
        head.closeSubpath()
        ctx.fill(head, with: .color(color))
    }

    static func handleRect(for s: BoardShape) -> CGRect {
        CGRect(x: s.frame.maxX - 2, y: s.frame.maxY - 2, width: 16, height: 16)
    }

    static func frame(of t: BoardText) -> CGRect {
        let font = UIFont(name: refinedFontName, size: t.fontSize) ?? .systemFont(ofSize: t.fontSize)
        let size = (t.text as NSString).size(withAttributes: [.font: font])
        return CGRect(origin: t.origin, size: size)
    }

    static func distance(from p: CGPoint, toSegment a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x, dy = b.y - a.y
        let len2 = dx * dx + dy * dy
        guard len2 > 0 else { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / len2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }
}

// MARK: - Thumbnail

/// A small, read-only rendering of a page for the notes grid.
struct PageThumbnail: View {
    var page: NotePage
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        GeometryReader { geo in
            let scale = min(geo.size.width / max(page.canvasSize.width, 1),
                            geo.size.height / max(page.canvasSize.height, 1))
            ZStack(alignment: .topLeading) {
                Canvas { ctx, _ in
                    ctx.scaleBy(x: scale, y: scale)
                    for c in page.connectors {
                        guard let a = page.shapes.first(where: { $0.id == c.from }),
                              let b = page.shapes.first(where: { $0.id == c.to }) else { continue }
                        BoardGeometry.arrow(from: BoardGeometry.boundaryPoint(of: a, toward: b.center),
                                            to: BoardGeometry.boundaryPoint(of: b, toward: a.center),
                                            in: &ctx, color: Theme.textSecondary)
                    }
                    for s in page.shapes {
                        ctx.stroke(BoardGeometry.path(s.kind, in: s.frame),
                                   with: .color(ScribbleInk(rawValue: s.ink)?.swatch ?? Theme.violet), lineWidth: 2.5)
                    }
                    for t in page.texts {
                        ctx.draw(Text(t.text).font(.custom(BoardGeometry.refinedFontName, size: t.fontSize))
                                    .foregroundStyle(ScribbleInk(rawValue: t.ink)?.swatch ?? Theme.textPrimary),
                                 at: t.origin, anchor: .topLeading)
                    }
                }
                if let image = inkImage(scale: scale) {
                    Image(uiImage: image).resizable().scaledToFit()
                        .frame(width: page.canvasSize.width * scale, height: page.canvasSize.height * scale)
                }
            }
        }
    }

    private func inkImage(scale: CGFloat) -> UIImage? {
        let drawing = page.pkDrawing
        guard !drawing.strokes.isEmpty else { return nil }
        var image: UIImage?
        UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light).performAsCurrent {
            image = drawing.image(from: CGRect(origin: .zero, size: page.canvasSize), scale: max(scale * 2, 0.5))
        }
        return image
    }
}
