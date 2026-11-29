import Foundation
import Security
import SwiftUI

enum SyncError: LocalizedError {
    case notConfigured
    case server(String)
    case badResponse

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Add your Apps Script URL and token in Settings."
        case .server(let m): m
        case .badResponse: "Unexpected response from the Apps Script. Check the URL and that it's deployed as a web app."
        }
    }
}

/// A sheet row: every cell is text, keyed by the header names in AppsScript/Code.gs.
typealias SheetRow = [String: String]

/// Talks to the Google Apps Script web app bound to the user's spreadsheet.
struct SyncService {
    var endpoint: URL
    var token: String

    /// Where the connection is configured: URL in defaults, token in the Keychain.
    static var configured: SyncService? {
        guard let raw = UserDefaults.standard.string(forKey: SettingsKey.syncURL),
              let url = URL(string: raw.trimmingCharacters(in: .whitespaces)), url.scheme == "https",
              let token = Keychain.get(Keychain.syncTokenKey), !token.isEmpty else { return nil }
        return SyncService(endpoint: url, token: token)
    }

    /// Checks the URL and token; returns how many live tasks the sheet holds.
    func ping() async throws -> Int {
        let res: PingResponse = try await get(["action": "ping"])
        return res.taskCount ?? 0
    }

    func sync(changes: [SheetRow], deletes: [SheetRow]) async throws -> [SheetRow] {
        let res: SyncResponse = try await post(["action": "sync", "changes": changes, "deletes": deletes])
        return res.rows ?? []
    }

    /// Empty `data` removes the drawing.
    func putDrawing(id: UUID, data: String, updatedAt: Date) async throws {
        let _: Empty = try await post(["action": "putDrawing", "id": id.uuidString,
                                       "data": data, "updatedAt": ISODate.string(updatedAt)])
    }

    func drawing(id: UUID) async throws -> String {
        let res: DrawingResponse = try await get(["action": "drawing", "id": id.uuidString])
        return res.data ?? ""
    }

    /// Notes: rows go to the "Notes" tab, each change's `content` (the whole note) to Drive.
    func syncNotes(changes: [SheetRow], deletes: [SheetRow]) async throws -> [SheetRow] {
        do {
            let res: SyncResponse = try await post(["action": "syncNotes", "changes": changes, "deletes": deletes])
            return res.rows ?? []
        } catch SyncError.server(let message) where message.contains("Unknown action") {
            throw SyncError.server("Tasks synced. To sync notes too, update the Apps Script with the new Code.gs and deploy a new version.")
        }
    }

    /// The whole note (base64 JSON) as last uploaded.
    func noteContent(id: UUID) async throws -> String {
        let res: DrawingResponse = try await get(["action": "noteContent", "id": id.uuidString])
        return res.data ?? ""
    }

    // MARK: Transport

    private func get<T: Decodable & ServerReply>(_ query: [String: String]) async throws -> T {
        var comps = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        comps.queryItems = [URLQueryItem(name: "token", value: token)]
            + query.map { URLQueryItem(name: $0.key, value: $0.value) }
        var req = URLRequest(url: comps.url!)
        req.timeoutInterval = 60
        return try await send(req)
    }

    private func post<T: Decodable & ServerReply>(_ body: [String: Any]) async throws -> T {
        var req = URLRequest(url: endpoint)
        req.httpMethod = "POST"
        req.timeoutInterval = 90
        // text/plain avoids a CORS preflight; Apps Script reads the raw body.
        req.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        var payload = body
        payload["token"] = token
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)
        return try await send(req)
    }

    private func send<T: Decodable & ServerReply>(_ req: URLRequest) async throws -> T {
        let (data, _) = try await URLSession.shared.data(for: req)
        let res: T
        do { res = try JSONDecoder().decode(T.self, from: data) } catch { throw SyncError.badResponse }
        guard res.ok else { throw SyncError.server(res.error ?? "Unknown error") }
        return res
    }
}

private protocol ServerReply {
    var ok: Bool { get }
    var error: String? { get }
}

private struct Empty: Decodable, ServerReply { var ok: Bool; var error: String? }
private struct PingResponse: Decodable, ServerReply { var ok: Bool; var error: String?; var taskCount: Int? }
private struct SyncResponse: Decodable, ServerReply { var ok: Bool; var error: String?; var rows: [SheetRow]? }
private struct DrawingResponse: Decodable, ServerReply { var ok: Bool; var error: String?; var data: String? }

// MARK: - Task ↔ row

extension TaskItem {
    var sheetRow: SheetRow {
        func json<T: Encodable>(_ value: T) -> String {
            (try? TaskRepository.encoder.encode(value)).flatMap { String(data: $0, encoding: .utf8) } ?? ""
        }
        return [
            "id": id.uuidString,
            "title": title,
            "notes": notes,
            "kind": kind.rawValue,
            "category": category.rawValue,
            "priority": String(priority.rawValue),
            "start": start.map(ISODate.string) ?? "",
            "isAllDay": isAllDay ? "TRUE" : "FALSE",
            "durationMinutes": String(durationMinutes),
            "reminderEnabled": reminderEnabled ? "TRUE" : "FALSE",
            "repeat": repeatRule.isRepeating ? json(repeatRule) : "",
            "location": location,
            "subtasks": subtasks.isEmpty ? "" : json(subtasks),
            "completedKeys": completedKeys.isEmpty ? "" : json(completedKeys.sorted()),
            "createdAt": ISODate.string(createdAt),
            "updatedAt": ISODate.string(updatedAt),
        ]
    }

