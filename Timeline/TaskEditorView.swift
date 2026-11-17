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
            ScrollView {
                VStack(spacing: 16) {
                    kindPicker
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
            .navigationTitle(isNew ? "New \(task.kind.label)" : "Edit \(task.kind.label)")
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
            .onAppear { if isNew { titleFocused = true } }
            .confirmationDialog("Delete this \(task.kind.label.lowercased())?", isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button(task.repeatRule.isRepeating ? "Delete All Occurrences" : "Delete", role: .destructive) {
                    store.delete(task.id)
                    dismiss()
                }
            }
        }
        .tint(Theme.violetSoft)
    }

    // MARK: Sections

    private var kindPicker: some View {
        Picker("Type", selection: Binding(get: { task.kind }, set: { kind in
            withAnimation(.snappy) {
                task.kind = kind
                if kind == .meeting {
                    scheduled = true
                    if task.category != .meeting { task.category = .meeting }
                }
            }
        })) {
            ForEach(TaskKind.allCases, id: \.self) { Label($0.label, systemImage: $0.symbol).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.top, 8)
    }

    private var titleSection: some View {
        Card {
            TextField("", text: $task.title,
                      prompt: Text(task.kind == .meeting ? "Meeting title" : "What needs doing?")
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
            if task.kind == .meeting {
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
                if task.kind == .task {
                    Toggle("Schedule", isOn: $scheduled.animation(.snappy))
                        .labelsHidden()
                        .tint(Theme.violet)
                }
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
                                .foregroundStyle(active ? Color(hex: 0x23005C) : Theme.textPrimary)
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
        guard task.reminderEnabled else { return "No notification for this \(task.kind.label.lowercased())." }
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
                    .foregroundStyle(active ? Color(hex: 0x23005C) : Theme.textPrimary)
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
                .foregroundStyle(showCustomDate || !isPreset ? Color(hex: 0x23005C) : Theme.textPrimary)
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
                            .foregroundStyle(active ? Color(hex: 0x23005C) : Theme.textPrimary)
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

    private func apply(_ preset: RepeatPreset) {
        withAnimation(.snappy) {
            customRepeat = preset == .custom
            switch preset {
            case .never: task.repeatRule = .never
            case .daily: task.repeatRule.unit = .day; task.repeatRule.interval = 1
            case .weekly: task.repeatRule.unit = .week; task.repeatRule.interval = 1
            case .monthly: task.repeatRule.unit = .month; task.repeatRule.interval = 1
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
            Label("Delete \(task.kind.label)", systemImage: "trash")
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
                .foregroundStyle(canSave ? Color(hex: 0x23005C) : Theme.textSecondary)
                .frame(maxWidth: .infinity).frame(height: 54)
                .background(Capsule().fill(canSave
                    ? AnyShapeStyle(LinearGradient(colors: [Theme.violetSoft, Color(hex: 0xA078FF)],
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
        dismiss()
    }
}

// MARK: - Building blocks

private struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface1))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.hairline))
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
