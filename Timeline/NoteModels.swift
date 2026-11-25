import Foundation
import Observation
import PencilKit

// MARK: - Model

/// A handwritten note: one or more pages of ink, shapes, connectors and refined text.
struct Note: Codable, Identifiable, Hashable {
    var id = UUID()
    var title = ""
    /// Typed text made from the handwriting ("Convert to text"), editable.
    var text = ""
    var pinned = false
    var createdAt = Date()
    var updatedAt = Date()
    var pages: [NotePage] = [NotePage()]

    var isEmpty: Bool {
        title.trimmingCharacters(in: .whitespaces).isEmpty
            && text.trimmingCharacters(in: .whitespaces).isEmpty
            && pages.allSatisfy(\.isEmpty)
    }

    var displayTitle: String {
        let t = title.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Untitled note" : t
    }
}

struct NotePage: Codable, Identifiable, Hashable {
    var id = UUID()
    /// `PKDrawing.dataRepresentation()`.
    var drawing = Data()
    var shapes: [BoardShape] = []
    var connectors: [BoardConnector] = []
    var texts: [BoardText] = []
    /// Size of the canvas the page was last edited on, for thumbnails.
    var canvasSize = CGSize(width: 700, height: 900)

    var pkDrawing: PKDrawing {
        get { (try? PKDrawing(data: drawing)) ?? PKDrawing() }
        set { drawing = newValue.strokes.isEmpty ? Data() : newValue.dataRepresentation() }
    }

    var isEmpty: Bool { drawing.isEmpty && shapes.isEmpty && texts.isEmpty }
}

enum ShapeKind: String, Codable, CaseIterable, Identifiable {
    case rectangle, rounded, ellipse, diamond, triangle, parallelogram

    var id: String { rawValue }
    var label: String {
        switch self {
        case .rectangle: "Rectangle"
        case .rounded: "Rounded"
        case .ellipse: "Oval"
        case .diamond: "Decision"
        case .triangle: "Triangle"
        case .parallelogram: "Input / Output"
        }
    }
    var symbol: String {
        switch self {
        case .rectangle: "rectangle"
        case .rounded: "rectangle.roundedtop"
        case .ellipse: "oval"
        case .diamond: "diamond"
        case .triangle: "triangle"
        case .parallelogram: "rhombus"
        }
    }
}

struct BoardShape: Codable, Identifiable, Hashable {
    var id = UUID()
    var kind: ShapeKind
    var center: CGPoint
    var size: CGSize
    var ink: Int = ScribbleInk.violet.rawValue
    var label = ""

    var frame: CGRect {
        CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2, width: size.width, height: size.height)
    }
}

/// An arrow from one shape to another; it follows the shapes when they move.
struct BoardConnector: Codable, Identifiable, Hashable {
    var id = UUID()
    var from: UUID
    var to: UUID
    var ink: Int = ScribbleInk.ink.rawValue
}

/// Handwriting turned into neat text ("Refine handwriting").
struct BoardText: Codable, Identifiable, Hashable {
    var id = UUID()
    var text: String
    var origin: CGPoint
    var fontSize: CGFloat
    var ink: Int = ScribbleInk.ink.rawValue
}

// MARK: - Store

/// Notes live one file each in a "Notes" folder next to tasks.json.
@Observable
final class NoteStore {
    private(set) var notes: [Note] = []
    /// Called after every local change, so sync can push it.
    @ObservationIgnored var onChange: (() -> Void)?

    init() { reload() }

    static var folder: URL {
        let url = TaskRepository.fileURL.deletingLastPathComponent().appendingPathComponent("Notes")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func url(for id: UUID) -> URL { folder.appendingPathComponent("\(id.uuidString).note") }

    /// Pinned first, then most recently edited.
    var sorted: [Note] {
        notes.sorted {
            if $0.pinned != $1.pinned { return $0.pinned }
            return $0.updatedAt > $1.updatedAt
        }
    }

    func note(id: UUID) -> Note? { notes.first { $0.id == id } }

    func reload() {
        let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
        let loaded = files.filter { $0.pathExtension == "note" }.compactMap { url in
            (try? Data(contentsOf: url)).flatMap { try? TaskRepository.decoder.decode(Note.self, from: $0) }
        }
        // A note opened but never written in (e.g. the app was closed) is not kept.
        for note in loaded where note.isEmpty { try? FileManager.default.removeItem(at: Self.url(for: note.id)) }
        notes = loaded.filter { !$0.isEmpty }
    }

    /// Empty notes are only kept once they have something in them.
    func save(_ note: Note) {
        if note.isEmpty, !notes.contains(where: { $0.id == note.id }) { return }
        var note = note
        if let old = notes.first(where: { $0.id == note.id }) {
            var unchanged = note
            unchanged.updatedAt = old.updatedAt
            guard old != unchanged else { return }
        }
        // Always stamped, so a note started before a sync is still newer than that sync.
        note.updatedAt = .now
        if let i = notes.firstIndex(where: { $0.id == note.id }) { notes[i] = note } else { notes.append(note) }
        write(note)
        onChange?()
    }

    func delete(_ id: UUID) {
        guard notes.contains(where: { $0.id == id }) else {
            try? FileManager.default.removeItem(at: Self.url(for: id))
            return
        }
        notes.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: Self.url(for: id))
        SyncState.update { $0.noteTombstones[id] = .now }
        onChange?()
    }

    // MARK: From sync (not stamped as local edits)

    func applyRemote(_ note: Note) {
        if let i = notes.firstIndex(where: { $0.id == note.id }) { notes[i] = note } else { notes.append(note) }
        write(note)
    }

    func removeRemote(_ id: UUID) {
        notes.removeAll { $0.id == id }
        try? FileManager.default.removeItem(at: Self.url(for: id))
    }

    private func write(_ note: Note) {
        if let data = try? TaskRepository.encoder.encode(note) {
            try? data.write(to: Self.url(for: note.id), options: .atomic)
        }
    }

    func togglePin(_ id: UUID) {
        guard var note = note(id: id) else { return }
        note.pinned.toggle()
        save(note)
    }
}
