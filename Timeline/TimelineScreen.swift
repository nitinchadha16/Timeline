import SwiftUI

struct TimelineScreen: View {
    @Environment(TaskStore.self) private var store
    @Binding var selectedDay: Date
    @Binding var filter: TaskCategory?
    var onEdit: (TaskItem) -> Void
    /// Shows a gear in the header (iPhone). The iPad workspace has Settings in its sidebar.
    var onSettings: (() -> Void)? = nil
    /// Opens the Teams calendar scanner; nil hides the button (turned off in Settings).
    var onScan: (() -> Void)? = nil

    @State private var showMonthPicker = false

    private let calendar = Calendar.current

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let all = store.occurrences(on: selectedDay)
            let shown = filter.map { f in all.filter { $0.task.category == f } } ?? all
            let anytime = shown.filter(\.isAllDay)
            let timed = shown.filter { !$0.isAllDay }

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    dayHeader(all)
                    DateStrip(selectedDay: $selectedDay)
                    filterChips(all)
                    if !anytime.isEmpty {
                        AnytimeSection(occurrences: anytime, now: now, onEdit: onEdit)
                    }
                    if shown.isEmpty {
                        emptyState
                    } else {
                        if !timed.isEmpty {
                            TimelineList(occurrences: timed,
                                         day: selectedDay,
                                         now: now,
                                         showNow: calendar.isDate(selectedDay, inSameDayAs: now),
                                         onEdit: onEdit)
                        }
                        PaceCard(done: all.filter(\.isCompleted).count, total: all.count)
                            .padding(.horizontal, 20)
                    }
                }
                .padding(.bottom, 24)
                .frame(maxWidth: 860)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.sync() }
            .scrollIndicators(.hidden)
        }
        .sheet(isPresented: $showMonthPicker) {
            MonthPickerSheet(selectedDay: $selectedDay)
                .presentationDetents([.medium])
                .presentationBackground(Theme.surface1)
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack {
            Circle().fill(Theme.cyanSoft).frame(width: 10, height: 10)
                .shadow(color: Theme.cyanSoft, radius: 6)
            Text("Timeline").font(Theme.display(24, 650)).foregroundStyle(Theme.textPrimary)
            Spacer()
            if !calendar.isDateInToday(selectedDay) {
                Button("Today") {
                    withAnimation(.snappy) { selectedDay = calendar.startOfDay(for: .now) }
                }
                .font(Theme.body(13, 650))
                .foregroundStyle(Theme.cyanSoft)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Capsule().fill(Theme.surface2))
            }
            Button { showMonthPicker = true } label: {
                Label("Month", systemImage: "calendar")
                    .font(Theme.body(13, 650))
                    .foregroundStyle(Theme.violetSoft)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Capsule().fill(Theme.surface2))
            }
            if let onScan {
                Button(action: onScan) {
                    Image(systemName: "calendar.badge.plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.violetSoft)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surface2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Scan Teams calendar")
            }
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
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private func dayHeader(_ all: [Occurrence]) -> some View {
        let minutes = all.filter { !$0.isAllDay }.reduce(0) { $0 + $1.task.durationMinutes }
        let hours = Double(minutes) / 60
        return VStack(alignment: .leading, spacing: 4) {
            Text(selectedDay.formatted(.dateTime.weekday(.wide).month(.abbreviated).day()))
                .font(Theme.display(20, 600))
                .foregroundStyle(Theme.textPrimary)
            HStack(spacing: 6) {
                Text("\(all.count) item\(all.count == 1 ? "" : "s")").foregroundStyle(Theme.emeraldSoft)
                Text("•").foregroundStyle(Theme.textTertiary)
                Text("\(hours.formatted(.number.precision(.fractionLength(0...1))))h scheduled")
                    .foregroundStyle(Theme.textSecondary)
            }
            .font(Theme.body(12, 700))
        }
        .padding(.horizontal, 20)
    }

    private func filterChips(_ all: [Occurrence]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(nil, "All", all.count, Theme.violetSoft)
                ForEach(TaskCategory.allCases) { c in
                    let n = all.filter { $0.task.category == c }.count
                    if n > 0 { chip(c, c.label, n, Theme.color(for: c)) }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ value: TaskCategory?, _ title: String, _ count: Int, _ color: Color) -> some View {
        let active = filter == value
        return Button {
            withAnimation(.snappy) { filter = value }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
                Text("\(count)").foregroundStyle(Theme.textSecondary)
            }
            .font(Theme.body(13, 650))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Capsule().fill(active ? color.opacity(0.15) : Theme.surface1))
            .overlay(Capsule().strokeBorder(active ? color : Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 30))
                .foregroundStyle(Theme.violetSoft)
            Text("Nothing scheduled").font(Theme.display(18, 600)).foregroundStyle(Theme.textPrimary)
            Text("Tap + to add a task or meeting for this day.")
                .font(Theme.body(14)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 60)
    }
}

