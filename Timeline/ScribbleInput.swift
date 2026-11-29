import PencilKit
import SwiftUI
import Vision

// MARK: - Tools

enum ScribbleTool: String, Hashable {
    case pen, marker, eraser

    var symbol: String {
        switch self {
        case .pen: "pencil"
        case .marker: "highlighter"
        case .eraser: "eraser"
        }
    }

    var label: String {
        switch self {
        case .pen: "Pen"
        case .marker: "Highlighter"
        case .eraser: "Eraser"
        }
    }

    var widthRange: ClosedRange<CGFloat> {
        self == .marker ? 6...40 : 1...16
    }
}

/// Ink colors. Black is drawn white on the dark theme by PencilKit automatically.
enum ScribbleInk: Int, CaseIterable, Identifiable {
    case ink, gray, violet, blue, cyan, emerald, lime, amber, orange, rose, pink, brown

    var id: Int { rawValue }
    var uiColor: UIColor {
        switch self {
        case .ink: .black
        case .gray: UIColor(hex: 0x64748B)
        case .violet: UIColor(hex: 0x7C3AED)
        case .blue: UIColor(hex: 0x2563EB)
        case .cyan: UIColor(hex: 0x0891B2)
        case .emerald: UIColor(hex: 0x059669)
        case .lime: UIColor(hex: 0x65A30D)
        case .amber: UIColor(hex: 0xD97706)
        case .orange: UIColor(hex: 0xEA580C)
        case .rose: UIColor(hex: 0xE11D48)
        case .pink: UIColor(hex: 0xDB2777)
        case .brown: UIColor(hex: 0x92400E)
        }
    }
    var swatch: Color {
        self == .ink ? Theme.textPrimary : Color(uiColor: uiColor)
    }
}

/// Tool, color and stroke widths, shared by the inline pad and its maximized copy.
/// Everything is remembered between launches (UserDefaults): the tool last used, the pen's and
/// the highlighter's own color and width, and the highlighter's opacity.
@Observable final class ScribbleToolState {
    private static let store = UserDefaults.standard

    var tool: ScribbleTool = ScribbleTool(rawValue: store.string(forKey: "scribbleTool") ?? "") ?? .pen {
        didSet { Self.store.set(tool.rawValue, forKey: "scribbleTool") }
    }
    /// The pen or highlighter to go back to after the eraser.
    var lastInkTool: ScribbleTool = ScribbleTool(rawValue: store.string(forKey: "scribbleLastInkTool") ?? "") ?? .pen {
        didSet { Self.store.set(lastInkTool.rawValue, forKey: "scribbleLastInkTool") }
    }
    var penInk: ScribbleInk = ScribbleInk(rawValue: UserDefaults.standard.object(forKey: "penInk") as? Int ?? -1) ?? .ink {
        didSet { UserDefaults.standard.set(penInk.rawValue, forKey: "penInk") }
    }
    var markerInk: ScribbleInk = ScribbleInk(rawValue: UserDefaults.standard.object(forKey: "markerInk") as? Int ?? -1) ?? .amber {
        didSet { UserDefaults.standard.set(markerInk.rawValue, forKey: "markerInk") }
    }
    /// 0.1...1, applied on top of PencilKit's own highlighter transparency.
    var markerOpacity: CGFloat = (UserDefaults.standard.object(forKey: "markerOpacity") as? Double).map { CGFloat($0) } ?? 1 {
        didSet { UserDefaults.standard.set(markerOpacity, forKey: "markerOpacity") }
    }
    var penWidth: CGFloat = ScribbleToolState.storedWidth("penWidth", default: 4, in: ScribbleTool.pen.widthRange) {
        didSet { Self.store.set(Double(penWidth), forKey: "penWidth") }
    }
    var markerWidth: CGFloat = ScribbleToolState.storedWidth("markerWidth", default: 14, in: ScribbleTool.marker.widthRange) {
        didSet { Self.store.set(Double(markerWidth), forKey: "markerWidth") }
    }

    private static func storedWidth(_ key: String, default value: CGFloat, in range: ClosedRange<CGFloat>) -> CGFloat {
        guard let saved = store.object(forKey: key) as? Double else { return value }
        return min(max(CGFloat(saved), range.lowerBound), range.upperBound)
    }

    /// The color of the current tool (the eraser shows the last pen or highlighter's color).
    var ink: ScribbleInk {
        get { inkTool == .marker ? markerInk : penInk }
        set { if inkTool == .marker { markerInk = newValue } else { penInk = newValue } }
    }

    private var inkTool: ScribbleTool { tool == .eraser ? lastInkTool : tool }

    func ink(for tool: ScribbleTool) -> ScribbleInk { tool == .marker ? markerInk : penInk }

