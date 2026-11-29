import Foundation

// MARK: - Enums

nonisolated enum TaskKind: String, Codable, CaseIterable, Sendable, Hashable {
    case task, meeting

    var label: String { self == .task ? "Task" : "Meeting" }
    var symbol: String { self == .task ? "checkmark.circle" : "person.2.fill" }
}

nonisolated enum TaskCategory: String, Codable, CaseIterable, Sendable, Hashable, Identifiable {
    case focus, work, meeting, personal, health

    var id: String { rawValue }
    var label: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .focus: "bolt.fill"
        case .work: "briefcase.fill"
        case .meeting: "person.2.fill"
        case .personal: "leaf.fill"
        case .health: "heart.fill"
        }
    }
}

nonisolated enum TaskPriority: Int, Codable, CaseIterable, Sendable, Hashable, Comparable {
    case none = 0, low, medium, high, urgent

    var label: String {
        switch self {
        case .none: "None"
        case .low: "Low"
        case .medium: "Medium"
        case .high: "High"
        case .urgent: "Urgent"
        }
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

// MARK: - Repeat

nonisolated enum RepeatUnit: String, Codable, CaseIterable, Sendable, Hashable {
    case day, week, month

    func label(plural: Bool) -> String {
        switch self {
        case .day: plural ? "days" : "day"
        case .week: plural ? "weeks" : "week"
        case .month: plural ? "months" : "month"
        }
    }
}

nonisolated struct RepeatRule: Codable, Hashable, Sendable {
    /// nil unit means the task does not repeat.
    var unit: RepeatUnit?
    var interval: Int = 1
    var endDate: Date?
    /// Daily repeats only: the weekdays it happens on (`Calendar` numbering, 1 = Sunday).
    /// nil means every day.
    var weekdays: Set<Int>?

    static let never = RepeatRule(unit: nil)

    var isRepeating: Bool { unit != nil }

    var summary: String {
        guard let unit else { return "Does not repeat" }
        var text: String
        if interval <= 1 {
            switch unit {
            case .day: text = "Every day"
            case .week: text = "Every week"
            case .month: text = "Every month"
            }
        } else {
            text = "Every \(interval) \(unit.label(plural: true))"
        }
        if unit == .day, let days = activeWeekdays {
            if interval <= 1, days == [2, 3, 4, 5, 6] {
                text = "Every weekday"
            } else if days.count == 6, let skipped = Set(1...7).subtracting(days).first {
                text += " except " + Self.dayList([skipped])
            } else {
                text += " on " + Self.dayList(days)
            }
        }
        if let endDate {
            text += " until \(endDate.formatted(.dateTime.month(.abbreviated).day()))"
        }
        return text
    }

    /// The chosen weekdays, or nil when every day counts (none chosen, or all seven).
    var activeWeekdays: Set<Int>? {
        guard unit == .day, let weekdays, !weekdays.isEmpty, weekdays.count < 7 else { return nil }
        return weekdays
    }

    /// "Mon, Wed, Fri", in the calendar's week order.
    static func dayList(_ days: Set<Int>, calendar: Calendar = .current) -> String {
        let first = calendar.firstWeekday
        return days.sorted { ($0 - first + 7) % 7 < ($1 - first + 7) % 7 }
            .map { calendar.shortWeekdaySymbols[$0 - 1] }
            .joined(separator: ", ")
    }

    /// Whether a series starting on `start` has an occurrence on the calendar day `day`.
    func occurs(on day: Date, seriesStart start: Date, calendar: Calendar = .current) -> Bool {
        let startDay = calendar.startOfDay(for: start)
        let targetDay = calendar.startOfDay(for: day)
        guard targetDay >= startDay else { return false }
        if let endDate, targetDay > calendar.startOfDay(for: endDate) { return false }
        guard let unit else { return targetDay == startDay }

        let n = max(1, interval)
        switch unit {
        case .day, .week:
            let days = calendar.dateComponents([.day], from: startDay, to: targetDay).day ?? 0
            guard days % (unit == .day ? n : n * 7) == 0 else { return false }
            if let allowed = activeWeekdays {
                return allowed.contains(calendar.component(.weekday, from: targetDay))
            }
            return true
        case .month:
            // Use the difference of the year/month components, not elapsed time.
            let s = calendar.dateComponents([.year, .month, .day], from: startDay)
            let t = calendar.dateComponents([.year, .month, .day], from: targetDay)
            let monthDelta = (t.year! - s.year!) * 12 + (t.month! - s.month!)
            guard monthDelta % n == 0 else { return false }
            // Clamp e.g. the 31st to the last day of shorter months.
            let daysInMonth = calendar.range(of: .day, in: .month, for: targetDay)?.count ?? 31
            return t.day! == min(s.day!, daysInMonth)
        }
    }
}

// MARK: - Subtask

nonisolated struct Subtask: Codable, Hashable, Sendable, Identifiable {
    var id = UUID()
    var title: String
    var isDone = false
}

// MARK: - Task

nonisolated struct TaskItem: Codable, Hashable, Sendable, Identifiable {
    var id = UUID()
    var title: String
    var notes: String = ""
    var kind: TaskKind = .task
    var category: TaskCategory = .work
    var priority: TaskPriority = .none
    /// Start date/time. `nil` means the task lives in the Inbox.
    var start: Date?
    /// Scheduled for a date but no particular time. `start` is then the start of that day.
    var isAllDay: Bool = false
    /// Send a local notification at the task's start time.
    var reminderEnabled: Bool = true
    var durationMinutes: Int = 30
    var repeatRule: RepeatRule = .never
    var location: String = ""
    var subtasks: [Subtask] = []
    /// Day keys ("yyyy-MM-dd") of completed occurrences, or `TaskItem.undatedKey` for inbox tasks.
    var completedKeys: Set<String> = []
    var createdAt = Date()
    /// Last change on any device. Sync keeps the newest version of each task.
    var updatedAt = Date()

    static let undatedKey = "undated"

    init(id: UUID = UUID(), title: String, notes: String = "", kind: TaskKind = .task,
         category: TaskCategory = .work, priority: TaskPriority = .none, start: Date? = nil,
         isAllDay: Bool = false, reminderEnabled: Bool = true, durationMinutes: Int = 30,
         repeatRule: RepeatRule = .never, location: String = "", subtasks: [Subtask] = [],
         completedKeys: Set<String> = [], createdAt: Date = Date()) {
        self.id = id; self.title = title; self.notes = notes; self.kind = kind
        self.category = category; self.priority = priority; self.start = start
        self.isAllDay = isAllDay; self.reminderEnabled = reminderEnabled
        self.durationMinutes = durationMinutes; self.repeatRule = repeatRule; self.location = location
        self.subtasks = subtasks; self.completedKeys = completedKeys; self.createdAt = createdAt
        self.updatedAt = createdAt
    }

    /// Tolerates files written before newer fields existed, so existing tasks keep loading.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        kind = try c.decodeIfPresent(TaskKind.self, forKey: .kind) ?? .task
        category = try c.decodeIfPresent(TaskCategory.self, forKey: .category) ?? .work
        priority = try c.decodeIfPresent(TaskPriority.self, forKey: .priority) ?? .none
        start = try c.decodeIfPresent(Date.self, forKey: .start)
        isAllDay = try c.decodeIfPresent(Bool.self, forKey: .isAllDay) ?? false
        reminderEnabled = try c.decodeIfPresent(Bool.self, forKey: .reminderEnabled) ?? true
        durationMinutes = try c.decodeIfPresent(Int.self, forKey: .durationMinutes) ?? 30
        repeatRule = try c.decodeIfPresent(RepeatRule.self, forKey: .repeatRule) ?? .never
        location = try c.decodeIfPresent(String.self, forKey: .location) ?? ""
        subtasks = try c.decodeIfPresent([Subtask].self, forKey: .subtasks) ?? []
        completedKeys = try c.decodeIfPresent(Set<String>.self, forKey: .completedKeys) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
    }

    var isScheduled: Bool { start != nil }

    func completionKey(for day: Date?) -> String {
        guard start != nil, let day else { return Self.undatedKey }
        return DayKey.string(for: day)
    }

    func isCompleted(on day: Date?) -> Bool {
        completedKeys.contains(completionKey(for: day))
    }

    /// Has a date but no time, and doesn't repeat: listed in the Inbox as well as on its day.
    var isDatedWithoutTime: Bool { start != nil && isAllDay && !repeatRule.isRepeating }

    /// The day an Inbox card checks off: its date for a dated task, nil for an undated one.
    var inboxDay: Date? { isDatedWithoutTime ? start : nil }

    /// Done, as the Inbox sees it.
    var isInboxCompleted: Bool { isCompleted(on: inboxDay) }

    func occurs(on day: Date, calendar: Calendar = .current) -> Bool {
        guard let start else { return false }
        return repeatRule.occurs(on: day, seriesStart: start, calendar: calendar)
    }

    /// The concrete start date for an occurrence on `day` (keeps the time of day of `start`).
    func occurrenceStart(on day: Date, calendar: Calendar = .current) -> Date? {
        guard let start else { return nil }
        if isAllDay { return calendar.startOfDay(for: day) }
        let time = calendar.dateComponents([.hour, .minute], from: start)
        return calendar.date(bySettingHour: time.hour ?? 0, minute: time.minute ?? 0, second: 0, of: day)
    }
}

// MARK: - Occurrence

nonisolated enum OccurrenceStatus: String, Codable, Sendable, Hashable {
    case done, inProgress, overdue, upcoming
}

/// One concrete appearance of a task on a specific day.
nonisolated struct Occurrence: Identifiable, Hashable, Sendable {
    var task: TaskItem
    var start: Date
    var end: Date
    var isCompleted: Bool

    var id: String { "\(task.id.uuidString)-\(DayKey.string(for: start))" }
    var dayKey: String { DayKey.string(for: start) }
    var isAllDay: Bool { task.isAllDay }

    func status(at now: Date) -> OccurrenceStatus {
        if isCompleted { return .done }
        if isAllDay { return now >= end ? .overdue : .upcoming }
        if now >= end { return .overdue }
        if now >= start { return .inProgress }
        return .upcoming
    }
}

nonisolated enum DayKey {
    static func string(for date: Date, calendar: Calendar = .current) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    static func date(from key: String, calendar: Calendar = .current) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

// MARK: - Queries over a list of tasks

nonisolated extension Array where Element == TaskItem {
    func occurrences(on day: Date, calendar: Calendar = .current) -> [Occurrence] {
        compactMap { task -> Occurrence? in
            guard task.occurs(on: day, calendar: calendar),
                  let start = task.occurrenceStart(on: day, calendar: calendar) else { return nil }
            let end = task.isAllDay
                ? (calendar.date(byAdding: .day, value: 1, to: start) ?? start.addingTimeInterval(86_400))
                : start.addingTimeInterval(TimeInterval(task.durationMinutes * 60))
            return Occurrence(task: task, start: start, end: end, isCompleted: task.isCompleted(on: day))
        }
        .sorted { $0.start == $1.start ? $0.task.title < $1.task.title : $0.start < $1.start }
    }

    /// Undated tasks, plus tasks that have a date but no time.
    var inbox: [TaskItem] { filter { $0.start == nil || $0.isDatedWithoutTime } }
}

// MARK: - Formatting helpers

nonisolated enum DurationFormat {
    static func short(_ minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        switch (h, m) {
        case (0, _): return "\(m)m"
        case (_, 0): return "\(h)h"
        default: return "\(h)h \(m)m"
        }
    }
}