// MARK: - Anytime (date, no time)

/// Tasks scheduled for the day without a time. Shown right under the category filters.
private struct AnytimeSection: View {
    @Environment(TaskStore.self) private var store
    var occurrences: [Occurrence]
    var now: Date
    var onEdit: (TaskItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sun.max").font(.system(size: 12, weight: .bold))
                Text("ANYTIME").tracking(0.8)
                Text("\(occurrences.count)").foregroundStyle(Theme.textTertiary)
            }
            .font(Theme.body(11, 750))
            .foregroundStyle(Theme.textSecondary)

            ForEach(occurrences) { o in
                TaskCard(occurrence: o, status: o.status(at: now), now: now)
                    .contentShape(RoundedRectangle(cornerRadius: 22))
                    .onTapGesture { onEdit(o.task) }
                    .contextMenu {
                        Button("Edit", systemImage: "pencil") { onEdit(o.task) }
                        Button(o.isCompleted ? "Mark Not Done" : "Mark Done", systemImage: "checkmark.circle") {
                            store.toggle(o.task.id, on: o.start)
                        }
                        Button("Move to Inbox", systemImage: "tray") { store.moveToInbox(o.task.id) }
                        Divider()
                        Button(o.task.repeatRule.isRepeating ? "Delete Series" : "Delete",
                               systemImage: "trash", role: .destructive) {
                            store.delete(o.task.id)
                        }
                    }
            }
        }
        .padding(.horizontal, 20)
    }
}

// MARK: - Date strip

struct DateStrip: View {
    @Environment(TaskStore.self) private var store
    @Binding var selectedDay: Date
    @State private var scrolledID: Date?

    private let calendar = Calendar.current

