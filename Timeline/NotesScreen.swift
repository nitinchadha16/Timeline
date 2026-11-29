import PencilKit
import SwiftUI

// MARK: - Notes list

struct NotesScreen: View {
    @Environment(NoteStore.self) private var notes
    var onSettings: (() -> Void)?
    /// Set from outside (the iPad toolbar's New Note) to open a new note here.
    var newNoteRequest: Binding<Bool> = .constant(false)

    @State private var open: NoteRoute?
    @State private var confirmDelete: Note?
    @State private var renaming: Note?
    @State private var renameText = ""

    private let columns = [GridItem(.adaptive(minimum: 160, maximum: 260), spacing: 14)]

    var body: some View {
        let all = notes.sorted
        let pinned = all.filter(\.pinned)
        let others = all.filter { !$0.pinned }

        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                if all.isEmpty {
                    empty
                } else {
                    if !pinned.isEmpty { section("Pinned", systemImage: "pin.fill", pinned) }
                    if !others.isEmpty { section(pinned.isEmpty ? "All notes" : "Others", systemImage: nil, others) }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
        }
        .scrollIndicators(.hidden)
        #if DEBUG
        .onAppear {
            // Screenshot hook: `-uiNewNote 1` opens a new note; `-uiNoteLarge 1` maximized.
            if UserDefaults.standard.bool(forKey: "uiDemoNote"), open == nil {
                var note = Note(title: "Release flow")
                let a = BoardShape(kind: .rounded, center: CGPoint(x: 180, y: 90), size: CGSize(width: 150, height: 64), label: "Start")
                let b = BoardShape(kind: .diamond, center: CGPoint(x: 180, y: 230), size: CGSize(width: 150, height: 100), ink: ScribbleInk.amber.rawValue, label: "Tests pass?")
                let c = BoardShape(kind: .rectangle, center: CGPoint(x: 400, y: 230), size: CGSize(width: 140, height: 70), ink: ScribbleInk.emerald.rawValue, label: "Ship it")
                note.pages[0].shapes = [a, b, c]
                note.pages[0].connectors = [BoardConnector(from: a.id, to: b.id), BoardConnector(from: b.id, to: c.id)]
                note.pages[0].texts = [BoardText(text: "Refined handwriting looks like this", origin: CGPoint(x: 40, y: 320), fontSize: 26)]
                notes.save(Note(id: note.id))
                notes.save(note)
                open = NoteRoute(id: note.id)
            }
            if UserDefaults.standard.bool(forKey: "uiNewNote"), open == nil {
                newNote()
            }
        }
        #endif
        .sheet(item: $open) { route in
            NoteEditorView(noteID: route.id)
                .modifier(NoteSheetSize())
                .presentationCornerRadius(32)
                .presentationBackground(Theme.canvas)
                .interactiveDismissDisabled(false)
        }
        .onAppear(perform: takeNewNoteRequest)
        .onChange(of: newNoteRequest.wrappedValue) { takeNewNoteRequest() }
        .alert("Rename Note", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Title", text: $renameText)
                .textInputAutocapitalization(.sentences)
            Button("Save") {
                if var n = renaming.flatMap({ notes.note(id: $0.id) }) {
                    n.title = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                    notes.save(n)
                }
                renaming = nil
            }
            Button("Cancel", role: .cancel) { renaming = nil }
        }
        .confirmationDialog("Delete “\(confirmDelete?.displayTitle ?? "")”?",
                            isPresented: Binding(get: { confirmDelete != nil }, set: { if !$0 { confirmDelete = nil } }),
                            titleVisibility: .visible) {
            Button("Delete Note", role: .destructive) {
                if let n = confirmDelete { notes.delete(n.id) }
            }
        }
    }

    private var header: some View {
        HStack {
            Image(systemName: "doc.text.fill").foregroundStyle(Theme.violetSoft)
            Text("Notes").font(Theme.display(24, 650)).foregroundStyle(Theme.textPrimary)
            Spacer()
            Button(action: newNote) {
                Label("New Note", systemImage: "square.and.pencil")
                    .font(Theme.body(13, 700))
                    .foregroundStyle(Theme.onViolet)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(Theme.violetSoft))
            }
            .buttonStyle(.plain)
            if let onSettings {
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surface2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
        }
        .padding(.top, 8)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "pencil.and.scribble").font(.system(size: 40)).foregroundStyle(Theme.violetSoft)
            Text("No notes yet").font(Theme.display(18, 600)).foregroundStyle(Theme.textPrimary)
            Text("Write, type, sketch or draw a flowchart.")
                .font(Theme.body(14)).foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            Button("New Note", action: newNote)
                .buttonStyle(.borderedProminent).tint(Theme.violet)
                .font(Theme.body(15, 700))
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }

    private func section(_ title: String, systemImage: String?, _ items: [Note]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title.uppercased()).tracking(0.8)
            }
            .font(Theme.body(11, 800))
            .foregroundStyle(Theme.textSecondary)
            LazyVGrid(columns: columns, spacing: 14) {
                ForEach(items) { note in
                    NoteCard(note: note)
                        .onTapGesture { openNote(note.id) }
                        .contextMenu {
                            Button(note.pinned ? "Unpin" : "Pin to Top",
                                   systemImage: note.pinned ? "pin.slash" : "pin") { notes.togglePin(note.id) }
                            Button("Rename", systemImage: "pencil") {
                                renameText = note.title
                                renaming = note
                            }
                            Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = note }
                        }
                }
            }
        }
    }

    private func takeNewNoteRequest() {
        guard newNoteRequest.wrappedValue else { return }
        newNoteRequest.wrappedValue = false
        newNote()
    }

    /// The editor saves it once something is written.
    private func newNote() {
        openNote(UUID())
    }

    private func openNote(_ id: UUID) {
        open = NoteRoute(id: id)
    }
}

struct NoteRoute: Identifiable { var id: UUID }

/// iPhone: a half-height sheet that can be dragged up. iPad: a sheet 60% of the screen tall
/// (iPad's standard sheet is capped lower). The maximise button goes full screen on both.
private struct NoteSheetSize: ViewModifier {
    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            content.presentationSizing(PadNoteSizing())
        } else {
            content
                .presentationDetents([.medium, .large])
                .presentationBackgroundInteraction(.enabled(upThrough: .medium))
        }
    }
}

private struct PadNoteSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        let screen = (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen.bounds.size
            ?? CGSize(width: 1032, height: 1376)
        return ProposedViewSize(width: min(screen.width * 0.75, 900), height: screen.height * 0.6)
    }
}

private struct NoteCard: View {
    var note: Note

