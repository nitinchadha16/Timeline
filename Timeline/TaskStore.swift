import Foundation
import Observation
import WidgetKit

@Observable
final class TaskStore {
    private(set) var tasks: [TaskItem] = []

    enum SyncStatus: Equatable { case off, idle, syncing, failed(String) }
    private(set) var syncStatus: SyncStatus = SyncService.configured == nil ? .off : .idle
    private(set) var lastSyncAt: Date? = SyncState.load().lastSyncAt
    private var isSyncing = false
    private var syncAgain = false
    private var debounce: Task<Void, Never>?
    /// Notes ride along with every sync.
    @ObservationIgnored weak var noteStore: NoteStore?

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

    var openInboxCount: Int { tasks.inbox.filter { !$0.isInboxCompleted }.count }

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
        DrawingStore.delete(id, markDirty: false)
        SyncState.update {
            $0.tombstones[id] = .now
            $0.dirtyDrawings.remove(id)
            $0.drawingStamps[id] = nil
        }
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
        scheduleSync()
    }

    /// Saves tasks that came from the sheet without re-stamping them as local edits.
    private func persistMerged() {
        TaskRepository.save(tasks, stamp: false)
        WidgetCenter.shared.reloadAllTimelines()
        let snapshot = tasks
        Task { await TaskReminders.reschedule(tasks: snapshot) }
    }
}

// MARK: - Google Sheet sync

extension TaskStore {
    var isSyncConfigured: Bool { SyncService.configured != nil }