    private var days: [Date] {
        let today = calendar.startOfDay(for: .now)
        let anchor = calendar.startOfDay(for: selectedDay)
        let base = min(today, anchor)
        let start = calendar.date(byAdding: .day, value: -30, to: base)!
        let span = (calendar.dateComponents([.day], from: base, to: max(today, anchor)).day ?? 0) + 120
        return (0..<span).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 10) {
                ForEach(days, id: \.self) { day in
                    cell(day)
                        .id(day)
                        .onTapGesture {
                            withAnimation(.snappy) { selectedDay = day }
                        }
                }
            }
            .scrollTargetLayout()
            .padding(.horizontal, 20)
            .padding(.vertical, 6)
        }
        .scrollIndicators(.hidden)
        .scrollPosition(id: $scrolledID, anchor: .center)
        .onAppear { scrolledID = calendar.startOfDay(for: selectedDay) }
        .onChange(of: selectedDay) { _, new in
            withAnimation(.snappy) { scrolledID = calendar.startOfDay(for: new) }
        }
    }

    private func cell(_ day: Date) -> some View {
        let selected = calendar.isDate(day, inSameDayAs: selectedDay)
        let isToday = calendar.isDateInToday(day)
        let cats = Array(Set(store.occurrences(on: day).map(\.task.category))).sorted { $0.rawValue < $1.rawValue }

        return VStack(spacing: 3) {
            Text(day.formatted(.dateTime.weekday(.abbreviated)))
                .font(Theme.body(11, 700))
                .foregroundStyle(selected ? Color.white.opacity(0.9) : Theme.textSecondary)
            Text(day.formatted(.dateTime.day()))
                .font(Theme.display(18, 650))
                .foregroundStyle(selected ? .white : Theme.textPrimary)
            HStack(spacing: 3) {
                if cats.isEmpty {
                    Circle().fill(Color.clear).frame(width: 4, height: 4)
                } else {
                    ForEach(cats.prefix(3), id: \.self) { c in
                        Circle().fill(selected ? .white : Theme.color(for: c).opacity(0.8))
                            .frame(width: 4, height: 4)
                    }
                }
            }
        }
        .frame(width: 50, height: 66)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(selected
                      ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xA078FF), Color(hex: 0x6D3BD7)],
                                                     startPoint: .top, endPoint: .bottom))
                      : AnyShapeStyle(Theme.surface1))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(isToday && !selected ? Theme.cyanSoft.opacity(0.6) : Theme.hairline, lineWidth: 1)
        )
        .shadow(color: selected ? Theme.violet.opacity(0.45) : Theme.cardShadow, radius: 12, y: selected ? 0 : 3)
    }
}

// MARK: - Timeline list

private enum TimelineRow: Identifiable {
    case item(Occurrence)
    case now(Date)
    case free(Date, Date)

    var id: String {
        switch self {
        case .item(let o): o.id
        case .now: "now"
        case .free(let s, _): "free-\(s.timeIntervalSince1970)"
        }
    }
}

private struct TimelineList: View {
    var occurrences: [Occurrence]
    var day: Date
    var now: Date
    var showNow: Bool
    var onEdit: (TaskItem) -> Void

    private var rows: [TimelineRow] {
        var rows: [TimelineRow] = []
        var nowInserted = !showNow
        var lastEnd: Date?
        for o in occurrences {
            if !nowInserted, o.start > now {
                rows.append(.now(now)); nowInserted = true
            }
            if let lastEnd, o.start.timeIntervalSince(lastEnd) >= 3600 {
                rows.append(.free(lastEnd, o.start))
            }
            rows.append(.item(o))
            lastEnd = max(lastEnd ?? o.end, o.end)
        }
        if !nowInserted { rows.append(.now(now)) }
        return rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(rows) { row in
                switch row {
                case .item(let o):
                    TimelineItemRow(occurrence: o, now: now, onEdit: onEdit)
                case .now(let date):
                    NowMarker(date: date)
                case .free(let s, let e):
                    FreeWindowRow(start: s, end: e)
                }
            }
        }
        .padding(.leading, TimelineMetrics.leadingInset)
        .padding(.trailing, 16)
        .background(alignment: .leading) {
            // Continuous timeline axis
            Rectangle()
                .fill(LinearGradient(colors: [Theme.hairline, Theme.violet.opacity(0.25), Theme.hairline],
                                     startPoint: .top, endPoint: .bottom))
                .frame(width: 1.5)
                .padding(.leading, TimelineMetrics.leadingInset + TimelineMetrics.railWidth + TimelineMetrics.nodeWidth / 2 - 0.75)
                .padding(.vertical, 8)
        }
    }
}

enum TimelineMetrics {
    /// Space left of the time labels.
    static let leadingInset: CGFloat = 8
    static let railWidth: CGFloat = 42
    static let nodeWidth: CGFloat = 14
}