    /// The first page's drawing, or the typed text when the note has no canvas content.
    @ViewBuilder private var preview: some View {
        let page = note.pages.first(where: { !$0.isEmpty })
        let text = note.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if page == nil, !text.isEmpty {
            Text(text)
                .font(Theme.body(11))
                .foregroundStyle(Theme.textSecondary)
                .lineSpacing(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(10)
        } else {
            PageThumbnail(page: page ?? NotePage())
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            preview
                .frame(height: 130)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.surface2))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if note.pinned {
                        Image(systemName: "pin.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(6)
                            .background(Circle().fill(Theme.violet))
                            .padding(6)
                    }
                }
            Text(note.displayTitle).font(Theme.body(15, 700)).foregroundStyle(Theme.textPrimary).lineLimit(1)
            HStack(spacing: 6) {
                Text(note.updatedAt.formatted(.relative(presentation: .named)))
                if note.pages.count > 1 { Text("· \(note.pages.count) pages") }
            }
            .font(Theme.body(12, 600))
            .foregroundStyle(Theme.textSecondary)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface1))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.cardShadow, radius: 12, y: 4)
        .contentShape(RoundedRectangle(cornerRadius: 20))
    }
}

// MARK: - Note editor (half sheet, maximizable)

struct NoteEditorView: View {
    @Environment(NoteStore.self) private var notes
    @Environment(TaskStore.self) private var taskStore
    @Environment(\.dismiss) private var dismiss
    let noteID: UUID

    @AppStorage(SettingsKey.refineHandwriting) private var refineEnabled = true
    /// Handwriting turns into neat text by itself after a pause (the wand in the canvas toolbar).
    @AppStorage(SettingsKey.autoRefine) private var autoRefine = false
    @AppStorage(SettingsKey.noteKeyboard) private var keyboardByDefault = UIDevice.current.userInterfaceIdiom == .phone
    /// Strokes on the page when it was last refined (or opened). Auto-refine only reads the
    /// strokes written after these.
    @State private var refinedStrokeCount = 0
    /// Typing with the keyboard instead of writing on the canvas.
    @State private var typing = false
    /// The canvas fills the whole screen.
    @State private var fullScreen = false
    @State private var note = Note()
    @State private var loaded = false
    @State private var pageIndex = 0
    @State private var drawing = PKDrawing()
    @State private var mode: BoardMode = .draw
    @State private var selection: BoardSelection?
    @State private var tools = ScribbleToolState()
    @State private var clearToken = 0
    @State private var undoToken = 0
    @State private var inkVersion = 0
    @State private var titleSuggestion: String?
    @State private var working: String?
    /// Undo for this page, newest last: ink strokes, refines and lasso edits in the order made.
    @State private var undoStack: [UndoEntry] = []
    /// The drawing as of the last recorded step, so a new stroke can be undone back to it.
    @State private var lastDrawing = PKDrawing()
    @State private var lasso: LassoSelection?
    /// "Add to Inbox" from a lasso selection: the title read from its handwriting.
    @State private var lassoTaskTitle = ""
    @State private var showLassoTask = false
    /// One eraser stroke: refined text it rubs out is undone together with the ink it erases.
    @State private var eraseSession = false
    @State private var erasePushed = false
    @State private var mergeEraseInk = false
    /// The page at the top of the page scroll.
    @State private var visiblePage: UUID?
    @State private var notice: String?
    @State private var widthPopover: ScribbleTool?
    @State private var confirmClear = false
    @State private var showLineSpacing = false
    /// iPhone: touches move and zoom the page until drawing is turned on in the toolbar.
    @State private var drawingEnabled = UIDevice.current.userInterfaceIdiom != .phone
    @FocusState private var titleFocused: Bool
    @FocusState private var textFocused: Bool

    private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    var body: some View {
        // Full screen shows the same editor in a cover; the sheet behind stays empty so there is
        // only ever one live canvas.
        Group {
            if fullScreen { Theme.canvas } else { editor }
        }
        .fullScreenCover(isPresented: $fullScreen) { editor }
        .onAppear(perform: load)
        .onDisappear(perform: close)
        .task(id: inkVersion) { await suggestTitle() }
        .task(id: inkVersion) { await autoRefineAfterPause() }
        .task(id: note) {
            // Debounced autosave: dragging a shape changes the note many times a second.
            guard loaded else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            persist()
        }
    }

