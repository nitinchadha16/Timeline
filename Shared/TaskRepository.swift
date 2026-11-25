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
        return (try? decoder.decode([TaskItem].self, from: data)) ?? []
    }

    /// Persists the list. With `stamp`, any task that differs from what is on disk gets
    /// `updatedAt = now`, so every writer (app, widgets, reminder actions) marks its edits for sync.
    /// Sync passes `stamp: false` so versions pulled from other devices keep their own time.
    static func save(_ tasks: [TaskItem], stamp: Bool = true) {
        var tasks = tasks
        if stamp {
            let onDisk = Dictionary(load().map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let now = Date()
            for i in tasks.indices {
                guard var old = onDisk[tasks[i].id] else {
                    tasks[i].updatedAt = max(tasks[i].updatedAt, now)
                    continue
                }
                old.updatedAt = tasks[i].updatedAt
                if old != tasks[i] { tasks[i].updatedAt = now }
            }
        }
        guard let data = try? encoder.encode(tasks) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    // MARK: Coding (ISO-8601 with milliseconds, so sync can order edits made within a second)

    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .custom { date, encoder in
            var c = encoder.singleValueContainer()
            try c.encode(ISODate.string(date))
        }
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .custom { decoder in
            let c = try decoder.singleValueContainer()
            let s = try c.decode(String.self)
            guard let date = ISODate.date(s) else {
                throw DecodingError.dataCorruptedError(in: c, debugDescription: "Bad date \(s)")
            }
            return date
        }
        return d
    }()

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

// MARK: - ISO dates

/// "2026-11-20T09:30:00.123Z", the same shape as JavaScript's `toISOString()`.
nonisolated enum ISODate {
    // ISO8601DateFormatter is documented as thread-safe.
    nonisolated(unsafe) private static let withMillis: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    nonisolated(unsafe) private static let plain = ISO8601DateFormatter()

    static func string(_ date: Date) -> String { withMillis.string(from: date) }

    /// Accepts dates with or without milliseconds.
    static func date(_ string: String) -> Date? {
        let s = string.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        return withMillis.date(from: s) ?? plain.date(from: s)
    }
}

// MARK: - Sync bookkeeping

/// What has not reached the Google Sheet yet. Kept beside tasks.json.
nonisolated struct SyncState: Codable, Sendable {
    /// Local edits with `updatedAt` after this were made since the last successful push.
    var lastPushAt: Date = .distantPast
    var lastSyncAt: Date?
    /// Deleted on this device, waiting to be sent.
    var tombstones: [UUID: Date] = [:]
    /// Drawings changed on this device, waiting to be uploaded.
    var dirtyDrawings: Set<UUID> = []
    /// The `drawingUpdatedAt` this device last saw or wrote, per task.
    var drawingStamps: [UUID: Date] = [:]
    /// Notes edited after this were changed since the last successful push.
    var notesLastPushAt: Date = .distantPast
    /// Notes deleted on this device, waiting to be sent.
    var noteTombstones: [UUID: Date] = [:]

    init() {}

    /// Lenient, so a file written by an older version keeps its state.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        lastPushAt = try c.decodeIfPresent(Date.self, forKey: .lastPushAt) ?? .distantPast
        lastSyncAt = try c.decodeIfPresent(Date.self, forKey: .lastSyncAt)
        tombstones = try c.decodeIfPresent([UUID: Date].self, forKey: .tombstones) ?? [:]
        dirtyDrawings = try c.decodeIfPresent(Set<UUID>.self, forKey: .dirtyDrawings) ?? []
        drawingStamps = try c.decodeIfPresent([UUID: Date].self, forKey: .drawingStamps) ?? [:]
        notesLastPushAt = try c.decodeIfPresent(Date.self, forKey: .notesLastPushAt) ?? .distantPast
        noteTombstones = try c.decodeIfPresent([UUID: Date].self, forKey: .noteTombstones) ?? [:]
    }

    private static var url: URL { TaskRepository.fileURL.deletingLastPathComponent().appendingPathComponent("sync.json") }

    static func load() -> SyncState {
        guard let data = try? Data(contentsOf: url),
              let state = try? TaskRepository.decoder.decode(SyncState.self, from: data) else { return SyncState() }
        return state
    }

    func save() {
        guard let data = try? TaskRepository.encoder.encode(self) else { return }
        try? data.write(to: Self.url, options: .atomic)
    }

    static func update(_ change: (inout SyncState) -> Void) {
        var state = load()
        change(&state)
        state.save()
    }
}
