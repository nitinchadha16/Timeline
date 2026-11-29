import PencilKit
import SwiftUI

struct TaskEditorView: View {
    @Environment(TaskStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let original: TaskItem
    let isNew: Bool

    @State private var task: TaskItem
    @State private var scheduled: Bool
    @State private var hasTime: Bool
    @State private var day: Date
    @State private var time: Date
    @State private var showCustomDate = false
    @State private var newSubtask = ""
    @State private var confirmDelete = false
    @FocusState private var titleFocused: Bool

    // Handwriting input
    enum InputMode: Hashable { case type, scribble }
    @State private var inputMode: InputMode
    @State private var drawing = PKDrawing()
    @State private var drawingVersion = 0
    @State private var scribbleStatus: ScribbleStatus = .idle
    @State private var parsed: ScribbleParse?
    /// Cleaned first handwritten line, offered as the title.
    @State private var titleSuggestion: String?
    /// Every recognized line, one per line, for "Use as Notes".
    @State private var recognizedNotes = ""
    /// The task was saved with handwriting: show the canvas alone, without the input switch.
    private let hasSavedInk: Bool
    private let savedDrawing: PKDrawing
    @AppStorage(SettingsKey.handwritingEnabled) private var handwritingEnabled = true

    private let calendar = Calendar.current
    private static let durationPresets = [15, 30, 45, 60, 90, 120]

    init(original: TaskItem, isNew: Bool) {
        self.original = original
        self.isNew = isNew
        _task = State(initialValue: original)
        _scheduled = State(initialValue: original.start != nil)
        _hasTime = State(initialValue: !original.isAllDay)
        let start = original.start ?? Self.suggestedStart(on: .now)
        _day = State(initialValue: Calendar.current.startOfDay(for: start))
        _time = State(initialValue: original.isAllDay ? Self.suggestedStart(on: start) : start)
        let defaults = UserDefaults.standard
        // `bool(forKey:)` also accepts values stored as numbers/strings; `as? Bool` silently fails on those.
        func flag(_ key: String, default value: Bool) -> Bool {
            defaults.object(forKey: key) == nil ? value : defaults.bool(forKey: key)
        }
        let handwriting = flag(SettingsKey.handwritingEnabled, default: true)
        let savedInk = isNew ? nil : DrawingStore.load(original.id)
        let hasInk = !(savedInk?.strokes.isEmpty ?? true)
        hasSavedInk = hasInk
        savedDrawing = savedInk ?? PKDrawing()
        _drawing = State(initialValue: savedInk ?? PKDrawing())
        // Saved ink always shows. A new task starts on the canvas when handwriting is on in Settings.
        _inputMode = State(initialValue: hasInk || (handwriting && isNew) ? .scribble : .type)
    }

    /// Next quarter hour today (or 9:00 on another day).
    static func suggestedStart(on day: Date) -> Date {
        let cal = Calendar.current
        if cal.isDateInToday(day) {
            let now = Date.now
            let minute = cal.component(.minute, from: now)
            let rounded = cal.date(byAdding: .minute, value: 15 - minute % 15, to: now) ?? now
            return cal.date(bySetting: .second, value: 0, of: rounded) ?? rounded
        }
        return cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
    }

    private var startDate: Date {
        let t = calendar.dateComponents([.hour, .minute], from: time)
        return calendar.date(bySettingHour: t.hour ?? 9, minute: t.minute ?? 0, second: 0, of: day) ?? day
    }

    private var endDate: Date { startDate.addingTimeInterval(TimeInterval(task.durationMinutes * 60)) }

    private var canSave: Bool { !task.title.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        NavigationStack {
            // The canvas scrolls with the form. Strokes on the canvas draw; drags elsewhere scroll.
            ScrollView {
                VStack(spacing: 16) {
                    if isNew || hasSavedInk || handwritingEnabled {
                        VStack(spacing: 12) {
                            if !hasSavedInk { handwritingSwitch }
                            if inputMode == .scribble {
                                ScribblePad(drawing: $drawing, status: scribbleStatus) { drawingVersion += 1 }
                                    .padding(.top, hasSavedInk ? 8 : 0)
                                    .transition(.move(edge: .top).combined(with: .opacity))
                                if let titleSuggestion, titleSuggestion != task.title {
                                    titleSuggestionButton(titleSuggestion)
                                        .transition(.opacity)
                                }
                            }
                        }
                        .padding(.top, 4)
                    }
                    if inputMode == .scribble, let parsed, !parsed.isEmpty {
                        ScribbleSummary(parse: parsed, notesApplied: task.notes == recognizedNotes) {
                            withAnimation(.snappy) { task.notes = recognizedNotes }
                        }
                    }
                    titleSection
                    tagsSection
                    scheduleSection
                    if scheduled { reminderSection }
                    if scheduled { repeatSection }
                    subtasksSection
                    if !isNew { deleteButton }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 100)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.canvas)
            .navigationTitle(isNew ? "New \(kind.label)" : "Edit \(kind.label)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", systemImage: "checkmark") { save() }
                        .disabled(!canSave)
                }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
            .onAppear { if isNew && inputMode == .type { titleFocused = true } }
            .task(id: drawingVersion) { await recognizeInk() }
            .confirmationDialog("Delete this \(kind.label.lowercased())?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button(task.repeatRule.isRepeating ? "Delete All Occurrences" : "Delete", role: .destructive) {
                    store.delete(task.id)
                    dismiss()
                }
            }
        }
        .tint(Theme.violetSoft)
    }

    // MARK: Handwriting

    private var handwritingSwitch: some View {
        Toggle(isOn: Binding(get: { inputMode == .scribble }, set: { on in
            withAnimation(.snappy) { inputMode = on ? .scribble : .type }
            titleFocused = !on
        })) {
            Label(UIDevice.current.userInterfaceIdiom == .pad ? "Write with Apple Pencil" : "Handwrite",
                  systemImage: "applepencil.and.scribble")
                .font(Theme.body(15, 650))
                .foregroundStyle(Theme.textPrimary)
        }
        .tint(Theme.violet)
        .padding(.horizontal, 18).padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface1))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.hairline))
        .padding(.top, 8)
    }

    /// No Task/Meeting picker: unscheduled or date-only items are tasks, anything with a time is a meeting.
    private var kind: TaskKind { scheduled && hasTime ? .meeting : .task }

    private func titleSuggestionButton(_ suggestion: String) -> some View {
        Button {
            withAnimation(.snappy) { task.title = suggestion }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "text.badge.plus").foregroundStyle(Theme.violetSoft)
                Text("Use as title:").foregroundStyle(Theme.textSecondary)
                Text(suggestion).foregroundStyle(Theme.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(Theme.body(14, 650))
            .padding(.horizontal, 14).frame(height: 40)
            .background(Capsule().fill(Theme.surface2))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Use \(suggestion) as title")
    }

    /// Debounced: `.task(id:)` cancels the previous run whenever the ink changes again.
    /// Version 0 is saved ink being reopened: it only refreshes the title suggestion, never the form.
    private func recognizeInk() async {
        let isEdit = drawingVersion > 0
        guard isEdit || hasSavedInk else { return }
        guard !drawing.strokes.isEmpty else {
            scribbleStatus = .idle
            parsed = nil
            titleSuggestion = nil
            return
        }
        if isEdit {
            try? await Task.sleep(for: .milliseconds(650))
            guard !Task.isCancelled else { return }
            scribbleStatus = .recognizing
        }
        let lines = await HandwritingRecognizer.recognizeLines(drawing)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !Task.isCancelled else { return }
        guard let firstLine = lines.first else {
            if isEdit { scribbleStatus = .unreadable }
            titleSuggestion = nil
            return
        }
        recognizedNotes = lines.joined(separator: "\n")
        let suggestion = ScribbleParse.parse(firstLine).title
        withAnimation(.snappy) { titleSuggestion = suggestion.isEmpty ? nil : suggestion }
        guard isEdit else { return }
        let result = ScribbleParse.parse(lines.joined(separator: " "))
        parsed = result
        scribbleStatus = .recognized
        apply(result)
    }

    /// Fills the form from what was written. Only fields that were actually detected are touched.
    /// The title is left alone: the first line is offered as a suggestion instead.
    private func apply(_ p: ScribbleParse) {
        withAnimation(.snappy) {
            if p.isMeeting, p.category == nil { task.category = .meeting }
            if let c = p.category { task.category = c }
            if let pr = p.priority { task.priority = pr }
            if let d = p.duration { task.durationMinutes = d }
            if let d = p.day {
                scheduled = true
                day = d
                showCustomDate = false
                hasTime = p.time != nil
                if let t = p.time { time = t }
            }
        }
    }

    // MARK: Sections

    private var titleSection: some View {
        Card {
            TextField("", text: $task.title,
                      prompt: Text(kind == .meeting ? "Meeting title" : "What needs doing?")
                        .foregroundStyle(Theme.textTertiary),
                      axis: .vertical)
                .font(Theme.display(22, 650))
                .foregroundStyle(Theme.textPrimary)
                .focused($titleFocused)
            TextField("", text: $task.notes, prompt: Text("Notes").foregroundStyle(Theme.textTertiary),
                      axis: .vertical)
                .font(Theme.body(15))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1...5)
            if kind == .meeting {
                Divider().overlay(Theme.hairline)
                HStack {
                    Image(systemName: "mappin.and.ellipse").foregroundStyle(Theme.cyanSoft)
                    TextField("", text: $task.location,
                              prompt: Text("Location or link").foregroundStyle(Theme.textTertiary))
                        .font(Theme.body(15))
                        .foregroundStyle(Theme.textPrimary)
                }
            }
        }
    }

    private var tagsSection: some View {
        Card {
            SectionLabel("Category")
            FlowChips(items: TaskCategory.allCases, selection: $task.category,
                      title: \.label, color: { Theme.color(for: $0) })
            SectionLabel("Priority").padding(.top, 4)
            FlowChips(items: TaskPriority.allCases, selection: $task.priority,
                      title: \.label, color: { Theme.color(for: $0) })
        }
    }

    private var scheduleSection: some View {
        Card {
            HStack {
                Image(systemName: "calendar").foregroundStyle(Theme.violetSoft)
                Text("Schedule").font(Theme.display(17, 600)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Toggle("Schedule", isOn: $scheduled.animation(.snappy))
                    .labelsHidden()
                    .tint(Theme.violet)
            }
            if !scheduled {
                Text("No date — this task will stay in your Inbox.")
                    .font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
            } else {
                HStack {
                    SectionLabel("Day")
                    Spacer()
                    if hasTime {
                        Text("Finishes at \(endDate.formatted(date: .omitted, time: .shortened))")
                            .font(Theme.body(12, 700))
                            .foregroundStyle(Theme.violetSoft)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(Capsule().fill(Theme.violet.opacity(0.14)))
                    }
                }
                dayChips
                if showCustomDate {
                    DatePicker("Date", selection: Binding(get: { day },
                                                          set: { day = calendar.startOfDay(for: $0) }),
                               displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(Theme.violet)
                }

                Toggle(isOn: $hasTime.animation(.snappy)) {
                    HStack(spacing: 8) {
                        Image(systemName: "clock").foregroundStyle(Theme.cyanSoft)
                        Text("Set a time").font(Theme.body(15, 600)).foregroundStyle(Theme.textPrimary)
                    }
                }
                .tint(Theme.violet)
                if !hasTime {
                    Text("No time — this will show at the top of the day, under the filters.")
                        .font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
                }

                if hasTime {
                    HStack(alignment: .top, spacing: 16) {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionLabel("Start")
                            HStack(spacing: 4) {
                                stepButton("minus") { time = time.addingTimeInterval(-15 * 60) }
                                DatePicker("Start", selection: $time, displayedComponents: .hourAndMinute)
                                    .labelsHidden()
                                    .tint(Theme.violet)
                                stepButton("plus") { time = time.addingTimeInterval(15 * 60) }
                            }
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 8) {
                            SectionLabel("Duration")
                            Stepper(value: $task.durationMinutes, in: 5...720, step: 5) {
                                Text(DurationFormat.short(task.durationMinutes))
                                    .font(Theme.display(16, 600))
                                    .foregroundStyle(Theme.cyanSoft)
                                    .monospacedDigit()
                            }
                            .fixedSize()
                        }
                    }
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Self.durationPresets, id: \.self) { m in
                                let active = task.durationMinutes == m
                                Button(DurationFormat.short(m)) {
                                    withAnimation(.snappy) { task.durationMinutes = m }
                                }
                                .font(Theme.display(14, 600))
                                .foregroundStyle(active ? Theme.onViolet : Theme.textPrimary)
                                .padding(.horizontal, 14).padding(.vertical, 8)
                                .background(Capsule().fill(active ? Theme.violetSoft : Theme.surface2))
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
            }
        }
    }

    // MARK: Reminder

    private var reminderSection: some View {
        Card {
            Toggle(isOn: $task.reminderEnabled.animation(.snappy)) {
                HStack(spacing: 8) {
                    Image(systemName: task.reminderEnabled ? "bell.fill" : "bell.slash")
                        .foregroundStyle(Theme.violetSoft)
                    Text("Remind me").font(Theme.display(17, 600)).foregroundStyle(Theme.textPrimary)
                }
            }
            .tint(Theme.violet)
            Text(reminderSummary).font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
        }
    }

    private var reminderSummary: String {
        guard task.reminderEnabled else { return "No notification for this \(kind.label.lowercased())." }
        if !hasTime {
            let nine = calendar.date(bySettingHour: TaskReminders.allDayReminderHour, minute: 0, second: 0, of: day) ?? day
            return "Notification at \(nine.formatted(date: .omitted, time: .shortened)) on the day."
        }
        return "Notification at \(startDate.formatted(date: .omitted, time: .shortened))."
    }

    private var dayChips: some View {
        let today = calendar.startOfDay(for: .now)
        let options = (0..<4).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
        let isPreset = options.contains { calendar.isDate($0, inSameDayAs: day) }
        return HStack(spacing: 8) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, d in
                let active = calendar.isDate(d, inSameDayAs: day) && !showCustomDate
                Button {
                    withAnimation(.snappy) { day = d; showCustomDate = false }
                } label: {
                    VStack(spacing: 2) {
                        Text(i == 0 ? "TODAY" : i == 1 ? "TMRW" : d.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                            .font(Theme.body(9, 800))
                        Text(d.formatted(.dateTime.day())).font(Theme.display(18, 650))
                    }
                    .foregroundStyle(active ? Theme.onViolet : Theme.textPrimary)
                    .frame(maxWidth: .infinity).frame(height: 54)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(active ? Theme.violetSoft : Theme.surface2))
                }
                .buttonStyle(.plain)
            }
            Button {
                withAnimation(.snappy) { showCustomDate.toggle() }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "calendar.badge.clock").font(.system(size: 16))
                    Text(isPreset || showCustomDate ? "Custom" : day.formatted(.dateTime.month(.abbreviated).day()))
                        .font(Theme.body(10, 700))
                }
                .foregroundStyle(showCustomDate || !isPreset ? Theme.onViolet : Theme.textPrimary)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(showCustomDate || !isPreset ? Theme.violetSoft : Theme.surface2))
            }
            .buttonStyle(.plain)
        }
    }

    private func stepButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Theme.surface2))
        }
        .buttonStyle(.plain)
    }

    // MARK: Repeat

    private enum RepeatPreset: String, CaseIterable, Identifiable {
        case never = "Never", daily = "Daily", weekly = "Weekly", monthly = "Monthly", custom = "Custom"
        var id: String { rawValue }
    }

    private var repeatPreset: RepeatPreset {
        guard let unit = task.repeatRule.unit else { return .never }
        guard task.repeatRule.interval == 1 else { return .custom }
        switch unit {
        case .day: return .daily
        case .week: return .weekly
        case .month: return .monthly
        }
    }

    @State private var customRepeat = false

    private var repeatSection: some View {
        Card {
            HStack {
                Image(systemName: "repeat").foregroundStyle(Theme.violetSoft)
                Text("Repeat").font(Theme.display(17, 600)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(task.repeatRule.summary).font(Theme.body(13, 600)).foregroundStyle(Theme.textSecondary)
            }
            let current = customRepeat ? RepeatPreset.custom : repeatPreset
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(RepeatPreset.allCases) { p in
                        let active = current == p
                        Button(p.rawValue) { apply(p) }
                            .font(Theme.body(14, 650))
                            .foregroundStyle(active ? Theme.onViolet : Theme.textPrimary)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(active ? Theme.violetSoft : Theme.surface2))
                            .buttonStyle(.plain)
                    }
                }
            }
            .scrollIndicators(.hidden)

            if current == .custom {
                HStack(spacing: 12) {
                    Text("Every").font(Theme.body(15, 600)).foregroundStyle(Theme.textSecondary)
                    Stepper(value: Binding(get: { task.repeatRule.interval },
                                           set: { task.repeatRule.interval = $0 }), in: 1...99) {
                        Text("\(task.repeatRule.interval)")
                            .font(Theme.display(18, 650)).monospacedDigit()
                            .foregroundStyle(Theme.textPrimary)
                    }
                    .fixedSize()
                    Picker("Unit", selection: Binding(get: { task.repeatRule.unit ?? .day },
                                                      set: { task.repeatRule.unit = $0 })) {
                        ForEach(RepeatUnit.allCases, id: \.self) {
                            Text($0.label(plural: task.repeatRule.interval != 1).capitalized).tag($0)
                        }
                    }
                    .tint(Theme.cyanSoft)
                }
            }

            if task.repeatRule.unit == .day { weekdayPicker }

            if task.repeatRule.isRepeating {
                Toggle(isOn: Binding(
                    get: { task.repeatRule.endDate != nil },
                    set: { on in
                        withAnimation(.snappy) {
                            task.repeatRule.endDate = on
                                ? calendar.date(byAdding: .month, value: 1, to: day) : nil
                        }
                    })) {
                    Text("End repeat").font(Theme.body(15, 600)).foregroundStyle(Theme.textPrimary)
                }
                .tint(Theme.violet)
                if let end = task.repeatRule.endDate {
                    DatePicker("Ends on", selection: Binding(get: { end },
                                                             set: { task.repeatRule.endDate = $0 }),
                               in: day..., displayedComponents: .date)
                        .font(Theme.body(15, 600))
                        .foregroundStyle(Theme.textSecondary)
                        .tint(Theme.violet)
                }
            }
        }
    }

    /// Daily repeats: tap a day to skip it (e.g. no Sundays). At least one day stays on.
    private var weekdayPicker: some View {
        let first = calendar.firstWeekday
        let order = (0..<7).map { (first - 1 + $0) % 7 + 1 }
        let chosen = task.repeatRule.weekdays ?? Set(1...7)
        return VStack(alignment: .leading, spacing: 8) {
            Text("On these days").font(Theme.body(13, 650)).foregroundStyle(Theme.textSecondary)
            HStack(spacing: 6) {
                ForEach(order, id: \.self) { d in
                    let on = chosen.contains(d)
                    Button {
                        var days = chosen
                        if on { days.remove(d) } else { days.insert(d) }
                        guard !days.isEmpty else { return }
                        withAnimation(.snappy) { task.repeatRule.weekdays = days.count == 7 ? nil : days }
                    } label: {
                        Text(calendar.veryShortWeekdaySymbols[d - 1])
                            .font(Theme.body(14, 700))
                            .foregroundStyle(on ? Theme.onViolet : Theme.textSecondary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(Circle().fill(on ? Theme.violetSoft : Theme.surface2))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(calendar.weekdaySymbols[d - 1])
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }

    private func apply(_ preset: RepeatPreset) {
        withAnimation(.snappy) {
            customRepeat = preset == .custom
            switch preset {
            case .never: task.repeatRule = .never
            case .daily: task.repeatRule.unit = .day; task.repeatRule.interval = 1
            case .weekly: task.repeatRule.unit = .week; task.repeatRule.interval = 1; task.repeatRule.weekdays = nil
            case .monthly: task.repeatRule.unit = .month; task.repeatRule.interval = 1; task.repeatRule.weekdays = nil
            case .custom:
                if task.repeatRule.unit == nil { task.repeatRule.unit = .day }
                if task.repeatRule.interval < 2 { task.repeatRule.interval = 2 }
            }
        }
    }

    // MARK: Subtasks

    private var subtasksSection: some View {
        Card {
            HStack {
                Image(systemName: "checklist").foregroundStyle(Theme.emeraldSoft)
                Text("Checklist").font(Theme.display(17, 600)).foregroundStyle(Theme.textPrimary)
                Spacer()
                if !task.subtasks.isEmpty {
                    Text("\(task.subtasks.filter(\.isDone).count) / \(task.subtasks.count) complete")
                        .font(Theme.body(13, 700)).foregroundStyle(Theme.emeraldSoft)
                }
            }
            ForEach($task.subtasks) { $sub in
                HStack(spacing: 12) {
                    Button { withAnimation(.snappy) { sub.isDone.toggle() } } label: {
                        CheckSquare(isOn: sub.isDone)
                    }
                    .buttonStyle(.plain)
                    TextField("Subtask", text: $sub.title)
                        .font(Theme.body(15))
                        .foregroundStyle(sub.isDone ? Theme.textSecondary : Theme.textPrimary)
                        .strikethrough(sub.isDone)
                    Button {
                        withAnimation(.snappy) { task.subtasks.removeAll { $0.id == sub.id } }
                    } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.surface2.opacity(0.6)))
            }
            HStack(spacing: 10) {
                Image(systemName: "plus").foregroundStyle(Theme.textSecondary)
                TextField("", text: $newSubtask, prompt: Text("Add subtask").foregroundStyle(Theme.textTertiary))
                    .font(Theme.body(15))
                    .foregroundStyle(Theme.textPrimary)
                    .submitLabel(.next)
                    .onSubmit(addSubtask)
            }
            .padding(12)
        }
    }

    private func addSubtask() {
        let t = newSubtask.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        withAnimation(.snappy) { task.subtasks.append(Subtask(title: t)) }
        newSubtask = ""
    }

    private var deleteButton: some View {
        Button(role: .destructive) { confirmDelete = true } label: {
            Label("Delete \(kind.label)", systemImage: "trash")
                .font(Theme.body(15, 700))
                .foregroundStyle(Theme.roseSoft)
                .frame(maxWidth: .infinity).frame(height: 48)
                .background(Capsule().fill(Theme.rose.opacity(0.12)))
        }
        .buttonStyle(.plain)
    }

    // MARK: Save

    private var saveBar: some View {
        Button(action: save) {
            Label(saveTitle, systemImage: scheduled ? "calendar.badge.checkmark" : "tray.and.arrow.down")
                .font(Theme.body(16, 750))
                .foregroundStyle(canSave ? Theme.onViolet : Theme.textSecondary)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(Capsule().fill(canSave
                    ? AnyShapeStyle(LinearGradient(colors: [Theme.violetSoft, Color(dark: 0xA078FF, light: 0x7C3AED)],
                                                   startPoint: .leading, endPoint: .trailing))
                    : AnyShapeStyle(Theme.surface2)))
                .shadow(color: Theme.violet.opacity(canSave ? 0.4 : 0), radius: 16, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(!canSave)
        .padding(.horizontal, 20)
        .padding(.bottom, 8)
    }

    private var saveTitle: String {
        guard scheduled else { return isNew ? "Add to Inbox" : "Save to Inbox" }
        let when = calendar.isDateInToday(day) ? "Today" : day.formatted(.dateTime.month(.abbreviated).day())
        guard hasTime else { return "\(isNew ? "Add" : "Save") · \(when)" }
        return "\(isNew ? "Add" : "Save") · \(when), \(startDate.formatted(date: .omitted, time: .shortened))"
    }

    private func save() {
        guard canSave else { return }
        var result = task
        result.kind = kind
        result.title = result.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if scheduled {
            let wasUndated = original.start == nil
            result.start = hasTime ? startDate : day
            result.isAllDay = !hasTime
            if wasUndated { result.completedKeys = [] }
        } else {
            if original.start != nil { result.completedKeys = [] }
            result.start = nil
            result.isAllDay = false
            result.repeatRule = .never
        }
        if let end = result.repeatRule.endDate, let start = result.start, end < start {
            result.repeatRule.endDate = start
        }
        store.upsert(result)
        if drawing != savedDrawing {
            DrawingStore.save(drawing, for: result.id)
        }
        dismiss()
    }
}

// MARK: - Building blocks

/// "Smart Scribble" card: what the handwriting was read as, and which fields it filled.
private struct ScribbleSummary: View {
    var parse: ScribbleParse
    var notesApplied: Bool
    var onUseAsNotes: () -> Void

    var body: some View {
        Card {
            HStack(spacing: 8) {
                Image(systemName: "sparkles").foregroundStyle(Theme.violetSoft)
                Text("Read from your handwriting").font(Theme.display(15, 600)).foregroundStyle(Theme.textPrimary)
                Spacer()
                Label("Filled", systemImage: "checkmark.circle.fill")
                    .font(Theme.body(11, 800))
                    .foregroundStyle(Theme.emeraldSoft)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(Theme.emerald.opacity(0.14)))
            }
            Text("“\(parse.raw)”")
                .font(Theme.body(14).italic())
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(3)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    if parse.isMeeting { chip("person.2.fill", "Meeting", Theme.cyanSoft) }
                    if let day = parse.day { chip("calendar", whenText(day), Theme.violetSoft) }
                    if let d = parse.duration { chip("timer", DurationFormat.short(d), Theme.cyanSoft) }
                    if let p = parse.priority { chip("exclamationmark", p.label, Theme.color(for: p)) }
                    if let c = parse.category { chip(c.symbol, c.label, Theme.color(for: c)) }
                }
            }
            .scrollIndicators(.hidden)
            Button(action: onUseAsNotes) {
                Label(notesApplied ? "Added to Notes" : "Use as Notes",
                      systemImage: notesApplied ? "checkmark" : "note.text.badge.plus")
                    .font(Theme.body(14, 700))
                    .foregroundStyle(notesApplied ? Theme.emeraldSoft : Theme.violetSoft)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill((notesApplied ? Theme.emerald : Theme.violet).opacity(0.14)))
            }
            .buttonStyle(.plain)
            .disabled(notesApplied)
        }
    }

    private func whenText(_ day: Date) -> String {
        let cal = Calendar.current
        let date = cal.isDateInToday(day) ? "Today"
            : cal.isDateInTomorrow(day) ? "Tomorrow"
            : day.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        guard let time = parse.time else { return date }
        return "\(date), \(time.formatted(date: .omitted, time: .shortened))"
    }

    private func chip(_ symbol: String, _ text: String, _ color: Color) -> some View {
        Label(text, systemImage: symbol)
            .font(Theme.body(13, 650))
            .foregroundStyle(color)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(Capsule().fill(color.opacity(0.14)))
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface1))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
            .shadow(color: Theme.cardShadow, radius: 14, y: 6)
    }
}

private struct SectionLabel: View {
    var text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).font(Theme.body(11, 750)).tracking(0.8).foregroundStyle(Theme.textSecondary)
    }
}

private struct FlowChips<Item: Hashable>: View {
    var items: [Item]
    @Binding var selection: Item
    var title: KeyPath<Item, String>
    var color: (Item) -> Color

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(items, id: \.self) { item in
                    let active = item == selection
                    let c = color(item)
                    Button {
                        withAnimation(.snappy) { selection = item }
                    } label: {
                        HStack(spacing: 6) {
                            Circle().fill(c).frame(width: 6, height: 6)
                            Text(item[keyPath: title])
                        }
                        .font(Theme.body(13, 650))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 12).padding(.vertical, 7)
                        .background(Capsule().fill(active ? c.opacity(0.18) : Theme.surface2))
                        .overlay(Capsule().strokeBorder(active ? c : .clear, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}