    /// Opacity strokes are drawn with: the highlighter's setting, or full for the pen.
    func opacity(for tool: ScribbleTool) -> CGFloat { tool == .marker ? markerOpacity : 1 }

    func width(for tool: ScribbleTool) -> CGFloat { tool == .marker ? markerWidth : penWidth }

    func setWidth(_ value: CGFloat, for tool: ScribbleTool) {
        if tool == .marker { markerWidth = value } else { penWidth = value }
    }

    func toggleEraser() {
        if tool == .eraser { tool = lastInkTool } else { lastInkTool = tool; tool = .eraser }
    }
}

// MARK: - Pad (canvas + tool bar)

/// Handwriting surface for the task editor. Reports each change so the caller can recognize the ink.
struct ScribblePad: View {
    @Binding var drawing: PKDrawing
    var status: ScribbleStatus
    var onChange: () -> Void
    /// Fills the available space (the maximized sheet) instead of using a fixed height.
    var isExpanded = false
    var tools: ScribbleToolState? = nil
    var onCollapse: (() -> Void)? = nil

    @AppStorage(SettingsKey.pencilOnly) private var pencilOnly = false
    @State private var ownTools = ScribbleToolState()
    @State private var clearToken = 0
    @State private var undoToken = 0
    @State private var widthPopover: ScribbleTool?
    @State private var maximized = false

