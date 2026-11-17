import Foundation

/// Demo content seeded on first launch so the timeline and widgets aren't empty.
enum SampleData {
    static func make(now: Date = .now) -> [TaskItem] {
        let cal = Calendar.current
        func today(_ h: Int, _ m: Int = 0) -> Date {
            cal.date(bySettingHour: h, minute: m, second: 0, of: now)!
        }
        let todayKey = DayKey.string(for: now)

        return [
            TaskItem(title: "Morning Deep Work: System Architecture", notes: "Refactor async worker queue",
                     kind: .task, category: .focus, start: today(9), durationMinutes: 60,
                     completedKeys: [todayKey]),
            TaskItem(title: "Team Standup", notes: "Sprint blockers & daily sync",
                     kind: .meeting, category: .meeting, start: today(10, 30), durationMinutes: 30,
                     repeatRule: RepeatRule(unit: .day, interval: 1), location: "Zoom"),
            TaskItem(title: "PR Code Review & Merge", kind: .task, category: .work,
                     start: today(15, 30), durationMinutes: 60,
                     subtasks: [
                        Subtask(title: "Review auth middleware token refresh", isDone: true),
                        Subtask(title: "Run integration suites on staging"),
                        Subtask(title: "Merge into main"),
                     ]),
            TaskItem(title: "Groceries & Meal Prep", notes: "Salmon, greens, rice",
                     kind: .task, category: .personal, start: today(17, 30), durationMinutes: 45),
            TaskItem(title: "Pay rent", kind: .task, category: .personal, priority: .high,
                     start: cal.date(byAdding: .day, value: 1, to: today(9)), durationMinutes: 15,
                     repeatRule: RepeatRule(unit: .month, interval: 1)),
            TaskItem(title: "Refactor OAuth token store", notes: "Standardize refresh rotation with PKCE",
                     category: .work, priority: .high, durationMinutes: 90),
            TaskItem(title: "Schedule dentist appointment", category: .health, priority: .medium,
                     durationMinutes: 30),
            TaskItem(title: "Read “Designing Data-Intensive Applications”", notes: "Chapter 7",
                     category: .personal, priority: .low, durationMinutes: 45),
        ]
    }
}