    private var editor: some View {
        VStack(spacing: 10) {
            header
            if let titleSuggestion, titleSuggestion != note.title {
                suggestionChip(titleSuggestion)
            }
            if typing {
                keyboardEditor
            } else {
                board
                toolbar
                if !note.text.isEmpty { typedNotes }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
        .background(Theme.canvas)
        .alert("Add to Inbox", isPresented: $showLassoTask) {
            TextField("Title", text: $lassoTaskTitle)
            Button("Add") { addLassoTask() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A new Inbox task, titled with the selected writing. You can edit the title first.")
        }
        .confirmationDialog("Clear this page?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Clear Page", role: .destructive) {
                pushLayerUndo()
                setDrawing(PKDrawing())
                lasso = nil
                note.pages[pageIndex].shapes = []
                note.pages[pageIndex].connectors = []
                note.pages[pageIndex].texts = []
                selection = nil
                refinedStrokeCount = 0
            }
        }
        .onChange(of: note.text) { _, text in
            guard typing else { return }
            let first = text.split(whereSeparator: \.isNewline).first
                .map { String($0.prefix(60)).trimmingCharacters(in: .whitespaces) } ?? ""
            titleSuggestion = first.isEmpty ? nil : first
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 8) {
            TextField("", text: $note.title, prompt: Text("Title").foregroundStyle(Theme.textTertiary))
                .font(Theme.display(20, 650))
                .foregroundStyle(Theme.textPrimary)
                .focused($titleFocused)
                .submitLabel(.done)
                .onSubmit { titleFocused = false }
                .frame(minWidth: 80, minHeight: 34)
                .layoutPriority(1)
            if let working {
                HStack(spacing: 4) {
                    ProgressView().controlSize(.mini)
                    Text(working)
                }
                .font(Theme.body(11, 700)).foregroundStyle(Theme.violetSoft)
            }
            keyboardSwitch
            if isPad {
                iconButton(note.pinned ? "pin.fill" : "pin", note.pinned ? "Unpin" : "Pin to top",
                           tint: note.pinned ? Theme.violet : nil) { note.pinned.toggle() }
            }
            Menu {
                if !isPad {
                    Button(note.pinned ? "Unpin" : "Pin to Top", systemImage: note.pinned ? "pin.slash" : "pin") {
                        note.pinned.toggle()
                    }
                }
                Button("Rename", systemImage: "pencil") { titleFocused = true }
                Divider()
                if !typing {
                    Button("Convert Handwriting to Notes", systemImage: "text.viewfinder") { Task { await convertToText() } }
                    if refineEnabled {
                        Button("Refine Handwriting Now", systemImage: "wand.and.stars") { Task { await refine() } }
                    }
                    Divider()
                    Button("Add Page", systemImage: "doc.badge.plus", action: addPage)
                    if note.pages.count > 1 {
                        Button("Delete This Page", systemImage: "doc.badge.minus", role: .destructive, action: deletePage)
                    }
                    Button("Clear Page", systemImage: "trash", role: .destructive) { confirmClear = true }
                } else {
                    Button("Copy Text", systemImage: "doc.on.doc") { UIPasteboard.general.string = note.text }
                        .disabled(note.text.isEmpty)
                }
            } label: {
                iconLabel("ellipsis", tint: nil)
            }
            .accessibilityLabel("More")
            if !typing {
                iconButton(fullScreen ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right",
                           fullScreen ? "Exit full screen" : "Full screen", tint: nil) {
                    commitDrawing()
                    fullScreen.toggle()
                }
            }
            iconButton("checkmark", "Done", tint: Theme.violet, action: finish)
        }
    }

    /// Keyboard on: type the note. Off: write on the canvas. The choice is remembered.
    private var keyboardSwitch: some View {
        Toggle(isOn: Binding(get: { typing }, set: { on in
            commitDrawing()
            withAnimation(.snappy) { typing = on }
            keyboardByDefault = on
            if on { fullScreen = false; textFocused = true }
        })) {
            Image(systemName: "keyboard")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(typing ? Theme.violetSoft : Theme.textSecondary)
        }
        .toggleStyle(.switch)
        .tint(Theme.violet)
        .fixedSize()
        .accessibilityLabel("Type with keyboard")
    }

    private var keyboardEditor: some View {
        TextEditor(text: $note.text)
            .font(Theme.body(16))
            .foregroundStyle(Theme.textPrimary)
            .scrollContentBackground(.hidden)
            .focused($textFocused)
            .padding(12)
            .overlay(alignment: .topLeading) {
                if note.text.isEmpty {
                    Text("Start typing…")
                        .font(Theme.body(16))
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 17).padding(.vertical, 20)
                        .allowsHitTesting(false)
                }
            }
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface1))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))
    }

    private func finish() {
        if fullScreen {
            fullScreen = false
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { dismiss() }
        } else {
            dismiss()
        }
    }

    private func suggestionChip(_ suggestion: String) -> some View {
        Button {
            withAnimation(.snappy) { note.title = suggestion }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "text.badge.plus").foregroundStyle(Theme.violetSoft)
                Text("Use as title:").foregroundStyle(Theme.textSecondary)
                Text(suggestion).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(Theme.body(13, 650))
            .padding(.horizontal, 12).frame(height: 34)
            .background(Capsule().fill(Theme.surface2))
        }
        .buttonStyle(.plain)
    }

    // MARK: Board

    private var board: some View {
        // Pages are stacked and scroll vertically as one long sheet. Each page keeps its own
        // canvas; the one written or tapped on is the page being edited (`pageIndex`).
        GeometryReader { geo in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(note.pages.enumerated()), id: \.element.id) { i, page in
                        pageView(i, height: geo.size.height)
                            .id(page.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.automatic)
            .scrollPosition(id: $visiblePage, anchor: .top)
        }
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface1))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))
            .overlay(alignment: .bottom) { pageBar.padding(8) }
            .overlay(alignment: .top) {
                if let notice {
                    Label(notice, systemImage: "exclamationmark.circle")
                        .font(Theme.body(12, 700))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .background(Capsule().fill(Theme.surface2))
                        .padding(8)
                        .transition(.opacity)
                } else if case .refine = undoStack.last?.step {
                    Button {
                        undo()
                    } label: {
                        Label("Undo refine", systemImage: "arrow.uturn.backward")
                            .font(Theme.body(12, 700))
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(Capsule().fill(Theme.surface2))
                    }
                    .buttonStyle(.plain)
                    .padding(8)
                }
            }
            .frame(maxHeight: .infinity)
    }

    private func pageView(_ i: Int, height: CGFloat) -> some View {
        NoteBoard(page: pageBinding(i), drawing: drawingBinding(i), selection: $selection, mode: mode, tools: tools,
                  clearToken: clearToken, undoToken: undoToken,
                  onInkChange: inkChanged,
                  lasso: $lasso,
                  onLassoMove: moveLasso,
                  onActivate: { activate(i) },
                  onEraserTouch: { point in
                      if point != nil { activate(i) }
                      eraserTouched(point)
                  },
                  zoomable: !isPad,
                  navigating: !drawingEnabled)
            .frame(height: height)
            .overlay(alignment: .bottom) {
                if i < note.pages.count - 1 {
                    Rectangle()
                        .fill(Theme.textTertiary.opacity(0.35))
                        .frame(height: 1)
                        .mask(HStack(spacing: 6) { ForEach(0..<120, id: \.self) { _ in Rectangle().frame(width: 6) } })
                        .accessibilityHidden(true)
                }
            }
    }

    private func pageBinding(_ i: Int) -> Binding<NotePage> {
        Binding(get: { note.pages.indices.contains(i) ? note.pages[i] : NotePage() },
                set: { if note.pages.indices.contains(i) { note.pages[i] = $0 } })
    }

    /// The page being edited uses the live `drawing`; a stroke on another page makes that page
    /// the one being edited first, so the stroke is recorded (and undoable) there.
    private func drawingBinding(_ i: Int) -> Binding<PKDrawing> {
        if i == pageIndex { return $drawing }
        return Binding(get: { note.pages.indices.contains(i) ? note.pages[i].pkDrawing : PKDrawing() },
                       set: { new in
                           activate(i)
                           drawing = new
                       })
    }

    /// Makes page `i` the one being edited (its ink becomes the live drawing).
    private func activate(_ i: Int) {
        guard i != pageIndex, note.pages.indices.contains(i) else { return }
        commitDrawing()
        pageIndex = i
        setDrawing(note.pages[i].pkDrawing)
        refinedStrokeCount = drawing.strokes.count
        lasso = nil
        selection = nil
    }

    private var visibleIndex: Int {
        visiblePage.flatMap { id in note.pages.firstIndex { $0.id == id } } ?? pageIndex
    }

    private var pageBar: some View {
        HStack(spacing: 4) {
            iconButton("chevron.up", "Previous page", tint: nil, size: 28) { goToPage(visibleIndex - 1) }
                .disabled(visibleIndex == 0)
            Text("\(visibleIndex + 1) / \(note.pages.count)")
                .font(Theme.body(12, 700)).monospacedDigit()
                .foregroundStyle(Theme.textSecondary)
                .frame(minWidth: 38)
            iconButton("chevron.down", "Next page", tint: nil, size: 28) { goToPage(visibleIndex + 1) }
                .disabled(visibleIndex >= note.pages.count - 1)
            iconButton("plus", "Add page", tint: nil, size: 28, action: addPage)
        }
        .padding(.horizontal, 6).padding(.vertical, 3)
        .background(Capsule().fill(Theme.surface2.opacity(0.95)))
        .overlay(Capsule().strokeBorder(Theme.hairline))
    }

    // MARK: Toolbar

    private var toolbar: some View {
        VStack(spacing: 8) {
            if isPad {
                toolRow
            } else {
                // Eleven tools don't fit a small iPhone: the row scrolls sideways there.
                ScrollView(.horizontal) { toolRow }
                    .scrollIndicators(.hidden)
                    .scrollBounceBehavior(.basedOnSize)
            }
            secondaryRow
                .frame(minHeight: 36)
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Theme.surface2))
    }

    private var toolRow: some View {
        HStack(spacing: isPad ? 4 : 2) {
            // Drawing off: fingers scroll through the pages (and pinch to zoom on iPhone).
            toolButton(drawingEnabled ? "pencil.tip" : "hand.draw",
                       drawingEnabled ? "Drawing on" : "Drawing off: drag to scroll pages",
                       active: drawingEnabled) {
                withAnimation(.snappy) { drawingEnabled.toggle() }
            }
            divider
            ForEach([ScribbleTool.pen, .marker, .eraser], id: \.self) { t in
                toolButton(t.symbol, t.label, active: drawingEnabled && mode == .draw && tools.tool == t) { selectInk(t) }
                    .popover(item: Binding(get: { widthPopover == t ? t : nil }, set: { widthPopover = $0 })) { tool in
                        WidthPicker(tool: tool, state: tools).presentationCompactAdaptation(.popover)
                    }
            }
            divider
            toolButton("square.on.circle", "Shapes", active: drawingEnabled && mode == .shapes) { setMode(.shapes) }
            toolButton("arrow.triangle.branch", "Connectors", active: drawingEnabled && mode == .connect) { setMode(.connect) }
            // With a selection, tapping the lasso again offers an Inbox task from its writing.
            toolButton("lasso", lasso != nil ? "Add selection to Inbox" : "Lasso select",
                       active: drawingEnabled && mode == .lasso) {
                if drawingEnabled, mode == .lasso, lasso != nil {
                    Task { await prepareLassoTask() }
                } else {
                    setMode(.lasso)
                }
            }
            Spacer(minLength: 0)
            toolButton("line.3.horizontal", "Line spacing", active: showLineSpacing) { showLineSpacing = true }
                .popover(isPresented: $showLineSpacing) {
                    LineSpacingPicker().presentationCompactAdaptation(.popover)
                }
            if refineEnabled {
                toolButton("wand.and.stars", autoRefine ? "Refine handwriting: on" : "Refine handwriting: off",
                           active: autoRefine, action: toggleAutoRefine)
            }
            toolButton("arrow.uturn.backward", "Undo", active: false, action: undo)
                .disabled(undoStack.isEmpty)
        }
    }

    @ViewBuilder private var secondaryRow: some View {
        if !drawingEnabled {
            HStack {
                Image(systemName: "hand.draw").foregroundStyle(Theme.violetSoft)
                Text(isPad ? "Drag to scroll through pages. Tap a tool to draw."
                           : "Drag to scroll pages, pinch to zoom. Tap a tool to draw.")
                    .font(Theme.body(12, 600)).foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 6)
        } else {
            modeRow
        }
    }

    @ViewBuilder private var modeRow: some View {
        switch mode {
        case .draw:
            colorRow { ink in tools.ink = ink }
        case .connect:
            HStack {
                Image(systemName: "hand.draw").foregroundStyle(Theme.violetSoft)
                Text("Drag from one shape to another to connect them.")
                    .font(Theme.body(12, 600)).foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 6)
        case .shapes:
            if let selection { inspector(for: selection) } else { shapePalette }
        case .lasso:
            if lasso != nil {
                HStack(spacing: 6) {
                    colorRow(compact: true) { ink in recolorLasso(ink) }
                    Button(action: highlightLasso) {
                        Image(systemName: "highlighter")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(tools.markerInk.swatch)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.surface1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Highlight selection")
                    Button { Task { await prepareLassoTask() } } label: {
                        Image(systemName: "tray.and.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Theme.violetSoft)
                            .frame(width: 30, height: 30)
                            .background(Circle().fill(Theme.surface1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add selection to Inbox")
                    deleteButton(deleteLasso)
                    Button("Done") { withAnimation(.snappy) { lasso = nil } }
                        .font(Theme.body(13, 700))
                        .foregroundStyle(Theme.violetSoft)
                }
            } else {
                HStack {
                    Image(systemName: "lasso").foregroundStyle(Theme.violetSoft)
                    Text("Draw a loop around ink or text to move, recolor or highlight it. Tap the lasso again to add the writing to Inbox.")
                        .font(Theme.body(12, 600)).foregroundStyle(Theme.textSecondary)
                        .lineLimit(2)
                    Spacer()
                }
                .padding(.horizontal, 6)
            }
        }
    }

    private var shapePalette: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 6) {
                ForEach(ShapeKind.allCases) { kind in
                    Button { addShape(kind) } label: {
                        Label(kind.label, systemImage: kind.symbol)
                            .font(Theme.body(12, 700))
                            .foregroundStyle(Theme.textPrimary)
                            .padding(.horizontal, 10).frame(height: 32)
                            .background(Capsule().fill(Theme.surface1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private func inspector(for selection: BoardSelection) -> some View {
        switch selection {
        case .shape(let id):
            if let i = note.pages[pageIndex].shapes.firstIndex(where: { $0.id == id }) {
                let shape = $note.pages[pageIndex].shapes[i]
                VStack(spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "arrow.up.left.and.arrow.down.right").foregroundStyle(Theme.textSecondary)
                        Slider(value: Binding(get: { shape.wrappedValue.size.width },
                                              set: { w in
                                                  let ratio = shape.wrappedValue.size.height / max(shape.wrappedValue.size.width, 1)
                                                  shape.wrappedValue.size = CGSize(width: w, height: w * ratio)
                                              }), in: 40...420)
                            .tint(Theme.violet)
                        deleteButton { removeShape(id) }
                        doneButton
                    }
                    HStack(spacing: 8) {
                        TextField("Label", text: shape.label)
                            .font(Theme.body(13, 600))
                            .padding(.horizontal, 10).frame(height: 30)
                            .background(Capsule().fill(Theme.surface1))
                        colorRow(compact: true) { ink in shape.wrappedValue.ink = ink.rawValue }
                    }
                }
            }
        case .text(let id):
            if let i = note.pages[pageIndex].texts.firstIndex(where: { $0.id == id }) {
                let text = $note.pages[pageIndex].texts[i]
                HStack(spacing: 8) {
                    Image(systemName: "textformat.size").foregroundStyle(Theme.textSecondary)
                    Slider(value: text.fontSize, in: 12...72).tint(Theme.violet)
                    deleteButton { note.pages[pageIndex].texts.removeAll { $0.id == id }; self.selection = nil }
                    doneButton
                }
            }
        case .connector(let id):
            HStack {
                Text("Connector").font(Theme.body(13, 700)).foregroundStyle(Theme.textSecondary)
                Spacer()
                deleteButton { note.pages[pageIndex].connectors.removeAll { $0.id == id }; self.selection = nil }
                doneButton
            }
        }
    }

    private func colorRow(compact: Bool = false, _ pick: @escaping (ScribbleInk) -> Void) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: compact ? 2 : 4) {
                ForEach(ScribbleInk.allCases) { c in
                    Button {
                        pick(c)
                        if !compact, tools.tool == .eraser { tools.tool = tools.lastInkTool }
                    } label: {
                        Circle().fill(c.swatch)
                            .frame(width: compact ? 16 : 20, height: compact ? 16 : 20)
                            .padding(3)
                            .overlay(Circle().strokeBorder(!compact && tools.ink == c ? Theme.violet : .clear, lineWidth: 2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(c) color")
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    private var divider: some View {
        Rectangle().fill(Theme.hairline).frame(width: 1, height: 22).padding(.horizontal, 3)
    }

    private var doneButton: some View {
        Button("Done") { selection = nil }
            .font(Theme.body(13, 700))
            .foregroundStyle(Theme.violetSoft)
    }

    private func deleteButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "trash").foregroundStyle(Theme.rose)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Delete")
    }

    private func toolButton(_ symbol: String, _ label: String, active: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(active ? .white : Theme.textSecondary)
                .frame(width: isPad ? 36 : 30, height: isPad ? 36 : 30)
                .background(Circle().fill(active ? Theme.violet : .clear))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func iconButton(_ symbol: String, _ label: String, tint: Color?, size: CGFloat = 34,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) { iconLabel(symbol, tint: tint, size: size) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }

    private func iconLabel(_ symbol: String, tint: Color?, size: CGFloat = 34) -> some View {
        Image(systemName: symbol)
            .font(.system(size: size > 30 ? 14 : 12, weight: .bold))
            .foregroundStyle(tint == nil ? Theme.textSecondary : .white)
            .frame(width: size, height: size)
            .background(Circle().fill(tint ?? Theme.surface2))
    }

    // MARK: Typed notes

    private var typedNotes: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label("Notes", systemImage: "text.alignleft")
                    .font(Theme.body(12, 800)).foregroundStyle(Theme.textSecondary)
                Spacer()
                Button("Copy") { UIPasteboard.general.string = note.text }
                    .font(Theme.body(12, 700)).foregroundStyle(Theme.violetSoft)
            }
            TextEditor(text: $note.text)
                .font(Theme.body(14))
                .scrollContentBackground(.hidden)
                .frame(height: fullScreen ? 140 : 90)
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.surface1))
    }

    // MARK: Actions

    private func selectInk(_ t: ScribbleTool) {
        if !drawingEnabled {
            withAnimation(.snappy) { drawingEnabled = true }
        } else if mode == .draw, tools.tool == t, t != .eraser {
            widthPopover = t
            return
        }
        setMode(.draw)
        tools.tool = t
        if t != .eraser { tools.lastInkTool = t }
    }

    private func setMode(_ m: BoardMode) {
        withAnimation(.snappy) {
            drawingEnabled = true
            mode = m
            if m != .shapes { selection = nil }
            if m != .lasso { lasso = nil }
        }
    }

    private func addShape(_ kind: ShapeKind) {
        let size = note.pages[pageIndex].canvasSize
        let count = CGFloat(note.pages[pageIndex].shapes.count % 6)
        let shapeSize = kind == .ellipse || kind == .diamond ? CGSize(width: 130, height: 90) : CGSize(width: 140, height: 80)
        let shape = BoardShape(kind: kind,
                               center: CGPoint(x: size.width / 2 + count * 14, y: min(size.height / 2, 180) + count * 14),
                               size: shapeSize, ink: tools.ink == .ink ? ScribbleInk.violet.rawValue : tools.ink.rawValue)
        note.pages[pageIndex].shapes.append(shape)
        selection = .shape(shape.id)
    }

    private func removeShape(_ id: UUID) {
        note.pages[pageIndex].shapes.removeAll { $0.id == id }
        note.pages[pageIndex].connectors.removeAll { $0.from == id || $0.to == id }
        selection = nil
    }

    private func addPage() {
        commitDrawing()
        note.pages.append(NotePage(canvasSize: note.pages[pageIndex].canvasSize))
        goToPage(note.pages.count - 1)
    }

    private func deletePage() {
        guard note.pages.count > 1 else { return }
        let removed = note.pages[pageIndex].id
        undoStack.removeAll { $0.page == removed }
        note.pages.remove(at: pageIndex)
        pageIndex = min(pageIndex, note.pages.count - 1)
        setDrawing(note.pages[pageIndex].pkDrawing)
        refinedStrokeCount = drawing.strokes.count
        lasso = nil
        selection = nil
        visiblePage = note.pages[pageIndex].id
    }

    /// Scrolls to a page and makes it the one being edited.
    private func goToPage(_ index: Int) {
        guard note.pages.indices.contains(index) else { return }
        activate(index)
        withAnimation(.snappy) { visiblePage = note.pages[index].id }
    }

    private func commitDrawing() {
        guard note.pages.indices.contains(pageIndex) else { return }
        if note.pages[pageIndex].pkDrawing != drawing { note.pages[pageIndex].pkDrawing = drawing }
    }

    // MARK: Persistence

    private func load() {
        guard !loaded else { return }
        note = notes.note(id: noteID) ?? Note(id: noteID)
        setDrawing(note.pages.first?.pkDrawing ?? PKDrawing())
        visiblePage = note.pages.first?.id
        // Ink already on the page stays handwriting; auto-refine only turns new writing into text.
        refinedStrokeCount = drawing.strokes.count
        let hasCanvas = note.pages.contains { !$0.isEmpty }
        let hasText = !note.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        typing = hasCanvas ? false : hasText ? true : keyboardByDefault
        loaded = true
        if note.isEmpty { titleFocused = false }
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "uiNoteLarge"), !typing { fullScreen = true }
        // `-uiRefineDemo 1`: writes three lines of ink, then runs Refine after a moment.
        if UserDefaults.standard.bool(forKey: "uiRefineDemo") {
            typing = false
            drawing = DebugInk.lines(["Call the design team", "Book flights to Delhi", "Review sprint notes",
                                      "Pick up groceries", "Send the invoice", "Plan the offsite agenda"],
                                     origin: CGPoint(x: 40, y: 30), size: 30, spacing: 44)
            note.pages[0].pkDrawing = drawing
            lastDrawing = drawing
            Task {
                try? await Task.sleep(for: .seconds(3))
                await refine()
            }
        }
        #endif
    }

    private func persist() {
        notes.save(note)
    }

    private func close() {
        commitDrawing()
        if note.isEmpty {
            notes.delete(note.id)
        } else {
            notes.save(note)
        }
    }

    // MARK: Handwriting

    /// First line of the first page, offered as the title.
    private func suggestTitle() async {
        guard inkVersion > 0 else { return }
        try? await Task.sleep(for: .milliseconds(700))
        guard !Task.isCancelled else { return }
        commitDrawing()
        let source = pageIndex == 0 ? drawing : note.pages[0].pkDrawing
        let lines = await HandwritingRecognizer.recognizeLines(source)
        guard !Task.isCancelled else { return }
        let first = lines.first.map { ScribbleParse.parse($0).title } ?? ""
        withAnimation(.snappy) { titleSuggestion = first.isEmpty ? nil : first }
    }

    /// Every page's handwriting (plus refined text and shape labels) into the editable notes text.
    private func convertToText() async {
        commitDrawing()
        working = "Reading"
        defer { working = nil }
        var parts: [String] = []
        for (i, page) in note.pages.enumerated() {
            var lines = await HandwritingRecognizer.recognizeLineBoxes(page.pkDrawing).map { ($0.rect.minY, $0.text) }
            lines += page.texts.map { ($0.origin.y, $0.text) }
            lines += page.shapes.filter { !$0.label.isEmpty }.map { ($0.frame.minY, $0.label) }
            let text = lines.sorted { $0.0 < $1.0 }.map(\.1).joined(separator: "\n")
            if !text.isEmpty { parts.append(note.pages.count > 1 ? "Page \(i + 1)\n\(text)" : text) }
        }
        let result = parts.joined(separator: "\n\n")
        withAnimation(.snappy) {
            note.text = result.isEmpty ? note.text : result
        }
    }

    /// Wand in the canvas toolbar: while on, writing turns into neat text after a short pause.
    private func toggleAutoRefine() {
        autoRefine.toggle()
        refinedStrokeCount = drawing.strokes.count
        showNotice(autoRefine ? "Refine on: handwriting becomes text when you pause." : "Refine off")
    }

    private func autoRefineAfterPause() async {
        guard autoRefine, refineEnabled, !typing, working == nil else { return }
        if drawing.strokes.count < refinedStrokeCount { refinedStrokeCount = drawing.strokes.count }
        let fresh = drawing.strokes.dropFirst(refinedStrokeCount)
        guard fresh.contains(where: { $0.ink.inkType != .marker }) else { return }
        // Long enough that a word in progress isn't cut off mid-line.
        try? await Task.sleep(for: .milliseconds(1500))
        guard !Task.isCancelled, autoRefine, !typing, mode == .draw else { return }
        await refine(from: refinedStrokeCount, auto: true)
    }

    /// Replaces each handwritten line on this page with neat text in the same place and color.
    /// Ink that is not part of a recognised line (drawings, arrows, scribbles) and highlighter
    /// strokes stay as they are. `from` skips the strokes before it (auto-refine reads only new
    /// writing); `auto` stays quiet when nothing could be read.
    private func refine(from first: Int = 0, auto: Bool = false) async {
        commitDrawing()
        working = "Refining"
        defer { working = nil }
        let page = pageIndex
        let source = drawing
        let first = min(first, source.strokes.count)
        // Indices of the pen strokes to read; everything else is kept as ink.
        let candidates = source.strokes.indices.filter { $0 >= first && source.strokes[$0].ink.inkType != .marker }
        let boxes = await HandwritingRecognizer.recognizeLineBoxes(PKDrawing(strokes: candidates.map { source.strokes[$0] }))
            .filter { !$0.text.trimmingCharacters(in: .whitespaces).isEmpty }
        // The page changed while reading (another page, or ink erased): leave it alone.
        guard page == pageIndex, drawing.strokes.count >= source.strokes.count else { return }
        // Strokes written while reading are kept as they are (auto-refine picks them up next).
        let writtenSince = Array(drawing.strokes.dropFirst(source.strokes.count))
        if auto { refinedStrokeCount = drawing.strokes.count }
        guard !boxes.isEmpty else {
            if !auto {
                showNotice(candidates.isEmpty ? "Write something on this page first."
                           : "Couldn’t read handwriting on this page. Try writing a little larger.")
            }
            return
        }

        // Each stroke goes to the line it overlaps most (its dots, crossbars and tails often
        // fall outside the reader's box). Strokes clear of every line stay as ink.
        var perLine = Array(repeating: [PKStroke](), count: boxes.count)
        var converted = Set<Int>()
        for index in candidates {
            let stroke = source.strokes[index]
            let b = stroke.renderBounds
            var best: (index: Int, score: CGFloat)?
            for (i, box) in boxes.enumerated() {
                let band = box.rect.insetBy(dx: -box.rect.height * 0.6, dy: -box.rect.height * 0.45)
                guard band.intersects(b) else { continue }
                let overlapY = min(band.maxY, b.maxY) - max(band.minY, b.minY)
                let score = overlapY / max(b.height, 1)
                if score > (best?.score ?? 0.4) { best = (i, score) }
            }
            // Strokes much bigger than the line (a box drawn around it, an arrow) are not text.
            if let best, b.height < boxes[best.index].rect.height * 2.2 {
                perLine[best.index].append(stroke)
                converted.insert(index)
            }
        }
        let remaining = source.strokes.indices.filter { !converted.contains($0) }.map { source.strokes[$0] }

        let sizes = Self.consistentSizes(boxes.map { min(64, max(14, $0.rect.height * 0.72)) },
                                         existing: note.pages[page].texts.map(\.fontSize))
        var texts: [BoardText] = []
        for (i, box) in boxes.enumerated() where !perLine[i].isEmpty {
            let size = sizes[i]
            let ink = perLine[i].max { $0.renderBounds.width < $1.renderBounds.width }?.ink.color ?? .label
            let inkBounds = perLine[i].reduce(CGRect.null) { $0.union($1.renderBounds) }
            texts.append(BoardText(text: box.text,
                                   origin: CGPoint(x: inkBounds.minX, y: box.rect.midY - size * 0.75),
                                   fontSize: size,
                                   ink: Self.nearestInk(to: ink).rawValue))
        }
        guard !texts.isEmpty else {
            if !auto { showNotice("Couldn’t match the handwriting on this page. Nothing was changed.") }
            return
        }
        let refined = PKDrawing(strokes: remaining + writtenSince)
        push(.refine(ink: drawing, texts: Set(texts.map(\.id))))
        lasso = nil
        setDrawing(refined)
        note.pages[page].pkDrawing = refined
        refinedStrokeCount = refined.strokes.count
        withAnimation(.easeOut(duration: 0.25)) {
            note.pages[page].texts += texts
        }
    }

    /// Writing sizes within 5 pt of each other, or of text already on the page, share one size,
    /// so lines refined at different times still read evenly.
    static func consistentSizes(_ sizes: [CGFloat], existing: [CGFloat], tolerance: CGFloat = 5) -> [CGFloat] {
        guard !sizes.isEmpty else { return [] }
        var anchors = existing
        let median = sizes.sorted()[sizes.count / 2]
        var result = sizes
        // Lines closest to the typical size go first, so a group settles on its middle size.
        for i in sizes.indices.sorted(by: { abs(sizes[$0] - median) < abs(sizes[$1] - median) }) {
            if let nearest = anchors.min(by: { abs($0 - sizes[i]) < abs($1 - sizes[i]) }),
               abs(nearest - sizes[i]) <= tolerance {
                result[i] = nearest
            } else {
                anchors.append(sizes[i])
            }
        }
        return result
    }

    private func showNotice(_ text: String) {
        withAnimation(.snappy) { notice = text }
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.snappy) { if notice == text { notice = nil } }
        }
    }

    // MARK: Undo

    private enum EditorUndo {
        /// The ink before a stroke was written or erased.
        case ink(PKDrawing)
        /// The handwriting before a refine, and the text it became.
        case refine(ink: PKDrawing, texts: Set<UUID>)
        /// The page before a lasso edit or Clear Page.
        case layer(ink: PKDrawing, shapes: [BoardShape], texts: [BoardText], connectors: [BoardConnector])
    }

    /// A step and the page it happened on (pages scroll together, so undo can cross pages).
    private struct UndoEntry {
        var page: UUID
        var step: EditorUndo
    }

    private func push(_ step: EditorUndo) {
        guard note.pages.indices.contains(pageIndex) else { return }
        undoStack.append(UndoEntry(page: note.pages[pageIndex].id, step: step))
        if undoStack.count > 80 { undoStack.removeFirst(undoStack.count - 80) }
    }

    private func pushLayerUndo() {
        let page = note.pages[pageIndex]
        push(.layer(ink: drawing, shapes: page.shapes, texts: page.texts, connectors: page.connectors))
    }

    /// Sets the page's ink from the editor (not from the pen), so it isn't recorded as a stroke.
    private func setDrawing(_ d: PKDrawing) {
        drawing = d
        lastDrawing = d
    }

    /// The pen or eraser changed the ink.
    private func inkChanged() {
        if drawing != lastDrawing {
            // An eraser stroke that also rubbed out text already saved the page (ink included)
            // for undo, so the two come back with one Undo.
            let erasedWithText = mergeEraseInk && drawing.strokes.count <= lastDrawing.strokes.count
            mergeEraseInk = false
            if !erasedWithText { push(.ink(lastDrawing)) }
            lastDrawing = drawing
            lasso = nil
        }
        inkVersion += 1
    }

    /// Steps back once: a stroke, a refine (the handwriting comes back) or a lasso edit.
    private func undo() {
        guard let entry = undoStack.popLast(),
              let index = note.pages.firstIndex(where: { $0.id == entry.page }) else { return }
        if index != pageIndex {
            activate(index)
            withAnimation(.snappy) { visiblePage = entry.page }
        }
        let step = entry.step
        lasso = nil
        selection = nil
        switch step {
        case .ink(let ink):
            setDrawing(ink)
            refinedStrokeCount = min(refinedStrokeCount, drawing.strokes.count)
        case .refine(let ink, let texts):
            setDrawing(ink)
            withAnimation(.easeOut(duration: 0.2)) {
                note.pages[pageIndex].texts.removeAll { texts.contains($0.id) }
            }
            // The restored handwriting is not refined again by itself.
            refinedStrokeCount = drawing.strokes.count
        case .layer(let ink, let shapes, let texts, let connectors):
            setDrawing(ink)
            note.pages[pageIndex].shapes = shapes
            note.pages[pageIndex].texts = texts
            note.pages[pageIndex].connectors = connectors
            refinedStrokeCount = min(refinedStrokeCount, drawing.strokes.count)
        }
        commitDrawing()
    }

    // MARK: Eraser on text

    /// The eraser rubs out refined (typed-looking) text it touches, not just ink.
    private func eraserTouched(_ point: CGPoint?) {
        guard let point else {
            eraseSession = false
            erasePushed = false
            return
        }
        if !eraseSession {
            eraseSession = true
            erasePushed = false
            mergeEraseInk = false
        }
        guard note.pages.indices.contains(pageIndex) else { return }
        let radius = max(6, tools.width(for: .pen))
        let hits = Set(note.pages[pageIndex].texts
            .filter { BoardGeometry.frame(of: $0).insetBy(dx: -radius, dy: -radius / 2).contains(point) }
            .map(\.id))
        guard !hits.isEmpty else { return }
        if !erasePushed {
            pushLayerUndo()
            erasePushed = true
            mergeEraseInk = true
        }
        withAnimation(.easeOut(duration: 0.15)) {
            note.pages[pageIndex].texts.removeAll { hits.contains($0.id) }
        }
        if case .text(let id) = selection, hits.contains(id) { selection = nil }
    }

    // MARK: Lasso

    private func moveLasso(_ d: CGSize) {
        guard var sel = lasso else { return }
        pushLayerUndo()
        var ink = drawing
        let shift = CGAffineTransform(translationX: d.width, y: d.height)
        for i in sel.strokes where ink.strokes.indices.contains(i) {
            ink.strokes[i].transform = ink.strokes[i].transform.concatenating(shift)
        }
        setDrawing(ink)
        for i in note.pages[pageIndex].texts.indices where sel.texts.contains(note.pages[pageIndex].texts[i].id) {
            note.pages[pageIndex].texts[i].origin.x += d.width
            note.pages[pageIndex].texts[i].origin.y += d.height
        }
        for i in note.pages[pageIndex].shapes.indices where sel.shapes.contains(note.pages[pageIndex].shapes[i].id) {
            note.pages[pageIndex].shapes[i].center.x += d.width
            note.pages[pageIndex].shapes[i].center.y += d.height
        }
        sel.outline = sel.outline.map { CGPoint(x: $0.x + d.width, y: $0.y + d.height) }
        lasso = sel
        commitDrawing()
    }

    /// Reads the selected handwriting (plus refined text and shape labels in the loop), top to
    /// bottom, and offers it as the title of a new Inbox task.
    private func prepareLassoTask() async {
        guard let sel = lasso, note.pages.indices.contains(pageIndex) else { return }
        working = "Reading"
        defer { working = nil }
        let ink = sel.strokes.filter { drawing.strokes.indices.contains($0) }
            .map { drawing.strokes[$0] }
            .filter { $0.ink.inkType != .marker }
        var lines: [(y: CGFloat, text: String)] = []
        if !ink.isEmpty {
            lines += await HandwritingRecognizer.recognizeLineBoxes(PKDrawing(strokes: ink)).map { ($0.rect.minY, $0.text) }
        }
        let page = note.pages[pageIndex]
        lines += page.texts.filter { sel.texts.contains($0.id) }.map { ($0.origin.y, $0.text) }
        lines += page.shapes.filter { sel.shapes.contains($0.id) && !$0.label.isEmpty }.map { ($0.frame.minY, $0.label) }
        let title = lines.sorted { $0.y < $1.y }.map(\.text)
            .joined(separator: " ")
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else {
            showNotice("Couldn’t read any writing in the selection.")
            return
        }
        lassoTaskTitle = title
        showLassoTask = true
    }

    private func addLassoTask() {
        let title = lassoTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }
        taskStore.quickAdd(title: title)
        showNotice("Added to Inbox: \(title)")
    }

    private func recolorLasso(_ color: ScribbleInk) {
        guard let sel = lasso else { return }
        pushLayerUndo()
        var ink = drawing
        for i in sel.strokes where ink.strokes.indices.contains(i) {
            let old = ink.strokes[i].ink
            ink.strokes[i].ink = PKInk(old.inkType, color: color.uiColor.withAlphaComponent(old.color.cgColor.alpha))
        }
        setDrawing(ink)
        for i in note.pages[pageIndex].texts.indices where sel.texts.contains(note.pages[pageIndex].texts[i].id) {
            note.pages[pageIndex].texts[i].ink = color.rawValue
        }
        for i in note.pages[pageIndex].shapes.indices where sel.shapes.contains(note.pages[pageIndex].shapes[i].id) {
            note.pages[pageIndex].shapes[i].ink = color.rawValue
        }
        commitDrawing()
    }

    /// Lays a highlighter band (the highlighter's color and opacity) behind each selected line.
    private func highlightLasso() {
        guard var sel = lasso else { return }
        var bands = note.pages[pageIndex].texts.filter { sel.texts.contains($0.id) }.map { BoardGeometry.frame(of: $0) }
        let inkBounds = sel.strokes.filter { drawing.strokes.indices.contains($0) }
            .map { drawing.strokes[$0] }
            .filter { $0.ink.inkType != .marker }
            .map(\.renderBounds)
        bands += Self.lines(inkBounds)
        guard !bands.isEmpty else { return }
        pushLayerUndo()
        let color = tools.markerInk.uiColor.withAlphaComponent(min(max(tools.markerOpacity, 0.05), 1))
        var ink = drawing
        for band in bands {
            sel.strokes.append(ink.strokes.count)
            ink.strokes.append(Self.highlightStroke(across: band, color: color))
        }
        setDrawing(ink)
        lasso = sel
        commitDrawing()
    }

    private func deleteLasso() {
        guard let sel = lasso else { return }
        pushLayerUndo()
        let drop = Set(sel.strokes)
        setDrawing(PKDrawing(strokes: drawing.strokes.indices.filter { !drop.contains($0) }.map { drawing.strokes[$0] }))
        refinedStrokeCount = min(refinedStrokeCount, drawing.strokes.count)
        note.pages[pageIndex].texts.removeAll { sel.texts.contains($0.id) }
        note.pages[pageIndex].shapes.removeAll { sel.shapes.contains($0.id) }
        note.pages[pageIndex].connectors.removeAll { sel.shapes.contains($0.from) || sel.shapes.contains($0.to) }
        lasso = nil
        commitDrawing()
    }

    /// Groups stroke boxes into written lines (boxes that overlap vertically by half).
    private static func lines(_ boxes: [CGRect]) -> [CGRect] {
        var lines: [CGRect] = []
        for b in boxes.sorted(by: { $0.midY < $1.midY }) {
            if let i = lines.firstIndex(where: { l in
                min(l.maxY, b.maxY) - max(l.minY, b.minY) >= 0.5 * min(l.height, b.height)
            }) {
                lines[i] = lines[i].union(b)
            } else {
                lines.append(b)
            }
        }
        return lines
    }

    private static func highlightStroke(across r: CGRect, color: UIColor) -> PKStroke {
        let h = max(10, r.height * 0.9)
        let start = r.minX - 4, width = r.width + 8
        let n = max(2, Int(width / 4))
        let points = (0...n).map { k in
            PKStrokePoint(location: CGPoint(x: start + width * CGFloat(k) / CGFloat(n), y: r.midY),
                          timeOffset: Double(k) * 0.004, size: CGSize(width: h, height: h),
                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
        }
        return PKStroke(ink: PKInk(.marker, color: color),
                        path: PKStrokePath(controlPoints: points, creationDate: .now))
    }

    private static func nearestInk(to color: UIColor) -> ScribbleInk {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UITraitCollection(userInterfaceStyle: .light).performAsCurrent {
            color.getRed(&r, green: &g, blue: &b, alpha: &a)
        }
        return ScribbleInk.allCases.min { x, y in
            func d(_ ink: ScribbleInk) -> CGFloat {
                var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
                ink.uiColor.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
                return pow(r - r2, 2) + pow(g - g2, 2) + pow(b - b2, 2)
            }
            return d(x) < d(y)
        } ?? .ink
    }
}

#if DEBUG
/// Turns text into pen strokes (glyph outlines) so handwriting features can be exercised without
/// a person drawing.
enum DebugInk {
    static func lines(_ lines: [String], origin: CGPoint, size: CGFloat = 34, spacing: CGFloat = 70) -> PKDrawing {
        let font = CTFontCreateWithName("Noteworthy-Light" as CFString, size, nil)
        let ink = PKInk(.pen, color: .label)
        var strokes: [PKStroke] = []
        for (i, text) in lines.enumerated() {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font]))
            let baseline = origin.y + CGFloat(i) * spacing + size
            for run in (CTLineGetGlyphRuns(line) as! [CTRun]) {
                let count = CTRunGetGlyphCount(run)
                var glyphs = [CGGlyph](repeating: 0, count: count)
                var positions = [CGPoint](repeating: .zero, count: count)
                CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
                CTRunGetPositions(run, CFRange(location: 0, length: count), &positions)
                for (g, p) in zip(glyphs, positions) {
                    guard let path = CTFontCreatePathForGlyph(font, g, nil) else { continue }
                    var t = CGAffineTransform(translationX: origin.x + p.x, y: baseline).scaledBy(x: 1, y: -1)
                    guard let placed = path.copy(using: &t) else { continue }
                    for poly in polylines(placed) where poly.count > 1 {
                        let points = poly.enumerated().map { j, pt in
                            PKStrokePoint(location: pt, timeOffset: Double(j) * 0.01, size: CGSize(width: 2.5, height: 2.5),
                                          opacity: 1, force: 1, azimuth: 0, altitude: .pi / 2)
                        }
                        strokes.append(PKStroke(ink: ink, path: PKStrokePath(controlPoints: points, creationDate: .now)))
                    }
                }
            }
        }
        return PKDrawing(strokes: strokes)
    }

    private static func polylines(_ path: CGPath) -> [[CGPoint]] {
        var result: [[CGPoint]] = []
        var current: [CGPoint] = []
        var last = CGPoint.zero
        path.applyWithBlock { el in
            let e = el.pointee
            switch e.type {
            case .moveToPoint:
                if current.count > 1 { result.append(current) }
                current = [e.points[0]]; last = e.points[0]
            case .addLineToPoint:
                current.append(e.points[0]); last = e.points[0]
            case .addQuadCurveToPoint:
                let c = e.points[0], end = e.points[1]
                for k in 1...6 {
                    let t = CGFloat(k) / 6, u = 1 - t
                    current.append(CGPoint(x: u * u * last.x + 2 * u * t * c.x + t * t * end.x,
                                           y: u * u * last.y + 2 * u * t * c.y + t * t * end.y))
                }
                last = end
            case .addCurveToPoint:
                let c1 = e.points[0], c2 = e.points[1], end = e.points[2]
                for k in 1...8 {
                    let t = CGFloat(k) / 8, u = 1 - t
                    let x = u * u * u * last.x + 3 * u * u * t * c1.x + 3 * u * t * t * c2.x + t * t * t * end.x
                    let y = u * u * u * last.y + 3 * u * u * t * c1.y + 3 * u * t * t * c2.y + t * t * t * end.y
                    current.append(CGPoint(x: x, y: y))
                }
                last = end
            case .closeSubpath:
                if let first = current.first { current.append(first) }
            @unknown default: break
            }
        }
        if current.count > 1 { result.append(current) }
        return result
    }
}
#endif
