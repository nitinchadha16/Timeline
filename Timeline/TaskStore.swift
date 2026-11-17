import Foundation
import Observation
import WidgetKit

@Observable
final class TaskStore {
    private(set) var tasks: [TaskItem] = []

    init() {
        if TaskRepository.hasStore {
            tasks = TaskRepository.load()
        } else {
            tasks = SampleData.make()
            TaskRepository.save(tasks)
        }
    }

    /// Re-reads the file (picks up changes made from widgets / notification actions).
    func reload() {
        tasks = TaskRepository.load()
    }

    // MARK: Queries

    func occurrences(on day: Date) -> [Occurrence] { tasks.occurrences(on: day) }

    var inbox: [TaskItem] {
        tasks.inbox.sorted {
            if $0.priority != $1.priority { return $0.priority > $1.priority }
            return $0.createdAt > $1.createdAt
        }
    }

    var openInboxCount: Int { tasks.inbox.filter { !$0.isCompleted(on: nil) }.count }

    func task(id: UUID) -> TaskItem? { tasks.first { $0.id == id } }

    // MARK: Mutations

    func upsert(_ task: TaskItem) {
        if let i = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[i] = task
        } else {
            tasks.append(task)
        }
        persist()
    }

    func delete(_ id: UUID) {
        tasks.removeAll { $0.id == id }
        persist()
    }

    func toggle(_ id: UUID, on day: Date?) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        let key = tasks[i].completionKey(for: day)
        if tasks[i].completedKeys.contains(key) {
            tasks[i].completedKeys.remove(key)
        } else {
            tasks[i].completedKeys.insert(key)
            TaskReminders.clear(taskID: id, dayKey: key)
        }
        persist()
    }

    func toggleSubtask(_ subtaskID: UUID, of taskID: UUID) {
        guard let i = tasks.firstIndex(where: { $0.id == taskID }),
              let j = tasks[i].subtasks.firstIndex(where: { $0.id == subtaskID }) else { return }
        tasks[i].subtasks[j].isDone.toggle()
        persist()
    }

    func quickAdd(title: String) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        upsert(TaskItem(title: trimmed))
    }

    func moveToInbox(_ id: UUID) {
        guard var task = task(id: id) else { return }
        task.start = nil
        task.isAllDay = false
        task.repeatRule = .never
        task.completedKeys = []
        upsert(task)
    }

    private func persist() {
        TaskRepository.save(tasks)
        WidgetCenter.shared.reloadAllTimelines()
        let snapshot = tasks
        Task { await TaskReminders.reschedule(tasks: snapshot) }
    }
}