    private var state: ScribbleToolState { tools ?? ownTools }
    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    /// Tool row must fit a ~360pt iPhone sheet without widening the layout.
    private var buttonSize: CGFloat { isPad ? 34 : 30 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "applepencil.and.scribble")
                Text(isPad ? "SCRIBBLE CANVAS" : "HANDWRITING CANVAS").tracking(0.8)
                Spacer()
                statusLabel
            }
            .font(Theme.body(10, 800))
            .foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, 16)
            .padding(.top, 12)

            ZStack(alignment: .topLeading) {
                RuledLines()
                ScribbleCanvas(drawing: $drawing,
                               tool: state.tool, ink: state.ink,
                               width: state.width(for: state.tool),
                               opacity: state.opacity(for: state.tool),
                               pencilOnly: pencilOnly && isPad,
                               clearToken: clearToken, undoToken: undoToken,
                               onChange: onChange,
                               onPencilDoubleTap: state.toggleEraser)
            }
            .frame(height: isExpanded ? nil : (isPad ? 230 : 180))
            .frame(maxHeight: isExpanded ? .infinity : nil)

            toolbar
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
        }
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface1))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.cardShadow, radius: 14, y: 6)
        .fullScreenCover(isPresented: $maximized) {
            ScribblePad(drawing: $drawing, status: status, onChange: onChange,
                        isExpanded: true, tools: state, onCollapse: { maximized = false })
                .padding(16)
                .background(Theme.canvas.ignoresSafeArea())
        }
    }

    @ViewBuilder private var statusLabel: some View {
        switch status {
        case .idle:
            EmptyView()
        case .recognizing:
            HStack(spacing: 4) {
                ProgressView().controlSize(.mini)
                Text("READING")
            }
            .foregroundStyle(Theme.violetSoft)
        case .recognized:
            Label("PARSED", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.emeraldSoft)
        case .unreadable:
            Label("TRY WRITING LARGER", systemImage: "questionmark.circle").foregroundStyle(Theme.amber)
        }
    }

    private var toolbar: some View {
        HStack(spacing: isPad ? 4 : 1) {
            ForEach([ScribbleTool.pen, .marker, .eraser], id: \.self) { t in
                toolButton(t.symbol, active: state.tool == t, label: t.label) { select(t) }
                    .popover(item: Binding(get: { widthPopover == t ? t : nil },
                                           set: { widthPopover = $0 })) { tool in
                        WidthPicker(tool: tool, state: state)
                            .presentationCompactAdaptation(.popover)
                    }
            }
            Rectangle().fill(Theme.hairline).frame(width: 1, height: 22).padding(.horizontal, 4)
            ScrollView(.horizontal) {
                HStack(spacing: isPad ? 2 : 0) {
                    ForEach(ScribbleInk.allCases) { c in
                        Button {
                            state.ink = c
                            if state.tool == .eraser { state.tool = state.lastInkTool }
                        } label: {
                            Circle().fill(c.swatch)
                                .frame(width: isPad ? 20 : 18, height: isPad ? 20 : 18)
                                .padding(3)
                                .overlay(Circle().strokeBorder(state.ink == c ? Theme.violet : .clear, lineWidth: 2))
                                .frame(width: buttonSize, height: buttonSize)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(c) ink")
                    }
                }
            }
            .scrollIndicators(.hidden)
            Spacer(minLength: 4)
            toolButton("arrow.uturn.backward", active: false, label: "Undo") { undoToken += 1 }
                .disabled(drawing.strokes.isEmpty)
            toolButton("trash", active: false, label: "Clear") { clearToken += 1 }
                .disabled(drawing.strokes.isEmpty)
            toolButton(isExpanded ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                       active: false, label: isExpanded ? "Minimize" : "Maximize") {
                if isExpanded { onCollapse?() } else { maximized = true }
            }
        }
        .padding(.horizontal, 6).padding(.vertical, 4)
        .background(Capsule().fill(Theme.surface2))
    }

    /// Tapping the active pen or highlighter again opens its width options.
    private func select(_ t: ScribbleTool) {
        if state.tool == t, t != .eraser {
            widthPopover = t
            return
        }
        state.tool = t
        if t != .eraser { state.lastInkTool = t }
    }

    private func toolButton(_ symbol: String, active: Bool, label: String,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? .white : Theme.textSecondary)
                .frame(width: buttonSize, height: buttonSize)
                .background(Circle().fill(active ? Theme.violet : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

extension ScribbleTool: Identifiable { var id: Self { self } }

/// Stroke width for the pen or highlighter, with a live preview.
struct WidthPicker: View {
    var tool: ScribbleTool
    @Bindable var state: ScribbleToolState

    var body: some View {
        let width = Binding(get: { state.width(for: tool) }, set: { state.setWidth($0, for: tool) })
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("\(tool.label) width").font(Theme.body(13, 750)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(Int(width.wrappedValue)) pt").font(Theme.body(13, 700)).monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
            }
            Capsule()
                .fill(state.ink(for: tool).swatch.opacity(tool == .marker ? 0.45 * state.markerOpacity : 1))
                .frame(width: 180, height: width.wrappedValue)
                .frame(height: 44)
                .frame(maxWidth: .infinity)
            Slider(value: width, in: tool.widthRange, step: 1)
                .tint(Theme.violet)
            if tool == .marker {
                HStack {
                    Text("Opacity").font(Theme.body(13, 750)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("\(Int((state.markerOpacity * 100).rounded()))%").font(Theme.body(13, 700)).monospacedDigit()
                        .foregroundStyle(Theme.textPrimary)
                }
                Slider(value: $state.markerOpacity, in: 0.1...1, step: 0.05)
                    .tint(Theme.violet)
            }
        }
        .padding(16)
        .frame(width: 240)
    }
}

/// Slider for the gap between the ruled lines, with a small live preview.
struct LineSpacingPicker: View {
    @AppStorage(SettingsKey.ruledLineSpacing) private var spacing = RuledLines.defaultSpacing

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Line spacing").font(Theme.body(13, 750)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(Int(spacing)) pt").font(Theme.body(13, 700)).monospacedDigit()
                    .foregroundStyle(Theme.textPrimary)
            }
            RuledLines()
                .frame(height: 110)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(Theme.surface1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack(spacing: 10) {
                Image(systemName: "minus").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.textSecondary)
                Slider(value: $spacing, in: RuledLines.spacingRange, step: 2)
                    .tint(Theme.violet)
                    .accessibilityLabel("Line spacing")
                Image(systemName: "plus").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.textSecondary)
            }
            Button("Reset") { withAnimation(.snappy) { spacing = RuledLines.defaultSpacing } }
                .font(Theme.body(12, 700))
                .foregroundStyle(Theme.violetSoft)
                .disabled(spacing == RuledLines.defaultSpacing)
        }
        .padding(16)
        .frame(width: 240)
    }
}

enum ScribbleStatus: Equatable { case idle, recognizing, recognized, unreadable }

struct RuledLines: View {
    static let defaultSpacing: Double = 46
    static let spacingRange: ClosedRange<Double> = 24...96

    @AppStorage(SettingsKey.ruledLineSpacing) private var spacing = RuledLines.defaultSpacing

