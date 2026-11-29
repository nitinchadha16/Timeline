import PencilKit
import SwiftUI

/// What touches on the board do.
enum BoardMode: Hashable { case draw, shapes, connect, lasso }

/// What a freeform lasso loop picked up: ink strokes (indices into the page's drawing),
/// refined text and shapes. The outline is kept so the selection can be dragged by it.
struct LassoSelection: Equatable {
    var outline: [CGPoint]
    var strokes: [Int]
    var texts: Set<UUID>
    var shapes: Set<UUID>

    var path: Path {
        Path { p in
            p.addLines(outline)
            p.closeSubpath()
        }
    }

    func contains(_ point: CGPoint) -> Bool {
        path.contains(point) || path.boundingRect.insetBy(dx: -10, dy: -10).contains(point)
    }
}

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
    /// The lasso selection (lasso mode). The editor applies moves, colors and highlights.
    @Binding var lasso: LassoSelection?
    /// The selection was dragged by this much (page coordinates).
    var onLassoMove: (CGSize) -> Void = { _ in }
    /// A touch on this page's shapes / lasso layer: makes it the page being edited.
    var onActivate: () -> Void = {}
    /// The eraser touching the page (nil when it lifts): the editor erases refined text there.
    var onEraserTouch: (CGPoint?) -> Void = { _ in }
    /// Pinch with two fingers to zoom (iPhone).
    var zoomable = false
    /// Touches move and zoom the page instead of drawing or editing it (iPhone, drawing off).
    var navigating = false

    @AppStorage(SettingsKey.pencilOnly) private var pencilOnly = false
    @Environment(\.colorScheme) private var colorScheme
    /// The loop being drawn.
    @State private var lassoPoints: [CGPoint] = []
    /// How far the selection is being dragged.
    @State private var lassoDrag: CGSize?
    /// While dragging, the selected ink is lifted off the canvas and shown as an image that
    /// follows the finger; `saved` is the drawing to put back.
    @State private var lassoLifted: (saved: PKDrawing, image: UIImage, rect: CGRect)?
    /// The moved ink's image, kept briefly after the drop while the canvas redraws.
    @State private var lassoGhost: (image: UIImage, rect: CGRect)?
    @GestureState private var boardTouching = false
    /// The user's zoom on top of `fit`, and how far the zoomed page is moved (screen points).
    @State private var zoom: CGFloat = 1
    @State private var pan: CGSize = .zero
    @State private var magnifyStart: (zoom: CGFloat, pan: CGSize)?
    @State private var panStart: CGSize?
    private static let zoomRange: ClosedRange<CGFloat> = 1...5
    @State private var drag: DragState?
    @State private var pendingConnector: (from: UUID, to: CGPoint)?
    /// Zoom that fits the page's content on this screen (below 1 when the note was written on a
    /// bigger canvas, e.g. an iPad note opened on an iPhone). Fixed while writing, so the page
    /// doesn't jump under the pen; recomputed for a new page or a new canvas size.
    @State private var fit: CGFloat = 1

    private enum DragState {
        case move(BoardSelection, offset: CGSize)
        case resize(UUID, anchor: CGPoint)
        case none
    }

    var body: some View {
        GeometryReader { geo in
            let scale = fit
            ZStack(alignment: .topLeading) {
                RuledLines()
                ScribbleCanvas(drawing: $drawing,
                               tool: tools.tool, ink: tools.ink, width: tools.width(for: tools.tool),
                               opacity: tools.opacity(for: tools.tool),
                               pencilOnly: pencilOnly && UIDevice.current.userInterfaceIdiom == .pad,
                               clearToken: clearToken, undoToken: undoToken,
                               onChange: onInkChange,
                               onPencilDoubleTap: tools.toggleEraser,
                               onEraserTouch: onEraserTouch)
                    .allowsHitTesting(mode == .draw && !navigating)
                overlay
                    .contentShape(Rectangle())
                    .allowsHitTesting(mode != .draw && !navigating)
                    .gesture(boardGesture)
                    .onChange(of: boardTouching) { _, touching in
                        guard !touching else { return }
                        // A drag the system cancelled never reaches onEnded: put the ink back.
                        DispatchQueue.main.async {
                            guard !boardTouching, let lifted = lassoLifted else { return }
                            drawing = lifted.saved
                            lassoLifted = nil
                            lassoDrag = nil
                        }
                    }
            }
            // Drawn in page coordinates and scaled down as a whole, so ink, shapes and touches
            // all stay in the same coordinates the note was written in.
            .frame(width: geo.size.width / scale, height: geo.size.height / scale, alignment: .topLeading)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            // The user's zoom and pan sit on top, so page coordinates never change.
            .scaleEffect(zoom, anchor: .topLeading)
            .offset(pan)
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            // At 1× the surrounding page scroll moves the pages; once zoomed in, one finger pans.
            .gesture(panGesture(geo.size), including: navigating && zoom > 1 ? .all : .subviews)
            .simultaneousGesture(magnifyGesture(geo.size), including: zoomable ? .all : .subviews)
            .simultaneousGesture(resetZoomGesture, including: navigating ? .all : .subviews)
            .onAppear { refit(geo.size) }
            .onChange(of: geo.size) { _, size in
                refit(size)
                pan = clamped(pan, zoom: zoom, in: size)
            }
            .onChange(of: page.id) {
                refit(geo.size)
                zoom = 1
                pan = .zero
            }
        }
        .clipped()
    }

    // MARK: Zoom and pan

    /// Zooms around the point between the fingers.
    private func magnifyGesture(_ size: CGSize) -> some Gesture {
        MagnifyGesture()
            .onChanged { value in
                let start = magnifyStart ?? (zoom, pan)
                if magnifyStart == nil { magnifyStart = start }
                let newZoom = min(max(start.zoom * value.magnification, Self.zoomRange.lowerBound),
                                  Self.zoomRange.upperBound)
                let anchor = value.startLocation
                let k = newZoom / start.zoom
                let newPan = CGSize(width: anchor.x - (anchor.x - start.pan.width) * k,
                                    height: anchor.y - (anchor.y - start.pan.height) * k)
                zoom = newZoom
                pan = clamped(newPan, zoom: newZoom, in: size)
            }
            .onEnded { _ in magnifyStart = nil; panStart = nil }
    }

    /// One finger moves the zoomed page (only while drawing is off).
    private func panGesture(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                // The pinch moves the page itself while it runs.
                guard magnifyStart == nil else { panStart = nil; return }
                let start = panStart ?? pan
                if panStart == nil { panStart = start }
                pan = clamped(CGSize(width: start.width + value.translation.width,
                                     height: start.height + value.translation.height),
                              zoom: zoom, in: size)
            }
            .onEnded { _ in panStart = nil }
    }

    /// Double-tap goes back to the whole page.
    private var resetZoomGesture: some Gesture {
        TapGesture(count: 2).onEnded {
            withAnimation(.snappy) {
                zoom = 1
                pan = .zero
            }
        }
    }

    /// Keeps the zoomed page covering the screen.
    private func clamped(_ p: CGSize, zoom: CGFloat, in size: CGSize) -> CGSize {
        let minX = size.width - size.width * zoom, minY = size.height - size.height * zoom
        return CGSize(width: min(0, max(minX, p.width)), height: min(0, max(minY, p.height)))
    }

    /// Scales the page so everything on it is visible, keeping its aspect ratio.
    private func refit(_ size: CGSize) {
        guard size.width > 1, size.height > 1 else { return }
        var content = drawing.strokes.isEmpty ? CGRect.null : drawing.bounds
        for s in page.shapes { content = content.union(s.frame) }
        for t in page.texts { content = content.union(BoardGeometry.frame(of: t)) }
        var scale: CGFloat = 1
        if !content.isNull {
            let margin: CGFloat = 16
            scale = min(1, size.width / max(content.maxX + margin, 1), size.height / max(content.maxY + margin, 1))
            scale = max(scale, 0.25)
        }
        fit = scale
        // The page area this screen shows, in page coordinates (thumbnails and new shapes use it).
        page.canvasSize = CGSize(width: size.width / scale, height: size.height / scale)
    }

    // MARK: Drawing the layer

    private var overlay: some View {
        ZStack(alignment: .topLeading) {
            Canvas { ctx, _ in
                for c in page.connectors { drawConnector(c, in: &ctx) }
                if lassoPoints.count > 1 {
                    var loop = Path()
                    loop.addLines(lassoPoints)
                    ctx.stroke(loop, with: .color(Theme.violet), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [6, 5]))
                }
                if let lasso {
                    let d = lassoDrag ?? .zero
                    let outline = lasso.path.offsetBy(dx: d.width, dy: d.height)
                    ctx.fill(outline, with: .color(Theme.violet.opacity(0.06)))
                    ctx.stroke(outline, with: .color(Theme.violet), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [6, 5]))
                }
                if let pending = pendingConnector, let from = page.shapes.first(where: { $0.id == pending.from }) {
                    let start = BoardGeometry.boundaryPoint(of: from, toward: pending.to)
                    BoardGeometry.arrow(from: start, to: pending.to, in: &ctx, color: Theme.violet, dashed: true)
                }
                for s in page.shapes.map(displayed) {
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
            ForEach(page.shapes.filter { !$0.label.isEmpty }.map(displayed)) { s in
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
                    .offset(x: t.origin.x - 2 + textOffset(t).width, y: t.origin.y - 2 + textOffset(t).height)
                    .allowsHitTesting(false)
            }
            if let lifted = lassoLifted {
                let d = lassoDrag ?? .zero
                Image(uiImage: lifted.image)
                    .resizable()
                    .frame(width: lifted.rect.width, height: lifted.rect.height)
                    .offset(x: lifted.rect.minX + d.width, y: lifted.rect.minY + d.height)
                    .allowsHitTesting(false)
            } else if let ghost = lassoGhost {
                Image(uiImage: ghost.image)
                    .resizable()
                    .frame(width: ghost.rect.width, height: ghost.rect.height)
                    .offset(x: ghost.rect.minX, y: ghost.rect.minY)
                    .allowsHitTesting(false)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func drawConnector(_ c: BoardConnector, in ctx: inout GraphicsContext) {
        guard let a = page.shapes.first(where: { $0.id == c.from }).map(displayed),
              let b = page.shapes.first(where: { $0.id == c.to }).map(displayed) else { return }
        let start = BoardGeometry.boundaryPoint(of: a, toward: b.center)
        let end = BoardGeometry.boundaryPoint(of: b, toward: a.center)
        let selected = selection == .connector(c.id)
        BoardGeometry.arrow(from: start, to: end, in: &ctx,
                            color: selected ? Theme.violet : (ScribbleInk(rawValue: c.ink)?.swatch ?? Theme.textPrimary),
                            lineWidth: selected ? 3.5 : 2.2)
    }

    /// A shape as shown right now: moved along while its lasso selection is dragged.
    private func displayed(_ s: BoardShape) -> BoardShape {
        guard let d = lassoDrag, lasso?.shapes.contains(s.id) == true else { return s }
        var moved = s
        moved.center = CGPoint(x: s.center.x + d.width, y: s.center.y + d.height)
        return moved
    }

    private func textOffset(_ t: BoardText) -> CGSize {
        guard let d = lassoDrag, lasso?.texts.contains(t.id) == true else { return .zero }
        return d
    }

    // MARK: Gestures

    private var boardGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .local)
            .updating($boardTouching) { _, touching, _ in touching = true }
            .onChanged { value in
                onActivate()
                switch mode {
                case .shapes: shapesDragChanged(value)
                case .connect: connectDragChanged(value)
                case .lasso: lassoDragChanged(value)
                case .draw: break
                }
            }
            .onEnded { value in
                switch mode {
                case .shapes: shapesDragEnded(value)
                case .connect: connectDragEnded(value)
                case .lasso: lassoDragEnded(value)
                case .draw: break
                }
            }
    }

    // MARK: Lasso

    /// Starting inside the selection drags it; starting anywhere else draws a new loop.
    private func lassoDragChanged(_ value: DragGesture.Value) {
        if lassoDrag == nil, lassoPoints.isEmpty {
            if let lasso, lasso.contains(value.startLocation) {
                lassoDrag = .zero
                liftSelectedInk(lasso)
            } else {
                lasso = nil
                lassoPoints = [value.startLocation]
            }
        }
        if lassoDrag != nil {
            lassoDrag = value.translation
        } else if let last = lassoPoints.last, hypot(value.location.x - last.x, value.location.y - last.y) > 2 {
            lassoPoints.append(value.location)
        }
    }

    private func lassoDragEnded(_ value: DragGesture.Value) {
        if let d = lassoDrag {
            if let lifted = lassoLifted {
                drawing = lifted.saved
                lassoGhost = (lifted.image, lifted.rect.offsetBy(dx: d.width, dy: d.height))
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { lassoGhost = nil }
            }
            lassoLifted = nil
            lassoDrag = nil
            if hypot(d.width, d.height) > 1 { onLassoMove(d) }
            return
        }
        let points = lassoPoints
        lassoPoints = []
        lasso = select(inside: points)
    }

    /// Takes the selected strokes off the canvas and shows them as an image that follows the drag.
    private func liftSelectedInk(_ selection: LassoSelection) {
        let picked = selection.strokes.filter { drawing.strokes.indices.contains($0) }
        guard !picked.isEmpty else { return }
        let lifted = PKDrawing(strokes: picked.map { drawing.strokes[$0] })
        let rect = lifted.bounds.insetBy(dx: -4, dy: -4)
        guard rect.width > 0, rect.height > 0 else { return }
        var image: UIImage?
        UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light).performAsCurrent {
            image = lifted.image(from: rect, scale: UIScreen.main.scale)
        }
        guard let image else { return }
        let saved = drawing
        let keep = Set(picked)
        drawing = PKDrawing(strokes: drawing.strokes.indices.filter { !keep.contains($0) }.map { drawing.strokes[$0] })
        lassoLifted = (saved, image, rect)
    }

    /// Everything mostly inside the loop: strokes with most of their length inside, text and
    /// shapes whose middle is inside.
    private func select(inside outline: [CGPoint]) -> LassoSelection? {
        guard outline.count >= 3 else { return nil }
        let loop = Path { p in
            p.addLines(outline)
            p.closeSubpath()
        }
        let box = loop.boundingRect
        guard box.width > 8 || box.height > 8 else { return nil }
        var strokes: [Int] = []
        for (i, stroke) in drawing.strokes.enumerated() where box.intersects(stroke.renderBounds) {
            let points = stroke.path.interpolatedPoints(by: .distance(6)).map { $0.location.applying(stroke.transform) }
            guard !points.isEmpty else { continue }
            let inside = points.filter { loop.contains($0) }.count
            if Double(inside) >= Double(points.count) * 0.6 { strokes.append(i) }
        }
        let texts = Set(page.texts.filter {
            let f = BoardGeometry.frame(of: $0)
            return loop.contains(CGPoint(x: f.midX, y: f.midY))
        }.map(\.id))
        let shapes = Set(page.shapes.filter { loop.contains($0.center) }.map(\.id))
        guard !strokes.isEmpty || !texts.isEmpty || !shapes.isEmpty else { return nil }
        return LassoSelection(outline: outline, strokes: strokes, texts: texts, shapes: shapes)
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
    /// A handwriting face that ships with iOS (Bradley Hand), used for refined handwriting.
    static let refinedFontName = "BradleyHandITCTT-Bold"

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
