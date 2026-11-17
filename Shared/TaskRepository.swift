import Foundation

/// File-backed persistence shared by the app and the widget extension through the App Group container.
nonisolated enum TaskRepository {
    static let appGroupID = "group.com.nitinchadha.Timeline"
    private static let fileName = "tasks.json"

    static var fileURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent(fileName)
    }

    static var hasStore: Bool { FileManager.default.fileExists(atPath: fileURL.path) }

    static func load() -> [TaskItem] {
        guard let data = try? Data(contentsOf: fileURL) else { return [] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([TaskItem].self, from: data)) ?? []
    }

    static func save(_ tasks: [TaskItem]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(tasks) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    /// Toggles completion of a task's occurrence on `dayKey` (or the undated key) and persists.
    /// Returns the updated list.
    @discardableResult
    static func toggle(taskID: UUID, dayKey: String) -> [TaskItem] {
        var tasks = load()
        guard let index = tasks.firstIndex(where: { $0.id == taskID }) else { return tasks }
        if tasks[index].completedKeys.contains(dayKey) {
            tasks[index].completedKeys.remove(dayKey)
        } else {
            tasks[index].completedKeys.insert(dayKey)
        }
        save(tasks)
        return tasks
    }
}

// MARK: - Day snapshot (drives widgets)

/// Overall status of the day so far.
/// - `inProgress` (blue): something is running right now and nothing is overdue.
/// - `pending` (red): at least one past task is not ticked.
/// - `allDone` (green): everything up to now is complete.
nonisolated enum DayStatus: String, Codable, Sendable, Hashable {
    case inProgress, pending, allDone
}

nonisolated struct DaySnapshot: Codable, Hashable, Sendable {
    var status: DayStatus
    var doneCount: Int
    var totalCount: Int
    var overdueCount: Int
    /// The occurrence worth surfacing: in-progress, else the oldest overdue, else the next upcoming.
    var focusTaskID: UUID?
    var focusTitle: String?
    var focusCategory: TaskCategory?
    var focusStart: Date?
    var focusEnd: Date?
    var focusStatus: OccurrenceStatus?
    var nextTitle: String?
    var nextStart: Date?
    /// When the snapshot will next change on its own (an occurrence starts or ends).
    var nextTransition: Date?

    static func make(tasks: [TaskItem], now: Date = .now, calendar: Calendar = .current) -> DaySnapshot {
        let occurrences = tasks.occurrences(on: now, calendar: calendar)
        let statuses = occurrences.map { ($0, $0.status(at: now)) }
        let overdue = statuses.filter { $0.1 == .overdue }.map(\.0)
        let running = statuses.filter { $0.1 == .inProgress }.map(\.0)
        // Date-only items have no time to surface; they still count toward the totals.
        let upcoming = statuses.filter { $0.1 == .upcoming && !$0.0.isAllDay }.map(\.0)

        let status: DayStatus = !overdue.isEmpty ? .pending : (!running.isEmpty ? .inProgress : .allDone)
        let focus = running.first ?? overdue.first ?? upcoming.first
        let next = upcoming.first { $0.id != focus?.id }

        let transitions = occurrences.flatMap { [$0.start, $0.end] }.filter { $0 > now }

        return DaySnapshot(
            status: status,
            doneCount: occurrences.filter(\.isCompleted).count,
            totalCount: occurrences.count,
            overdueCount: overdue.count,
            focusTaskID: focus?.task.id,
            focusTitle: focus?.task.title,
            focusCategory: focus?.task.category,
            focusStart: focus?.start,
            focusEnd: focus?.end,
            focusStatus: focus?.status(at: now),
            nextTitle: next?.task.title,
            nextStart: next?.start,
            nextTransition: transitions.min()
        )
    }
}