private struct TimeLabel: View {
    var date: Date
    static let amPM: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "a"
        return f
    }()

    var body: some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(date.formatted(.dateTime.hour(.twoDigits(amPM: .omitted)).minute(.twoDigits)))
                .font(Theme.display(12, 600))
                .monospacedDigit()
                .foregroundStyle(Theme.textPrimary)
            Text(Self.amPM.string(from: date))
                .font(Theme.body(9, 600))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(width: TimelineMetrics.railWidth - 6, alignment: .trailing)
        .padding(.trailing, 6)
    }
}

private struct TimelineItemRow: View {
    @Environment(TaskStore.self) private var store
    var occurrence: Occurrence
    var now: Date
    var onEdit: (TaskItem) -> Void

    var body: some View {
        let status = occurrence.status(at: now)
        let color = nodeColor(status)
        HStack(alignment: .top, spacing: 0) {
            TimeLabel(date: occurrence.start).padding(.top, 11)
            ZStack {
                Circle().fill(Theme.canvas).frame(width: 12, height: 12)
                Circle().strokeBorder(color, lineWidth: 2).frame(width: 12, height: 12)
                if status != .upcoming { Circle().fill(color).frame(width: 5, height: 5) }
            }
            .shadow(color: color.opacity(0.7), radius: status == .inProgress ? 6 : 0)
            .frame(width: TimelineMetrics.nodeWidth)
            .padding(.top, 14)
            TaskCard(occurrence: occurrence, status: status, now: now)
                .padding(.leading, 8)
                .contentShape(RoundedRectangle(cornerRadius: 22))
                .onTapGesture { onEdit(occurrence.task) }
                .contextMenu {
                    Button("Edit", systemImage: "pencil") { onEdit(occurrence.task) }
                    Button(occurrence.isCompleted ? "Mark Not Done" : "Mark Done",
                           systemImage: "checkmark.circle") {
                        store.toggle(occurrence.task.id, on: occurrence.start)
                    }
                    Button("Move to Inbox", systemImage: "tray") { store.moveToInbox(occurrence.task.id) }
                    Divider()
                    Button(occurrence.task.repeatRule.isRepeating ? "Delete Series" : "Delete",
                           systemImage: "trash", role: .destructive) {
                        store.delete(occurrence.task.id)
                    }
                }
        }
    }

    private func nodeColor(_ s: OccurrenceStatus) -> Color {
        switch s {
        case .done: Theme.emeraldSoft
        case .inProgress: Theme.cyanSoft
        case .overdue: Theme.rose
        case .upcoming: Theme.color(for: occurrence.task.category)
        }
    }
}

// MARK: - Task card

struct TaskCard: View {
    @Environment(TaskStore.self) private var store
    @Environment(\.openURL) private var openURL
    @AppStorage(SettingsKey.cardPalette) private var cardPalette: CardPalette = CardPalette.saved
    var occurrence: Occurrence
    var status: OccurrenceStatus
    var now: Date

    private var task: TaskItem { occurrence.task }
    private var accent: Color { status == .overdue ? Theme.rose : Theme.color(for: task.category) }
    /// The left stripe, in the card colors chosen in Settings (overdue stays red).
    private var stripe: AnyShapeStyle {
        Theme.stripe(for: task.id, category: task.category, palette: cardPalette, overdue: status == .overdue)
    }
    private var done: Bool { occurrence.isCompleted }

