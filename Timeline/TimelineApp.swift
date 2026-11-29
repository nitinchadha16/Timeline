import SwiftUI
import UserNotifications
import WidgetKit

@main
struct TimelineApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var store = TaskStore()
    @State private var noteStore = NoteStore()
    @AppStorage(SettingsKey.appearance) private var appearance: AppearanceMode = .system
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(noteStore)
                .preferredColorScheme(appearance.colorScheme)
                .onReceive(NotificationCenter.default.publisher(for: .tasksChangedExternally)) { _ in
                    store.reload()
                    store.scheduleSync()
                }
                .onChange(of: scenePhase, initial: true) { _, phase in
                    guard phase == .active else { return }
                    if store.noteStore == nil {
                        store.noteStore = noteStore
                        noteStore.onChange = { [store] in store.scheduleSync() }
                    }
                    store.reload()
                    let tasks = store.tasks
                    Task {
                        await TaskReminders.requestAuthorization()
                        await TaskReminders.reschedule(tasks: tasks)
                    }
                    Task { await store.sync() }
                }
        }
    }
}

/// Handles the actions on a task reminder (Mark as Completed / Open / Remind in 1 hour / Remind me tomorrow).
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        TaskReminders.registerCategories()
        ReminderSound.installSharedCopies()
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// Show reminders as banners even while the app is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async
        -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        guard let idString = info[TaskReminders.taskIDKey] as? String,
              let taskID = UUID(uuidString: idString),
              let dayKey = info[TaskReminders.dayKeyKey] as? String else { return }

        switch response.actionIdentifier {
        case TaskReminders.completeAction:
            await TaskReminders.complete(taskID: taskID, dayKey: dayKey)
        case TaskReminders.snoozeHourAction:
            await TaskReminders.snooze(taskID: taskID, dayKey: dayKey, by: .oneHour)
        case TaskReminders.snoozeTomorrowAction:
            await TaskReminders.snooze(taskID: taskID, dayKey: dayKey, by: .tomorrow)
        default:
            return // Open / tap: the system brings the app forward.
        }
        // Remove it from the Lock Screen / Notification Center and refresh everything.
        center.removeDeliveredNotifications(withIdentifiers: [response.notification.request.identifier])
        WidgetCenter.shared.reloadAllTimelines()
        await MainActor.run {
            NotificationCenter.default.post(name: .tasksChangedExternally, object: nil)
        }
    }
}
