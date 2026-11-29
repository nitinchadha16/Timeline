import PhotosUI
import SwiftUI
import VisionKit

// MARK: - Scan sheet

struct CalendarScanView: View {
    @Environment(TaskStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var photo: PhotosPickerItem?
    @State private var showCamera = false
    @State private var image: UIImage?
    @State private var reading = false
    @State private var day = Calendar.current.startOfDay(for: .now)
    @State private var meetings: [ScannedMeeting] = []
    @State private var scanned = false
    /// Meetings that match one already on the timeline (same start, similar title).
    @State private var alreadyScheduled: Set<UUID> = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !scanned {
                        intro
                    } else if meetings.isEmpty {
                        nothingFound
                    } else {
                        review
                    }
                }
                .padding(20)
            }
            .scrollIndicators(.hidden)
            .background(Theme.canvas)
            .navigationTitle("Scan Teams calendar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }
                }
                if scanned, !meetings.isEmpty {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Add", systemImage: "checkmark", action: add)
                            .disabled(!meetings.contains(where: \.include))
                    }
                }
            }
            .overlay {
                if reading {
                    ProgressView("Reading calendar…")
                        .padding(24)
                        .background(RoundedRectangle(cornerRadius: 18).fill(Theme.surface1))
                }
            }
        }
        .tint(Theme.violetSoft)
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let ui = UIImage(data: data) {
                    await read(ui)
                }
                photo = nil
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            DocumentCamera { ui in
                showCamera = false
                if let ui { Task { await read(ui) } }
            }
            .ignoresSafeArea()
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 14) {
            Image(systemName: "calendar.badge.plus").font(.system(size: 36)).foregroundStyle(Theme.violetSoft)
            Text("Add meetings from Microsoft Teams")
                .font(Theme.display(20, 650)).foregroundStyle(Theme.textPrimary)
            Text("Photograph your Teams calendar or pick a screenshot. The day or agenda view works best. Text is read on this device, and you can review everything before it's added.")
                .font(Theme.body(14)).foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            sourceButtons
        }
    }

    private var sourceButtons: some View {
        HStack(spacing: 12) {
            Button { showCamera = true } label: {
                Label("Camera", systemImage: "camera.fill").frame(maxWidth: .infinity).frame(height: 44)
            }
            .buttonStyle(.borderedProminent).tint(Theme.violet)
            .disabled(!VNDocumentCameraViewController.isSupported)
            PhotosPicker(selection: $photo, matching: .images) {
                Label("Photo", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity).frame(height: 44)
            }
            .buttonStyle(.bordered)
        }
        .font(Theme.body(15, 700))
    }

    private var nothingFound: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("No meetings found", systemImage: "exclamationmark.magnifyingglass")
                .font(Theme.display(18, 600)).foregroundStyle(Theme.textPrimary)
            Text("Try the Teams day or agenda view, with times and titles clearly visible, and crop out other windows.")
                .font(Theme.body(14)).foregroundStyle(Theme.textSecondary)
            sourceButtons
        }
    }

    private var review: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let image {
                Image(uiImage: image).resizable().scaledToFit()
                    .frame(maxHeight: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
            }
            DatePicker("Day", selection: $day, displayedComponents: .date)
                .font(Theme.body(15, 650))
                .tint(Theme.violet)
                .onChange(of: day) { markAlreadyScheduled() }
            Text("\(meetings.filter(\.include).count) of \(meetings.count) meetings selected")
                .font(Theme.body(12, 700)).foregroundStyle(Theme.textSecondary)
            ForEach($meetings) { $m in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Toggle("", isOn: $m.include).labelsHidden().tint(Theme.violet)
                        TextField("Title", text: $m.title, axis: .vertical)
                            .font(Theme.body(15, 650))
                            .foregroundStyle(Theme.textPrimary)
                    }
                    if alreadyScheduled.contains(m.id) {
                        Label("Already on your timeline", systemImage: "checkmark.circle")
                            .font(Theme.body(12, 700))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    HStack {
                        DatePicker("Start", selection: $m.start, displayedComponents: .hourAndMinute)
                            .labelsHidden()
                        Spacer()
                        Stepper(value: $m.duration, in: 5...480, step: 5) {
                            Text(DurationFormat.short(m.duration)).font(Theme.body(14, 650)).monospacedDigit()
                        }
                        .fixedSize()
                    }
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Theme.surface1))
                .opacity(m.include ? 1 : 0.5)
            }
            sourceButtons
        }
    }

    private func read(_ ui: UIImage) async {
        reading = true
        defer { reading = false }
        // Upright, at 1 pixel per point, and no larger than Vision needs.
        let longest = max(ui.size.width, ui.size.height)
        let scale = min(1, 3000 / max(longest, 1))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let size = CGSize(width: (ui.size.width * scale).rounded(), height: (ui.size.height * scale).rounded())
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            ui.draw(in: CGRect(origin: .zero, size: size))
        }
        image = upright
        guard let cg = upright.cgImage else { return }
        let result = await Task.detached(priority: .userInitiated) {
            CalendarScanParser.parse(HandwritingRecognizer.observations(in: cg, correct: true), image: cg)
        }.value
        if let d = result.day { day = d }
        meetings = result.meetings
        markAlreadyScheduled()
        scanned = true
    }

    /// Meetings already on the timeline at the same time with a ≥75% similar title start
    /// unselected (they can still be switched on).
    private func markAlreadyScheduled() {
        let cal = Calendar.current
        let existing = store.occurrences(on: day)
        var found = Set<UUID>()
        for i in meetings.indices {
            let t = cal.dateComponents([.hour, .minute], from: meetings[i].start)
            guard let start = cal.date(bySettingHour: t.hour ?? 9, minute: t.minute ?? 0, second: 0, of: day) else { continue }
            let match = existing.contains { o in
                abs(o.start.timeIntervalSince(start)) < 60
                    && TitleSimilarity.score(o.task.title, meetings[i].title) >= 0.75
            }
            if match { found.insert(meetings[i].id) }
            // Re-evaluated when the day changes: matches go off, former matches come back on.
            if match != alreadyScheduled.contains(meetings[i].id) || !scanned { meetings[i].include = !match }
        }
        alreadyScheduled = found
    }

    private func add() {
        let cal = Calendar.current
        for m in meetings where m.include && !m.title.trimmingCharacters(in: .whitespaces).isEmpty {
            let t = cal.dateComponents([.hour, .minute], from: m.start)
            guard let start = cal.date(bySettingHour: t.hour ?? 9, minute: t.minute ?? 0, second: 0, of: day) else { continue }
            let duplicate = store.tasks.contains { $0.title == m.title && $0.start == start }
            guard !duplicate else { continue }
            store.upsert(TaskItem(title: m.title, kind: .meeting, category: .meeting, start: start,
                                  durationMinutes: m.duration))
        }
        dismiss()
    }
}

