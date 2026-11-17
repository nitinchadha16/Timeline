import AppIntents
import Foundation
import WidgetKit

extension Notification.Name {
    nonisolated static let tasksChangedExternally = Notification.Name("TasksChangedExternally")
}

/// Toggles a task occurrence from a widget.
struct ToggleTaskIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Task"
    static let isDiscoverable = false

    @Parameter(title: "Task ID") var taskID: String
    @Parameter(title: "Day") var dayKey: String

    init() {}

    init(taskID: UUID, dayKey: String) {
        self.taskID = taskID.uuidString
        self.dayKey = dayKey
    }

    func perform() async throws -> some IntentResult {
        guard let id = UUID(uuidString: taskID) else { return .result() }
        let tasks = TaskRepository.toggle(taskID: id, dayKey: dayKey)
        TaskReminders.clear(taskID: id, dayKey: dayKey)
        await TaskReminders.reschedule(tasks: tasks)
        WidgetCenter.shared.reloadAllTimelines()
        await MainActor.run {
            NotificationCenter.default.post(name: .tasksChangedExternally, object: nil)
        }
        return .result()
    }
}