    /// Lenient: cells edited by hand fall back to defaults instead of dropping the task.
    init?(sheetRow r: SheetRow) {
        guard let id = r["id"].flatMap(UUID.init(uuidString:)) else { return nil }
        func json<T: Decodable>(_ key: String, _ type: T.Type) -> T? {
            guard let s = r[key], !s.isEmpty, let d = s.data(using: .utf8) else { return nil }
            return try? TaskRepository.decoder.decode(T.self, from: d)
        }
        func bool(_ key: String, _ fallback: Bool) -> Bool {
            switch r[key]?.lowercased() {
            case "true", "yes", "1": true
            case "false", "no", "0": false
            default: fallback
            }
        }
        let created = r["createdAt"].flatMap(ISODate.date) ?? Date()
        self.init(id: id,
                  title: r["title"] ?? "",
                  notes: r["notes"] ?? "",
                  kind: r["kind"].flatMap(TaskKind.init(rawValue:)) ?? .task,
                  category: r["category"].flatMap { TaskCategory(rawValue: $0.lowercased()) } ?? .work,
                  priority: r["priority"].flatMap(Int.init).flatMap(TaskPriority.init(rawValue:)) ?? .none,
                  start: r["start"].flatMap(ISODate.date),
                  isAllDay: bool("isAllDay", false),
                  reminderEnabled: bool("reminderEnabled", true),
                  durationMinutes: r["durationMinutes"].flatMap(Int.init).map { min(max($0, 5), 720) } ?? 30,
                  repeatRule: json("repeat", RepeatRule.self) ?? .never,
                  location: r["location"] ?? "",
                  subtasks: json("subtasks", [Subtask].self) ?? [],
                  completedKeys: Set(json("completedKeys", [String].self) ?? []),
                  createdAt: created)
        updatedAt = r["updatedAt"].flatMap(ISODate.date) ?? created
    }
}

// MARK: - Note ↔ row

extension Note {
    /// A sheet cell holds at most 50,000 characters.
    static let sheetTextLimit = 45_000

    /// Readable columns for the sheet; the full note travels as `content`.
    var sheetRow: SheetRow {
        [
            "id": id.uuidString,
            "title": title,
            "text": String(text.prefix(Self.sheetTextLimit)),
            "pinned": pinned ? "TRUE" : "FALSE",
            "pages": String(pages.count),
            "createdAt": ISODate.string(createdAt),
            "updatedAt": ISODate.string(updatedAt),
        ]
    }

    /// The whole note as base64 JSON, plus `previews`: a JPEG (base64) of each page as it looks
    /// in the app, so the web app can show handwriting it can't decode. The app ignores
    /// `previews` when it reads a note back.
    var syncContent: String {
        guard let data = try? TaskRepository.encoder.encode(self) else { return "" }
        guard var object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            return data.base64EncodedString()
        }
        object["previews"] = pages.map { NotePreview.jpegBase64(of: $0) ?? "" }
        let full = (try? JSONSerialization.data(withJSONObject: object)) ?? data
        return full.base64EncodedString()
    }

    /// The uploaded note, with title, text and pin taken from the row so edits made in the
    /// sheet win (text only when the cell holds all of it).
    init?(content: String, row: SheetRow) {
        guard let data = Data(base64Encoded: content),
              var note = try? TaskRepository.decoder.decode(Note.self, from: data) else { return nil }
        if let title = row["title"] { note.title = title }
        if let text = row["text"], text.count < Self.sheetTextLimit { note.text = text }
        if let pinned = row["pinned"]?.lowercased() { note.pinned = ["true", "yes", "1"].contains(pinned) }
        if let updated = row["updatedAt"].flatMap(ISODate.date) { note.updatedAt = updated }
        self = note
    }
}

// MARK: - Keychain

/// Minimal Keychain wrapper for the Apps Script token.
enum Keychain {
    static let syncTokenKey = "syncToken"
    private static let service = "com.nitinchadha.Timeline"

    static func get(_ key: String) -> String? {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: key,
                                kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    static func set(_ value: String, for key: String) {
        let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                   kSecAttrService as String: service,
                                   kSecAttrAccount as String: key]
        SecItemDelete(base as CFDictionary)
        guard !value.isEmpty else { return }
        var add = base
        add[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(add as CFDictionary, nil)
    }
}

/// A picture of one note page for the web app: ink, shapes and refined text in light colors on white.
enum NotePreview {
    static func jpegBase64(of page: NotePage) -> String? {
        guard !page.isEmpty, page.canvasSize.width > 1, page.canvasSize.height > 1 else { return nil }
        let size = page.canvasSize
        let view = PageThumbnail(page: page)
            .frame(width: size.width, height: size.height)
            .background(Color.white)
            .environment(\.colorScheme, .light)
        let renderer = ImageRenderer(content: view)
        renderer.scale = 1.5
        return renderer.uiImage?.jpegData(compressionQuality: 0.72)?.base64EncodedString()
    }
}