    var body: some View {
        let links = LinkText.links(in: [task.title, task.notes, task.location])
        let title = LinkText.stripped(task.title)
        let notes = LinkText.stripped(task.notes)
        let location = LinkText.stripped(task.location)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .center, spacing: 6) {
                if status == .overdue {
                    TagPill(text: "Overdue", color: Theme.roseSoft)
                } else if status == .inProgress {
                    TagPill(text: "Now", color: Theme.cyanSoft)
                } else {
                    TagPill(text: task.category.label, color: accent)
                }
                Text(timeRange)
                    .font(Theme.display(11, 500))
                    .monospacedDigit()
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                if task.repeatRule.isRepeating {
                    Image(systemName: "repeat").font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Theme.violetSoft)
                }
                Spacer(minLength: 4)
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        store.toggle(task.id, on: occurrence.start)
                    }
                } label: {
                    CheckSquare(isOn: done)
                        .frame(width: 40, height: 28, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: done) { _, new in new }
                .accessibilityLabel(done ? "Mark not done" : "Mark done")
            }

            Text(title.isEmpty ? (links.isEmpty ? "Untitled" : "Link") : title)
                .font(Theme.display(15, 600))
                .foregroundStyle(done ? Theme.textSecondary : Theme.textPrimary)
                .strikethrough(done, color: Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !notes.isEmpty {
                Text(notes)
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textSecondary)
                    .strikethrough(done, color: Theme.textTertiary)
                    .lineLimit(2)
            }

            if task.kind == .meeting, !location.isEmpty {
                Label(location, systemImage: "mappin.and.ellipse")
                    .font(Theme.body(12, 600))
                    .foregroundStyle(Theme.cyanSoft)
                    .lineLimit(1)
            }

            if !links.isEmpty { linkRow(links) }

            if !task.subtasks.isEmpty { subtasks }

            if status == .inProgress {
                ProgressView(value: min(1, now.timeIntervalSince(occurrence.start) /
                                        occurrence.end.timeIntervalSince(occurrence.start)))
                    .tint(Theme.cyanSoft)
            }
        }
        .padding(12)
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(status == .overdue ? Theme.rose.opacity(0.08) : Theme.surface1.opacity(0.9))
        )
        // Full-height accent strip, clipped so it follows the card's rounded corners.
        .overlay(alignment: .leading) {
            Rectangle().fill(stripe)
                .opacity(done ? 0.35 : 1)
                .frame(width: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(status == .overdue ? Theme.rose.opacity(0.45)
                              : status == .inProgress ? Theme.cyanSoft.opacity(0.35) : Theme.hairline,
                              lineWidth: 1)
        )
        .shadow(color: status == .overdue ? Theme.rose.opacity(0.2)
                : status == .inProgress ? Theme.cyan.opacity(0.2) : .clear,
                radius: 16, y: 6)
        .shadow(color: Theme.cardShadow, radius: 12, y: 4)
        .opacity(done ? 0.75 : 1)
    }

    /// Links in the task, each a small tappable chip instead of the full address.
    private func linkRow(_ links: [URL]) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(links.enumerated()), id: \.offset) { i, url in
                Button { openURL(url) } label: {
                    Label(links.count == 1 ? "Link" : "Link \(i + 1)", systemImage: "link")
                        .font(Theme.body(12, 700))
                        .foregroundStyle(Theme.cyanSoft)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Capsule().fill(Theme.cyan.opacity(0.14)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Open \(url.host() ?? "link")")
            }
        }
    }

    private var timeRange: String {
        if occurrence.isAllDay { return "Anytime" }
        let f = Date.FormatStyle.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()
        let s = occurrence.start.formatted(f)
        let e = occurrence.end.formatted(f)
        return "\(s) – \(e) · \(DurationFormat.short(task.durationMinutes))"
    }

    private var subtasks: some View {
        let doneCount = task.subtasks.filter(\.isDone).count
        return VStack(alignment: .leading, spacing: 8) {
            ForEach(task.subtasks) { sub in
                Button {
                    withAnimation(.snappy) { store.toggleSubtask(sub.id, of: task.id) }
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        CheckSquare(isOn: sub.isDone, tint: Theme.cyanSoft, size: 16)
                        Text(sub.title)
                            .font(Theme.body(13))
                            .foregroundStyle(sub.isDone ? Theme.textSecondary : Theme.textPrimary)
                            .strikethrough(sub.isDone, color: Theme.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                }
                .buttonStyle(.plain)
            }
            HStack {
                Text("\(doneCount) of \(task.subtasks.count) done")
                    .font(Theme.body(12, 700))
                    .foregroundStyle(Theme.cyanSoft)
                ProgressView(value: Double(doneCount), total: Double(task.subtasks.count))
                    .tint(Theme.cyanSoft)
            }
        }
        .padding(.top, 2)
    }
}

