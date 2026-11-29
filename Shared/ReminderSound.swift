import Foundation
import UserNotifications

/// The sound task reminders play (Settings → Reminders). Besides the system default, five short
/// tones ship with the app (Reminder*.caf). Kept in the app group, so reminders scheduled from a
/// widget or a notification action use it too.
nonisolated enum ReminderSound: String, CaseIterable, Identifiable, Sendable {
    case standard, chime, bell, marimba, glass, pulse

    static let key = "reminderSound"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .standard: "Default"
        case .chime: "Chime"
        case .bell: "Bell"
        case .marimba: "Marimba"
        case .glass: "Glass"
        case .pulse: "Soft Pulse"
        }
    }

    var detail: String {
        switch self {
        case .standard: "The iOS notification sound"
        case .chime: "Three rising notes"
        case .bell: "A single warm bell"
        case .marimba: "Two quick wooden notes"
        case .glass: "A bright ping with an echo"
        case .pulse: "Two calm, low tones"
        }
    }

    var symbol: String {
        switch self {
        case .standard: "bell.badge"
        case .chime: "music.note.list"
        case .bell: "bell"
        case .marimba: "pianokeys"
        case .glass: "wineglass"
        case .pulse: "waveform"
        }
    }

    /// The bundled file, nil for the system default.
    var fileName: String? {
        self == .standard ? nil : "Reminder\(rawValue.prefix(1).uppercased() + rawValue.dropFirst()).caf"
    }

    var notificationSound: UNNotificationSound {
        guard let fileName else { return .default }
        return UNNotificationSound(named: UNNotificationSoundName(fileName))
    }

    static var defaults: UserDefaults { UserDefaults(suiteName: TaskRepository.appGroupID) ?? .standard }

    static var current: ReminderSound {
        defaults.string(forKey: key).flatMap(ReminderSound.init(rawValue:)) ?? .standard
    }

    /// Notification sounds are looked up in the app's bundle or in Library/Sounds of the app
    /// group. Copying the tones there lets reminders scheduled by the widget find them too.
    static func installSharedCopies() {
        guard let group = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: TaskRepository.appGroupID)
        else { return }
        let folder = group.appendingPathComponent("Library/Sounds", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for sound in allCases {
            guard let name = sound.fileName,
                  let source = Bundle.main.url(forResource: name, withExtension: nil) else { continue }
            let target = folder.appendingPathComponent(name)
            if !FileManager.default.fileExists(atPath: target.path) {
                try? FileManager.default.copyItem(at: source, to: target)
            }
        }
    }
}