/// How alike two meeting titles are, 0...1: the better of character-level similarity
/// (edit distance) and word overlap, ignoring case and punctuation.
nonisolated enum TitleSimilarity {
    static func score(_ a: String, _ b: String) -> Double {
        let x = normalize(a), y = normalize(b)
        guard !x.isEmpty, !y.isEmpty else { return 0 }
        if x == y { return 1 }
        let chars = 1 - Double(distance(Array(x), Array(y))) / Double(max(x.count, y.count))
        let wx = Set(x.split(separator: " ")), wy = Set(y.split(separator: " "))
        let words = Double(wx.intersection(wy).count) / Double(max(wx.count, wy.count))
        return max(chars, words)
    }

    private static func normalize(_ s: String) -> String {
        s.lowercased()
            .map { $0.isLetter || $0.isNumber ? $0 : " " }
            .reduce(into: "") { $0.append($1) }
            .split(separator: " ").joined(separator: " ")
    }

    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var prev = Array(0...b.count)
        for i in 1...a.count {
            var row = [i] + Array(repeating: 0, count: b.count)
            for j in 1...b.count {
                row[j] = min(prev[j] + 1, row[j - 1] + 1, prev[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))
            }
            prev = row
        }
        return prev[b.count]
    }
}

/// VisionKit's document camera: straightens and crops a photo of a screen or page.
private struct DocumentCamera: UIViewControllerRepresentable {
    var onFinish: (UIImage?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let vc = VNDocumentCameraViewController()
        vc.delegate = context.coordinator
        return vc
    }

    func updateUIViewController(_ vc: VNDocumentCameraViewController, context: Context) {}

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        var onFinish: (UIImage?) -> Void
        init(onFinish: @escaping (UIImage?) -> Void) { self.onFinish = onFinish }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController,
                                          didFinishWith scan: VNDocumentCameraScan) {
            onFinish(scan.pageCount > 0 ? scan.imageOfPage(at: 0) : nil)
        }

        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onFinish(nil) }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
            onFinish(nil)
        }
    }
}