// MARK: - Links

/// Finds web links in task text so cards can show a "Link" chip instead of the whole address.
enum LinkText {
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)

    private static func matches(in text: String) -> [NSTextCheckingResult] {
        guard !text.isEmpty, let detector else { return [] }
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .filter { $0.url.map { ["http", "https"].contains($0.scheme?.lowercased() ?? "") } ?? false }
    }

    /// Every distinct link, in order of appearance.
    static func links(in texts: [String]) -> [URL] {
        var seen = Set<URL>()
        return texts.flatMap { matches(in: $0).compactMap(\.url) }.filter { seen.insert($0).inserted }
    }

    /// The text with its links removed (and the whitespace they leave tidied up).
    static func stripped(_ text: String) -> String {
        var result = text
        for m in matches(in: text).reversed() {
            if let r = Range(m.range, in: result) { result.replaceSubrange(r, with: " ") }
        }
        return result
            .replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " *\\n *", with: "\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Now marker, free window, pace

private struct NowMarker: View {
    var date: Date
    var body: some View {
        HStack(spacing: 0) {
            Text("NOW \(date.formatted(date: .omitted, time: .shortened))")
                .font(Theme.display(11, 700))
                .monospacedDigit()
                .foregroundStyle(Theme.cyanSoft)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Theme.cyan.opacity(0.18)))
                .overlay(Capsule().strokeBorder(Theme.cyanSoft.opacity(0.5), lineWidth: 1))
                .shadow(color: Theme.cyan.opacity(0.5), radius: 8)
            Rectangle()
                .fill(LinearGradient(colors: [Theme.cyanSoft, Theme.cyan.opacity(0.05)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 1.5)
        }
        .padding(.leading, max(0, TimelineMetrics.railWidth - 34))
    }
}

private struct FreeWindowRow: View {
    var start: Date
    var end: Date

    var body: some View {
        let minutes = Int(end.timeIntervalSince(start) / 60)
        HStack(alignment: .center, spacing: 0) {
            Color.clear.frame(width: TimelineMetrics.railWidth)
            Circle().strokeBorder(Theme.textTertiary, lineWidth: 1.5).frame(width: 9, height: 9)
                .frame(width: TimelineMetrics.nodeWidth)
            HStack(spacing: 10) {
                Image(systemName: "leaf").foregroundStyle(Theme.emeraldSoft)
                Text("Free window").font(Theme.body(12, 700)).foregroundStyle(Theme.cyanSoft)
                Text(DurationFormat.short(minutes)).font(Theme.body(12, 500)).foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 4])))
            .padding(.leading, 8)
        }
    }
}

private struct PaceCard: View {
    var done: Int
    var total: Int

    var body: some View {
        let pct = total == 0 ? 0 : Int((Double(done) / Double(total) * 100).rounded())
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Theme.surface2, lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(pct) / 100)
                    .stroke(Theme.emeraldSoft, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text("Daily progress").font(Theme.body(14, 700)).foregroundStyle(Theme.textPrimary)
                Text("\(done) of \(total) completed").font(Theme.body(13)).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Text("\(pct)%").font(Theme.display(22, 650)).foregroundStyle(Theme.emeraldSoft)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface1))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.cardShadow, radius: 12, y: 4)
        .padding(.top, 8)
    }
}

// MARK: - Month picker

private struct MonthPickerSheet: View {
    @Binding var selectedDay: Date
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        DatePicker("Date", selection: Binding(
            get: { selectedDay },
            set: { selectedDay = Calendar.current.startOfDay(for: $0); dismiss() }
        ), displayedComponents: .date)
        .datePickerStyle(.graphical)
        .tint(Theme.violet)
        .padding()
    }
}