    /// Coalesces bursts of edits into one sync a moment later.
    func scheduleSync(after delay: Duration = .seconds(2)) {
        guard isSyncConfigured else { return }
        debounce?.cancel()
        debounce = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await sync()
        }
    }

    /// Pushes local changes and pulls everyone else's. Safe to call at any time; overlapping calls
    /// run once more after the current one instead of in parallel.
    func sync() async {
        guard let service = SyncService.configured else {
            syncStatus = .off
            return
        }
        if isSyncing {
            syncAgain = true
            return
        }
        isSyncing = true
        syncStatus = .syncing
        defer { isSyncing = false }
        repeat {
            syncAgain = false
            do {
                try await runSync(service)
                syncStatus = .idle
            } catch {
                syncStatus = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
                return
            }
        } while syncAgain
    }

    /// First connection to a sheet. `replaceLocal` drops this device's tasks in favour of the sheet's;
    /// otherwise everything here is uploaded and merged with what the sheet has.
    func connectSync(replaceLocal: Bool) async {
        var state = SyncState()
        if replaceLocal {
            for task in tasks { DrawingStore.delete(task.id, markDirty: false) }
            tasks = []
            persistMerged()
            for note in noteStore?.notes ?? [] { noteStore?.removeRemote(note.id) }
        } else {
            state.dirtyDrawings = Set(tasks.map(\.id).filter { DrawingStore.load($0) != nil })
        }
        state.save()
        await sync()
    }

    func disconnectSync() {
        debounce?.cancel()
        UserDefaults.standard.removeObject(forKey: SettingsKey.syncURL)
        Keychain.set("", for: Keychain.syncTokenKey)
        SyncState().save()
        lastSyncAt = nil
        syncStatus = .off
    }

    private func runSync(_ service: SyncService) async throws {
        // Pick up edits made by widgets or reminder actions in other processes.
        reload()
        let state = SyncState.load()
        let started = Date()
        let pushed = tasks.filter { $0.updatedAt > state.lastPushAt }
        let sentTombstones = state.tombstones
        let rows = try await service.sync(
            changes: pushed.map(\.sheetRow),
            deletes: sentTombstones.map { ["id": $0.key.uuidString, "deletedAt": ISODate.string($0.value)] })

        // Merge: newest updatedAt wins. `tasks` may have changed while the request was in flight.
        let pushedIDs = Set(pushed.map(\.id))
        var remoteIDs = Set<UUID>()
        var merged = Dictionary(tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var added: [UUID] = []
        var removed: [UUID] = []
        let freshTombstones = SyncState.load().tombstones
        for row in rows {
            guard let id = row["id"].flatMap(UUID.init(uuidString:)) else { continue }
            remoteIDs.insert(id)
            let remoteTime = row["updatedAt"].flatMap(ISODate.date) ?? .distantPast
            if row["deleted"]?.uppercased() == "TRUE" {
                if let local = merged[id], local.updatedAt <= remoteTime {
                    merged[id] = nil
                    removed.append(id)
                }
                continue
            }
            guard freshTombstones[id] == nil, let remote = TaskItem(sheetRow: row) else { continue }
            if let local = merged[id] {
                if remote.updatedAt > local.updatedAt { merged[id] = remote }
            } else {
                merged[id] = remote
                added.append(id)
            }
        }
        // Rows removed from the sheet by hand: drop local copies that were already synced and not edited since.
        for task in tasks where !remoteIDs.contains(task.id) && !pushedIDs.contains(task.id)
            && task.updatedAt <= state.lastPushAt {
            merged[task.id] = nil
            removed.append(task.id)
        }
        let updated = tasks.compactMap { merged[$0.id] } + added.compactMap { merged[$0] }
        if updated != tasks {
            tasks = updated
            persistMerged()
        }
        for id in removed { DrawingStore.delete(id, markDirty: false) }

        SyncState.update {
            $0.lastPushAt = started
            for (id, date) in sentTombstones where $0.tombstones[id] == date { $0.tombstones[id] = nil }
            for id in removed { $0.drawingStamps[id] = nil; $0.dirtyDrawings.remove(id) }
        }

        try await syncDrawings(service, rows: rows)
        if let noteStore { try await syncNotes(service, store: noteStore) }

        let now = Date()
        SyncState.update { $0.lastSyncAt = now }
        lastSyncAt = now
    }

    /// Same rules as tasks: newest `updatedAt` wins, deletions travel as tombstones. Only notes
    /// that changed are downloaded.
    private func syncNotes(_ service: SyncService, store: NoteStore) async throws {
        let state = SyncState.load()
        let started = Date()
        // Once after updating: upload every note again so it carries page pictures for the web app.
        // Its time is nudged by a millisecond so the sheet accepts it as newer.
        let backfill = !UserDefaults.standard.bool(forKey: Self.notePreviewsKey)
        let changed = store.notes.filter { $0.updatedAt > state.notesLastPushAt }
        let pushed = backfill ? store.notes : changed
        let changedIDs = Set(changed.map(\.id))
        let sentTombstones = state.noteTombstones
        let rows = try await service.syncNotes(
            changes: pushed.map { note in
                var row = note.sheetRow
                if !changedIDs.contains(note.id) {
                    row["updatedAt"] = ISODate.string(note.updatedAt.addingTimeInterval(0.001))
                }
                row["content"] = note.syncContent
                return row
            },
            deletes: sentTombstones.map { ["id": $0.key.uuidString, "deletedAt": ISODate.string($0.value)] })

        let pushedIDs = Set(pushed.map(\.id))
        var remoteIDs = Set<UUID>()
        let freshTombstones = SyncState.load().noteTombstones
        for row in rows {
            guard let id = row["id"].flatMap(UUID.init(uuidString:)) else { continue }
            remoteIDs.insert(id)
            let remoteTime = row["updatedAt"].flatMap(ISODate.date) ?? .distantPast
            let local = store.note(id: id)
            if row["deleted"]?.uppercased() == "TRUE" {
                if let local, local.updatedAt <= remoteTime { store.removeRemote(id) }
                continue
            }
            guard freshTombstones[id] == nil else { continue }
            if let local, local.updatedAt >= remoteTime { continue }
            let content = try await service.noteContent(id: id)
            // The note may have been edited while downloading; the local edit wins then.
            if let current = store.note(id: id), current.updatedAt > remoteTime { continue }
            if let note = Note(content: content, row: row) {
                store.applyRemote(note)
            } else if content.isEmpty {
                // A row typed into the sheet by hand: a text-only note.
                var note = local ?? Note(id: id)
                note.title = row["title"] ?? note.title
                note.text = row["text"] ?? note.text
                note.pinned = ["true", "yes", "1"].contains(row["pinned"]?.lowercased() ?? "")
                note.updatedAt = remoteTime
                if !note.isEmpty { store.applyRemote(note) }
            }
        }
        // Rows removed from the sheet by hand.
        for note in store.notes where !remoteIDs.contains(note.id) && !pushedIDs.contains(note.id)
            && note.updatedAt <= state.notesLastPushAt {
            store.removeRemote(note.id)
        }
        if backfill { UserDefaults.standard.set(true, forKey: Self.notePreviewsKey) }
        SyncState.update {
            $0.notesLastPushAt = started
            for (id, date) in sentTombstones where $0.noteTombstones[id] == date { $0.noteTombstones[id] = nil }
        }
    }

    private static let notePreviewsKey = "notePreviewsUploaded"

    private func syncDrawings(_ service: SyncService, rows: [SheetRow]) async throws {
        let live = Set(tasks.map(\.id))
        let state = SyncState.load()

        for id in state.dirtyDrawings {
            guard live.contains(id) else {
                SyncState.update { $0.dirtyDrawings.remove(id) }
                continue
            }
            let data = DrawingStore.data(for: id)?.base64EncodedString() ?? ""
            let stamp = Date()
            try await service.putDrawing(id: id, data: data, updatedAt: stamp)
            SyncState.update {
                $0.dirtyDrawings.remove(id)
                $0.drawingStamps[id] = stamp
            }
        }

        for row in rows where row["deleted"]?.uppercased() != "TRUE" {
            guard let id = row["id"].flatMap(UUID.init(uuidString:)), live.contains(id),
                  let remoteStamp = row["drawingUpdatedAt"].flatMap(ISODate.date) else { continue }
            let current = SyncState.load()
            if current.dirtyDrawings.contains(id) { continue }
            if let seen = current.drawingStamps[id], seen >= remoteStamp { continue }
            let encoded = try await service.drawing(id: id)
            if let data = Data(base64Encoded: encoded), !data.isEmpty {
                DrawingStore.write(data, for: id)
            } else {
                DrawingStore.delete(id, markDirty: false)
            }
            SyncState.update { $0.drawingStamps[id] = remoteStamp }
        }
    }
}