    var body: some View {
        let gap = CGFloat(min(max(spacing, Self.spacingRange.lowerBound), Self.spacingRange.upperBound))
        Canvas { ctx, size in
            var y = gap
            while y < size.height {
                ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1)),
                         with: .color(Theme.textTertiary.opacity(0.18)))
                y += gap
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - PencilKit bridge

struct ScribbleCanvas: UIViewRepresentable {
    @Binding var drawing: PKDrawing
    var tool: ScribbleTool
    var ink: ScribbleInk
    var width: CGFloat
    var opacity: CGFloat = 1
    var pencilOnly: Bool
    var clearToken: Int
    var undoToken: Int
    var onChange: () -> Void
    var onPencilDoubleTap: () -> Void
    /// Where the eraser touches the canvas (nil when it lifts), so layers above the ink
    /// (refined text in notes) can be erased too.
    var onEraserTouch: ((CGPoint?) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> PKCanvasView {
        let canvas = InkCanvasView()
        canvas.backgroundColor = .clear
        canvas.isOpaque = false
        canvas.isScrollEnabled = false
        canvas.drawing = drawing
        context.coordinator.lastSynced = drawing
        canvas.delegate = context.coordinator
        canvas.addInteraction(context.coordinator.pencilInteraction)
        canvas.addGestureRecognizer(InkTouchLock())
        context.coordinator.installEraserCursor(on: canvas)
        apply(to: canvas, context.coordinator)
        context.coordinator.clearToken = clearToken
        context.coordinator.undoToken = undoToken
        return canvas
    }

    func updateUIView(_ canvas: PKCanvasView, context: Context) {
        let c = context.coordinator
        c.parent = self
        c.inUpdate = true
        defer { c.inUpdate = false }
        apply(to: canvas, c)
        let undo = c.undoToken != undoToken, clear = c.clearToken != clearToken
        c.undoToken = undoToken
        c.clearToken = clearToken
        // Takes a drawing set from outside: a new page, a refined page, or the other (inline /
        // maximized) canvas. Only when the binding really changed: comparing with the canvas
        // instead would push a stale binding over a stroke that was just drawn and wipe it.
        if drawing != c.lastSynced {
            c.lastSynced = drawing
            if canvas.drawing != drawing {
                c.replaceDrawing(on: canvas, with: drawing)
                // Undo history belongs to the drawing it was made on.
                canvas.undoManager?.removeAllActions()
            }
        }
        guard undo || clear else { return }
        if clear {
            c.applyingBinding = true
            canvas.drawing = PKDrawing()
            c.applyingBinding = false
            canvas.undoManager?.removeAllActions()
        }
        if undo { canvas.undoManager?.undo() }
        // Changes made here happen while SwiftUI is updating the view, where writing the binding
        // is dropped; without this the undone ink came back on the next update (e.g. a tool change).
        let result = canvas.drawing
        c.lastSynced = result
        DispatchQueue.main.async {
            c.parent.drawing = result
            c.parent.onChange()
        }
    }

    /// Sets the tool only when it changed. Setting it on every SwiftUI update ended the stroke
    /// being drawn whenever an update landed mid-stroke (e.g. the title suggestion after the
    /// previous stroke), and that stroke was then lost.
    private func apply(to canvas: PKCanvasView, _ c: Coordinator) {
        let policy: PKCanvasViewDrawingPolicy = pencilOnly ? .pencilOnly : .anyInput
        if canvas.drawingPolicy != policy { canvas.drawingPolicy = policy }
        let key = "\(tool)|\(ink.rawValue)|\(width)|\(tool == .marker ? opacity : 1)"
        guard key != c.toolKey else { return }
        c.toolKey = key
        c.eraserActive = tool == .eraser
        let color = ink.uiColor.withAlphaComponent(min(max(opacity, 0.05), 1))
        switch tool {
        case .pen: canvas.tool = PKInkingTool(.pen, color: ink.uiColor, width: width)
        case .marker: canvas.tool = PKInkingTool(.marker, color: color, width: width)
        case .eraser: canvas.tool = PKEraserTool(.vector)
        }
    }

    /// A canvas with its own undo history, so "Undo" never undoes typing in a text field (or
    /// ink on another canvas) that shares the window's undo manager.
    final class InkCanvasView: PKCanvasView {
        private let ownUndoManager = UndoManager()
        override var undoManager: UndoManager? { ownUndoManager }
    }

    final class Coordinator: NSObject, PKCanvasViewDelegate, UIPencilInteractionDelegate {
        var parent: ScribbleCanvas
        var clearToken = 0
        var undoToken = 0
        /// Set while the canvas takes the binding's drawing, so that isn't echoed back as an edit.
        var applyingBinding = false
        /// The drawing the binding and the canvas last agreed on.
        var lastSynced = PKDrawing()
        var toolKey: String?
        /// Inside updateUIView, where writing the binding is dropped.
        var inUpdate = false
        lazy var pencilInteraction: UIPencilInteraction = {
            let i = UIPencilInteraction()
            i.delegate = self
            return i
        }()

        init(_ parent: ScribbleCanvas) { self.parent = parent }

        /// Swaps in a drawing set from outside (refine, undo, a lasso move, another page).
        /// PencilKit blanks the canvas while it re-renders a new drawing, which flashed the whole
        /// page; a snapshot of the old ink covers that and then fades into the new one.
        func replaceDrawing(on canvas: PKCanvasView, with drawing: PKDrawing) {
            applyingBinding = true
            defer { applyingBinding = false }
            let hasInk = !canvas.drawing.strokes.isEmpty || !drawing.strokes.isEmpty
            guard hasInk, canvas.window != nil, canvas.bounds.width > 0,
                  let cover = canvas.snapshotView(afterScreenUpdates: false) else {
                canvas.drawing = drawing
                return
            }
            cover.frame = canvas.bounds
            cover.isUserInteractionEnabled = false
            canvas.addSubview(cover)
            canvas.drawing = drawing
            UIView.animate(withDuration: 0.2, delay: 0.15, options: [.allowUserInteraction]) {
                cover.alpha = 0
            } completion: { _ in
                cover.removeFromSuperview()
            }
        }

        // MARK: Eraser cursor

        /// A small eraser drawn where the pen or finger touches (or the Pencil hovers) while
        /// the eraser is the tool, so it's clear what will be rubbed out.
        private let eraserCursor: UIView = {
            let size: CGFloat = 30
            let ring = UIView(frame: CGRect(x: 0, y: 0, width: size, height: size))
            ring.layer.cornerRadius = size / 2
            ring.layer.borderWidth = 1.5
            ring.layer.borderColor = UIColor.systemGray.cgColor
            ring.backgroundColor = UIColor.systemBackground.withAlphaComponent(0.85)
            ring.layer.shadowColor = UIColor.black.cgColor
            ring.layer.shadowOpacity = 0.2
            ring.layer.shadowRadius = 3
            ring.layer.shadowOffset = CGSize(width: 0, height: 1)
            let icon = UIImageView(image: UIImage(systemName: "eraser.fill",
                                                  withConfiguration: UIImage.SymbolConfiguration(pointSize: 13, weight: .semibold)))
            icon.tintColor = .secondaryLabel
            icon.contentMode = .center
            icon.frame = ring.bounds
            ring.addSubview(icon)
            ring.isUserInteractionEnabled = false
            ring.isHidden = true
            return ring
        }()

        var eraserActive = false {
            didSet { if !eraserActive { eraserCursor.isHidden = true } }
        }

        func installEraserCursor(on canvas: PKCanvasView) {
            canvas.addSubview(eraserCursor)
            let tracker = TouchTracker { [weak self, weak canvas] point, type in
                guard let self, let canvas else { return }
                self.moveEraserCursor(to: point, in: canvas)
                guard self.eraserActive else { return }
                // In Pencil-only mode a finger scrolls; it doesn't erase.
                if let point {
                    if canvas.drawingPolicy == .pencilOnly, type != .pencil { return }
                    self.parent.onEraserTouch?(point)
                } else {
                    self.parent.onEraserTouch?(nil)
                }
            }
            canvas.addGestureRecognizer(tracker)
            let hover = UIHoverGestureRecognizer(target: self, action: #selector(hovered(_:)))
            canvas.addGestureRecognizer(hover)
        }

        @objc private func hovered(_ g: UIHoverGestureRecognizer) {
            guard let canvas = g.view as? PKCanvasView else { return }
            switch g.state {
            case .began, .changed: moveEraserCursor(to: g.location(in: canvas), in: canvas)
            default: moveEraserCursor(to: nil, in: canvas)
            }
        }

        private func moveEraserCursor(to point: CGPoint?, in canvas: PKCanvasView) {
            guard eraserActive, let point else {
                eraserCursor.isHidden = true
                return
            }
            if eraserCursor.superview !== canvas { canvas.addSubview(eraserCursor) }
            canvas.bringSubviewToFront(eraserCursor)
            eraserCursor.center = point
            eraserCursor.isHidden = false
        }

        func canvasViewDrawingDidChange(_ canvasView: PKCanvasView) {
            guard !applyingBinding else { return }
            let drawing = canvasView.drawing
            lastSynced = drawing
            if inUpdate {
                DispatchQueue.main.async { [self] in
                    parent.drawing = drawing
                    parent.onChange()
                }
                return
            }
            parent.drawing = drawing
            parent.onChange()
        }

        func pencilInteraction(_ interaction: UIPencilInteraction,
                               didReceiveTap tap: UIPencilInteraction.Tap) {
            parent.onPencilDoubleTap()
        }
    }
}

/// Reports where a touch is on the canvas (nil when it lifts) without taking part in drawing.
private final class TouchTracker: UIGestureRecognizer, UIGestureRecognizerDelegate {
    private let report: (CGPoint?, UITouch.TouchType?) -> Void

    init(report: @escaping (CGPoint?, UITouch.TouchType?) -> Void) {
        self.report = report
        super.init(target: nil, action: nil)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
        delegate = self
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let t = touches.first, let view { report(t.location(in: view), t.type) }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        guard let t = touches.first, let view else { return }
        // Every point since the last frame, so a fast swipe doesn't skip over small text.
        for c in event.coalescedTouches(for: t) ?? [t] { report(c.location(in: view), t.type) }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }

    /// Never recognizes; it only watches touches.
    private func finish(_ event: UIEvent) {
        let active = event.allTouches?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
        if !active {
            report(nil, nil)
            state = .failed
        }
    }

    /// Keeps receiving touches while PencilKit's drawing gesture runs.
    func gestureRecognizer(_ g: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

// MARK: - Persistence

/// Saved handwriting, one file per task, kept beside (not inside) tasks.json so widgets never load ink.
nonisolated enum DrawingStore {
    private static var directory: URL {
        let base = TaskRepository.fileURL.deletingLastPathComponent().appendingPathComponent("Drawings")
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }

    private static func url(for id: UUID) -> URL {
        directory.appendingPathComponent("\(id.uuidString).drawing")
    }

    static func load(_ id: UUID) -> PKDrawing? {
        guard let data = try? Data(contentsOf: url(for: id)) else { return nil }
        return try? PKDrawing(data: data)
    }

    /// Writes the drawing, or removes the file when there is no ink left. Marks it for upload.
    static func save(_ drawing: PKDrawing, for id: UUID) {
        guard !drawing.strokes.isEmpty else { return delete(id) }
        try? drawing.dataRepresentation().write(to: url(for: id), options: .atomic)
        SyncState.update { $0.dirtyDrawings.insert(id) }
    }

    /// `markDirty: false` when the deletion came from sync or from deleting the whole task.
    static func delete(_ id: UUID, markDirty: Bool = true) {
        let existed = FileManager.default.fileExists(atPath: url(for: id).path)
        try? FileManager.default.removeItem(at: url(for: id))
        if markDirty && existed { SyncState.update { $0.dirtyDrawings.insert(id) } }
    }

    static func data(for id: UUID) -> Data? { try? Data(contentsOf: url(for: id)) }

    /// Stores a drawing that arrived from another device.
    static func write(_ data: Data, for id: UUID) {
        try? data.write(to: url(for: id), options: .atomic)
    }
}

/// While a stroke is on the canvas, stops the page around it from scrolling, so the ink isn't
/// dragged away mid-stroke. In Pencil-only mode, fingers still scroll the page.
private final class InkTouchLock: UIGestureRecognizer {
    private weak var lockedScrollView: UIScrollView?

    override init(target: Any? = nil, action: Selector? = nil) {
        super.init(target: target, action: action)
        cancelsTouchesInView = false
        delaysTouchesBegan = false
        delaysTouchesEnded = false
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        guard lockedScrollView == nil, let canvas = view as? PKCanvasView else { return }
        let draws = canvas.drawingPolicy != .pencilOnly || touches.contains { $0.type == .pencil }
        guard draws, let scroll = enclosingScrollView(of: canvas), scroll.isScrollEnabled else { return }
        scroll.isScrollEnabled = false
        lockedScrollView = scroll
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { finish(event) }

    override func reset() {
        unlock()
        super.reset()
    }

    /// Never recognizes; it only watches touches.
    private func finish(_ event: UIEvent) {
        let active = event.allTouches?.contains { $0.phase != .ended && $0.phase != .cancelled } ?? false
        if !active { state = .failed }
    }

    private func unlock() {
        lockedScrollView?.isScrollEnabled = true
        lockedScrollView = nil
    }

    private func enclosingScrollView(of view: UIView) -> UIScrollView? {
        var v = view.superview
        while let current = v {
            if let scroll = current as? UIScrollView { return scroll }
            v = current.superview
        }
        return nil
    }
}

// MARK: - Recognition

nonisolated enum HandwritingRecognizer {
    /// On-device handwriting → text (Vision). Lines are read top-to-bottom, left-to-right.
    static func recognize(_ drawing: PKDrawing) async -> String {
        await recognizeLines(drawing).joined(separator: " ")
    }

    /// Each written line separately, top to bottom.
    static func recognizeLines(_ drawing: PKDrawing) async -> [String] {
        await recognizeLineBoxes(drawing).map(\.text)
    }

    /// Each written line with where it sits on the canvas (canvas coordinates).
    static func recognizeLineBoxes(_ drawing: PKDrawing) async -> [(text: String, rect: CGRect)] {
        guard !drawing.strokes.isEmpty, let (image, bounds) = await render(drawing) else { return [] }
        let found = await Task.detached(priority: .userInitiated) { observations(in: image) }.value
        return groupLines(found).map { line in
            let r = line.rect
            let rect = CGRect(x: bounds.minX + r.minX * bounds.width,
                              y: bounds.minY + (1 - r.maxY) * bounds.height,
                              width: r.width * bounds.width,
                              height: r.height * bounds.height)
            return (normalizeLookalikes(line.text), rect)
        }
    }

    /// Black ink on white, whatever the theme or ink color, so Vision sees clean contrast.
    @MainActor private static func render(_ drawing: PKDrawing) -> (CGImage, CGRect)? {
        var mono = drawing
        mono.strokes = drawing.strokes.map { stroke in
            var s = stroke
            s.ink = PKInk(.pen, color: .black)
            return s
        }
        let bounds = mono.bounds.insetBy(dx: -24, dy: -24)
        guard bounds.width > 1, bounds.height > 1 else { return nil }
        var ink: UIImage?
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            ink = mono.image(from: bounds, scale: 2)
        }
        guard let ink else { return nil }
        let renderer = UIGraphicsImageRenderer(size: bounds.size, format: {
            let f = UIGraphicsImageRendererFormat()
            f.scale = 2
            f.opaque = true
            return f
        }())
        guard let image = renderer.image(actions: { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: bounds.size))
            ink.draw(in: CGRect(origin: .zero, size: bounds.size))
        }).cgImage else { return nil }
        return (image, bounds)
    }

    /// Every piece of text Vision finds, with its normalized box (origin bottom-left, like Vision).
    static func observations(in image: CGImage, correct: Bool = true) -> [(text: String, rect: CGRect)] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.usesLanguageCorrection = correct
        request.recognitionLanguages = ["en-US"]
        do {
            try VNImageRequestHandler(cgImage: image).perform([request])
        } catch {
            return []
        }
        return (request.results ?? []).compactMap { o in
            o.topCandidates(1).first.map { ($0.string, o.boundingBox) }
        }
    }

    /// Joins pieces that sit on the same line (they overlap vertically by at least half the smaller
    /// one's height) into lines, top to bottom, left to right. Measured against the pieces
    /// themselves, not the page, so closely written lines on a full page stay separate.
    private static func groupLines(_ found: [(text: String, rect: CGRect)]) -> [(text: String, rect: CGRect)] {
        var lines: [(parts: [(text: String, rect: CGRect)], rect: CGRect)] = []
        // Vision's origin is bottom-left: higher maxY means higher on the canvas.
        for o in found.sorted(by: { $0.rect.midY > $1.rect.midY }) {
            let match = lines.indices.first { i in
                let r = lines[i].rect
                let overlap = min(r.maxY, o.rect.maxY) - max(r.minY, o.rect.minY)
                return overlap >= 0.5 * min(r.height, o.rect.height)
            }
            if let i = match {
                lines[i].parts.append(o)
                lines[i].rect = lines[i].rect.union(o.rect)
            } else {
                lines.append(([o], o.rect))
            }
        }
        return lines
            .sorted { $0.rect.midY > $1.rect.midY }
            .map { line in
                (line.parts.sorted { $0.rect.minX < $1.rect.minX }.map(\.text).joined(separator: " "), line.rect)
            }
    }

    /// Handwritten "3" is often read as Cyrillic "з" (and similar), which breaks time parsing.
    static func normalizeLookalikes(_ text: String) -> String {
        let map: [Character: Character] = [
            "з": "3", "З": "3", "о": "o", "О": "O", "а": "a", "А": "A", "е": "e", "Е": "E",
            "р": "p", "Р": "P", "с": "c", "С": "C", "х": "x", "Х": "X", "у": "y", "к": "k",
            "м": "m", "М": "M", "т": "t", "Т": "T", "н": "h", "Н": "H", "в": "b", "В": "B", "І": "I", "і": "i",
        ]
        return String(text.map { map[$0] ?? $0 })
    }
}

// MARK: - Parsing

/// What a line of handwriting means: “Design review tomorrow 3pm 1h #work !”.
nonisolated struct ScribbleParse: Equatable {
    var raw: String
    var title: String
    /// Start of the detected day.
    var day: Date?
    /// Exact start when a time of day was written.
    var time: Date?
    var duration: Int?
    var priority: TaskPriority?
    var category: TaskCategory?
    var isMeeting = false

    var isEmpty: Bool { raw.trimmingCharacters(in: .whitespaces).isEmpty }

    static func parse(_ raw: String, now: Date = .now, calendar: Calendar = .current) -> ScribbleParse {
        var text = " " + raw.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression) + " "
        var result = ScribbleParse(raw: raw, title: "")

        // #category (or a close synonym)
        if let m = firstMatch(#"#([A-Za-z]+)"#, in: text) {
            let tag = String(text[m.range(at: 1)]).lowercased()
            result.category = category(for: tag)
            text.removeSubrange(m.range(at: 0))
        }

        // Priority: "!!" / "!" / "urgent" / "p1"
        if let m = firstMatch(#"(?i)(?:^|\s)(!{1,3}|urgent|asap|p[1-3])(?=\s|$)"#, in: text) {
            let token = String(text[m.range(at: 1)]).lowercased()
            switch token {
            case "!!!", "!!", "urgent", "asap", "p1": result.priority = .urgent
            case "!", "p2": result.priority = .high
            default: result.priority = .medium
            }
            text.removeSubrange(m.range(at: 1))
        }
        // Trailing "!" glued to the last word ("Call mom!")
        if result.priority == nil, let m = firstMatch(#"(\w)(!+)(?=\s*$)"#, in: text) {
            result.priority = text[m.range(at: 2)].count > 1 ? .urgent : .high
            text.removeSubrange(m.range(at: 2))
        }

        // Duration: "1h", "90 min", "for 2 hours", "1.5h"
        if let m = firstMatch(#"(?i)(?:\bfor\s+)?\b(\d+(?:\.\d+)?)\s*(h|hr|hrs|hour|hours|m|min|mins|minute|minutes)\b"#, in: text) {
            let value = Double(text[m.range(at: 1)]) ?? 0
            let unit = text[m.range(at: 2)].lowercased()
            let minutes = Int((unit.hasPrefix("h") ? value * 60 : value).rounded())
            if (5...720).contains(minutes) {
                result.duration = minutes
                text.removeSubrange(m.range(at: 0))
            }
        }

        // Date / time via the system date detector.
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue),
           let match = detector.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
           let date = match.date,
           let range = Range(match.range, in: text) {
            let phrase = String(text[range])
            result.day = calendar.startOfDay(for: date)
            if mentionsTime(phrase) { result.time = date }
            if match.duration > 0, result.duration == nil {
                result.duration = Int(match.duration / 60)
            }
            text.replaceSubrange(range, with: " ")
        }

