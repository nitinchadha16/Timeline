import SwiftUI
import WidgetKit

struct DayEntry: TimelineEntry {
    let date: Date
    let occurrences: [Occurrence]
    let snapshot: DaySnapshot

    var doneCount: Int { snapshot.doneCount }
    var totalCount: Int { snapshot.totalCount }
    var overdue: [Occurrence] { occurrences.filter { $0.status(at: date) == .overdue } }

    /// Items to show when space is limited: overdue first (they must stay visible), then what's
    /// happening now and next, then the most recent done items to fill remaining room.
    func visible(limit: Int) -> [Occurrence] {
        let overdue = self.overdue
        let active = occurrences.filter { [.inProgress, .upcoming].contains($0.status(at: date)) }
        var picked = Array((overdue + active).prefix(limit))
        if picked.count < limit {
            let done = occurrences.filter(\.isCompleted).filter { o in !picked.contains { $0.id == o.id } }
            picked += done.suffix(limit - picked.count)
        }
        return picked.sorted { $0.start < $1.start }
    }

    static func make(at date: Date, tasks: [TaskItem]) -> DayEntry {
        DayEntry(date: date,
                 occurrences: tasks.occurrences(on: date),
                 snapshot: DaySnapshot.make(tasks: tasks, now: date))
    }

    static var placeholder: DayEntry {
        let cal = Calendar.current
        let now = Date.now
        func at(_ h: Int, _ m: Int = 0) -> Date { cal.date(bySettingHour: h, minute: m, second: 0, of: now)! }
        let key = DayKey.string(for: now)
        let tasks = [
            TaskItem(title: "Standup", kind: .meeting, category: .meeting, start: at(9), durationMinutes: 30,
                     completedKeys: [key]),
            TaskItem(title: "DSM Review", category: .work, start: at(10, 30), durationMinutes: 60),
            TaskItem(title: "PR Review", category: .work, start: at(15, 30), durationMinutes: 60),
            TaskItem(title: "Groceries", category: .personal, start: at(17, 30), durationMinutes: 30),
        ]
        return make(at: at(12, 45), tasks: tasks)
    }
}

struct DayProvider: TimelineProvider {
    func placeholder(in context: Context) -> DayEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        let tasks = TaskRepository.load()
        completion(context.isPreview && tasks.isEmpty ? .placeholder : .make(at: .now, tasks: tasks))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let tasks = TaskRepository.load()
        let now = Date.now
        let cal = Calendar.current
        let midnight = cal.startOfDay(for: now.addingTimeInterval(86_400))

        // One entry now, plus one at every start/end so statuses (in progress → overdue) flip on time,
        // plus a refresh every 15 minutes so the "now" marker moves.
        var dates: Set<Date> = [now]
        for o in tasks.occurrences(on: now) {
            if o.start > now { dates.insert(o.start) }
            if o.end > now { dates.insert(o.end) }
        }
        var t = now
        while let next = cal.date(byAdding: .minute, value: 15, to: t), next < midnight {
            dates.insert(next); t = next
        }
        let entries = dates.sorted().prefix(80).map { DayEntry.make(at: $0, tasks: tasks) }
        completion(Timeline(entries: Array(entries), policy: .after(midnight)))
    }
}
