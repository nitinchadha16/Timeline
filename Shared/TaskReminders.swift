import Foundation
import UserNotifications

/// Local notifications for task start times, plus the snooze actions shown when a
/// reminder is long-pressed on the Lock Screen (Mark as Completed / Open / Remind in 1 hour /
/// Remind me tomorrow).
nonisolated enum TaskReminders {
    static let categoryID = "TASK_REMINDER"
    static let openAction = "OPEN"
    static let completeAction = "COMPLETE"
    static let snoozeHourAction = "SNOOZE_1H"
    static let snoozeTomorrowAction = "SNOOZE_TOMORROW"

    static let taskIDKey = "taskID"
    static let dayKeyKey = "dayKey"

    /// Reminders are kept for this many days ahead (iOS keeps at most 64 pending per app).
    private static let horizonDays = 7
    private static let maxPending = 60
    private static let prefix = "task-"
    /// One-off reminders for snoozed repeating tasks; left alone by `reschedule`.
    private static let snoozePrefix = "snooze-"
    /// Time of day used for tasks that have a date but no time.
    static let allDayReminderHour = 9

    static func registerCategories() {
        let complete = UNNotificationAction(identifier: completeAction, title: "Mark as Completed",
                                            options: [], icon: .init(systemImageName: "checkmark.circle"))
        let open = UNNotificationAction(identifier: openAction, title: "Open",
                                        options: [.foreground], icon: .init(systemImageName: "arrow.up.forward.app"))
        let hour = UNNotificationAction(identifier: snoozeHourAction, title: "Remind in 1 hour",
                                        options: [], icon: .init(systemImageName: "clock.arrow.circlepath"))
        let tomorrow = UNNotificationAction(identifier: snoozeTomorrowAction, title: "Remind me tomorrow",
                                            options: [], icon: .init(systemImageName: "sunrise"))
        let category = UNNotificationCategory(identifier: categoryID, actions: [complete, open, hour, tomorrow],
                                              intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([category])
    }

    static func requestAuthorization() async {
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    /// Replaces all pending task reminders with ones for the upcoming, unfinished occurrences.
    static func reschedule(tasks: [TaskItem]? = nil, now: Date = .now) async {
        let center = UNUserNotificationCenter.current()
        let tasks = tasks ?? TaskRepository.load()
        let cal = Calendar.current

        let pending = await center.pendingNotificationRequests()
        center.removePendingNotificationRequests(withIdentifiers:
            pending.map(\.identifier).filter { $0.hasPrefix(prefix) })

        var requests: [(Date, UNNotificationRequest)] = []
        let today = cal.startOfDay(for: now)
        for offset in 0...horizonDays {
            guard let day = cal.date(byAdding: .day, value: offset, to: today) else { continue }
            for o in tasks.occurrences(on: day, calendar: cal)
            where o.task.reminderEnabled && !o.isCompleted {
                let fire = fireDate(for: o, calendar: cal)
                guard fire > now else { continue }
                requests.append((fire, request(id: prefix + o.id, occurrence: o, fire: fire, calendar: cal)))
            }
        }
        for (_, r) in requests.sorted(by: { $0.0 < $1.0 }).prefix(maxPending) {
            try? await center.add(r)
        }
    }

    /// Clears delivered and pending reminders for one occurrence (e.g. after it is ticked or snoozed).
    static func clear(taskID: UUID, dayKey: String) {
        let id = "\(prefix)\(taskID.uuidString)-\(dayKey)"
        let snoozeID = "\(snoozePrefix)\(taskID.uuidString)-\(dayKey)"
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [id, snoozeID])
        center.removePendingNotificationRequests(withIdentifiers: [snoozeID])
    }

    // MARK: Complete

    /// Ticks off the reminded occurrence without opening the app.
    static func complete(taskID: UUID, dayKey: String) async {
        var tasks = TaskRepository.load()
        guard let i = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        let key = tasks[i].completionKey(for: DayKey.date(from: dayKey))
        clear(taskID: taskID, dayKey: dayKey)
        guard !tasks[i].completedKeys.contains(key) else { return }
        tasks[i].completedKeys.insert(key)
        TaskRepository.save(tasks)
        await reschedule(tasks: tasks)
    }

    // MARK: Snooze

    enum Snooze { case oneHour, tomorrow }

    /// Moves the task to the new time and re-schedules its reminder.
    /// One-off tasks get their start moved. Repeating tasks keep their series time and just
    /// get a one-off reminder, so the rest of the series isn't shifted.
    static func snooze(taskID: UUID, dayKey: String, by snooze: Snooze, now: Date = .now) async {
        let cal = Calendar.current
        var tasks = TaskRepository.load()
        guard let i = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        var task = tasks[i]
        clear(taskID: taskID, dayKey: dayKey)

        let oneHour = cal.date(bySetting: .second, value: 0, of: now.addingTimeInterval(3600))
            ?? now.addingTimeInterval(3600)
        let occurrenceDay = DayKey.date(from: dayKey, calendar: cal) ?? now
        let originalStart = task.occurrenceStart(on: occurrenceDay, calendar: cal) ?? now
        let tomorrow: Date = {
            let day = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now))!
            if task.isAllDay { return day }
            let t = cal.dateComponents([.hour, .minute], from: originalStart)
            return cal.date(bySettingHour: t.hour ?? 9, minute: t.minute ?? 0, second: 0, of: day) ?? day
        }()

        if task.repeatRule.isRepeating {
            let fire: Date = switch snooze {
            case .oneHour: oneHour
            case .tomorrow: task.isAllDay ? reminderTime(on: tomorrow, calendar: cal) : tomorrow
            }
            guard let occurrence = tasks.occurrences(on: occurrenceDay, calendar: cal)
                .first(where: { $0.task.id == taskID }) else { return }
            let r = request(id: "\(snoozePrefix)\(taskID.uuidString)-\(dayKey)",
                            occurrence: occurrence, fire: fire, calendar: cal)
            try? await UNUserNotificationCenter.current().add(r)
            return
        }

        switch snooze {
        case .oneHour:
            task.start = oneHour
            task.isAllDay = false
        case .tomorrow:
            task.start = tomorrow
        }
        // Completion keys are per-day; a moved one-off task starts fresh.
        task.completedKeys = []
        task.reminderEnabled = true
        tasks[i] = task
        TaskRepository.save(tasks)
        await reschedule(tasks: tasks, now: now)
    }

    // MARK: Helpers

    private static func fireDate(for o: Occurrence, calendar: Calendar) -> Date {
        o.isAllDay ? reminderTime(on: o.start, calendar: calendar) : o.start
    }

    private static func reminderTime(on day: Date, calendar: Calendar) -> Date {
        calendar.date(bySettingHour: allDayReminderHour, minute: 0, second: 0, of: day) ?? day
    }

    private static func request(id: String, occurrence o: Occurrence, fire: Date,
                                calendar: Calendar) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = o.task.title.isEmpty ? "Untitled" : o.task.title
        if o.isAllDay {
            content.subtitle = "Today"
        } else {
            let f = Date.FormatStyle(date: .omitted, time: .shortened)
            content.subtitle = "\(o.start.formatted(f)) – \(o.end.formatted(f))"
        }
        if !o.task.notes.isEmpty { content.body = o.task.notes }
        content.sound = ReminderSound.current.notificationSound
        content.categoryIdentifier = categoryID
        content.threadIdentifier = "tasks"
        content.userInfo = [taskIDKey: o.task.id.uuidString, dayKeyKey: o.dayKey]

        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: fire)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        return UNNotificationRequest(identifier: id, content: content, trigger: trigger)
    }
}