        result.isMeeting = firstMatch(#"(?i)\b(meeting|meet with|call with|1:1|one on one|standup|sync with|interview)\b"#,
                                      in: raw) != nil

        result.title = cleanTitle(text)
        return result
    }

    private static func mentionsTime(_ phrase: String) -> Bool {
        firstMatch(#"(?i)(\d\s*(am|pm|a\.m\.|p\.m\.))|(\d{1,2}[:.]\d{2})|\b(noon|midnight|tonight|morning|afternoon|evening)\b|\bat\s+\d"#,
                   in: phrase) != nil
    }

    private static func category(for tag: String) -> TaskCategory? {
        if let exact = TaskCategory.allCases.first(where: { $0.rawValue.hasPrefix(tag) || tag.hasPrefix($0.rawValue) }) {
            return exact
        }
        // Tolerate a misread last letter ("#worl"): match on the first three letters.
        if tag.count >= 3, let near = TaskCategory.allCases.first(where: { $0.rawValue.hasPrefix(String(tag.prefix(3))) }) {
            return near
        }
        let synonyms: [String: TaskCategory] = [
            "deep": .focus, "deepwork": .focus, "study": .focus,
            "job": .work, "office": .work, "dev": .work, "eng": .work, "engineering": .work,
            "call": .meeting, "sync": .meeting, "meet": .meeting,
            "home": .personal, "family": .personal, "errand": .personal, "errands": .personal, "groceries": .personal,
            "gym": .health, "fitness": .health, "run": .health, "doctor": .health, "dentist": .health,
        ]
        return synonyms[tag]
    }

    private static func cleanTitle(_ text: String) -> String {
        var t = text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        // Drop prepositions left dangling once the date/duration were lifted out ("Lunch at", "Gym on").
        while let m = firstMatch(#"(?i)\s+(at|on|by|for|from|@|-|–)$"#, in: t) {
            t.removeSubrange(m.range(at: 0))
            t = t.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        }
        guard let first = t.first else { return "" }
        return first.uppercased() + t.dropFirst()
    }

    private static func firstMatch(_ pattern: String, in text: String) -> MatchRanges? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return MatchRanges(match: m, text: text)
    }

    /// String-index ranges for an NSRegularExpression match.
    private struct MatchRanges {
        var match: NSTextCheckingResult
        var text: String
        func range(at i: Int) -> Range<String.Index> {
            Range(match.range(at: i), in: text) ?? text.endIndex..<text.endIndex
        }
    }
}
