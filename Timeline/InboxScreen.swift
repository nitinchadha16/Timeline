import SwiftUI

struct InboxScreen: View {
    @Environment(TaskStore.self) private var store
    var onEdit: (TaskItem) -> Void
    /// Compact "Unscheduled Backlog" column beside the timeline in the iPad workspace.
    var isPanel = false
    var onSettings: (() -> Void)? = nil

    private enum Filter: Hashable { case all, highPriority, category(TaskCategory) }

    @State private var filter: Filter = .all
    @State private var draft = ""
    @State private var showCompleted = false
    @FocusState private var captureFocused: Bool

    var body: some View {
        let inbox = store.inbox
        let open = inbox.filter { !$0.isInboxCompleted && matches($0) }
        let completed = inbox.filter(\.isInboxCompleted)

        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header(count: inbox.filter { !$0.isInboxCompleted }.count)
                capture
                chips(inbox)

                if open.isEmpty {
                    empty
                } else {
                    Text("Tap Schedule to slot an item into your timeline")
                        .font(Theme.body(12, 600))
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 20)
                    LazyVStack(spacing: 12) {
                        ForEach(open) { task in
                            InboxCard(task: task, compact: isPanel, onEdit: onEdit)
                        }
                    }
                    .padding(.horizontal, 20)
                }

                if !completed.isEmpty {
                    Button {
                        withAnimation(.snappy) { showCompleted.toggle() }
                    } label: {
                        HStack {
                            Text("Completed \(completed.count)")
                            Image(systemName: "chevron.down").rotationEffect(.degrees(showCompleted ? 180 : 0))
                            Spacer()
                        }
                        .font(Theme.body(13, 700))
                        .foregroundStyle(Theme.textSecondary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 8)

                    if showCompleted {
                        LazyVStack(spacing: 12) {
                            ForEach(completed) { InboxCard(task: $0, compact: isPanel, onEdit: onEdit) }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
            .padding(.bottom, 24)
            .frame(maxWidth: isPanel ? .infinity : 760)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await store.sync() }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private func matches(_ task: TaskItem) -> Bool {
        switch filter {
        case .all: true
        case .highPriority: task.priority >= .high
        case .category(let c): task.category == c
        }
    }

    @ViewBuilder private func header(count: Int) -> some View {
        if isPanel {
            HStack(spacing: 10) {
                Image(systemName: "tray.full").foregroundStyle(Theme.violetSoft)
                Text("Backlog").font(Theme.display(20, 650)).foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text("\(count) PENDING")
                    .font(Theme.body(10, 800))
                    .foregroundStyle(Theme.cyanSoft)
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Capsule().fill(Theme.cyan.opacity(0.14)))
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
        } else {
            fullHeader(count: count)
        }
    }

    private func fullHeader(count: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Circle().fill(Theme.cyanSoft).frame(width: 10, height: 10)
                    .shadow(color: Theme.cyanSoft, radius: 6)
                Text("Timeline").font(Theme.display(24, 650)).foregroundStyle(Theme.textPrimary)
                Spacer()
            if let onSettings {
                Button(action: onSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Theme.surface2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
            }
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text("Inbox").font(Theme.display(34, 700)).foregroundStyle(Theme.textPrimary)
                HStack(spacing: 5) {
                    Circle().fill(Theme.cyanSoft).frame(width: 6, height: 6)
                    Text("\(count) UNSCHEDULED")
                }
                .font(Theme.body(11, 750))
                .foregroundStyle(Theme.cyanSoft)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(Theme.cyan.opacity(0.14)))
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }

    private var capture: some View {
        HStack(spacing: 10) {
            Image(systemName: "checklist").foregroundStyle(Theme.textSecondary)
            TextField("", text: $draft, prompt: Text("Capture an idea or task…").foregroundStyle(Theme.textTertiary))
                .font(Theme.body(15))
                .foregroundStyle(Theme.textPrimary)
                .focused($captureFocused)
                .submitLabel(.done)
                .onSubmit(submit)
            Button(action: submit) {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(draft.isEmpty ? Theme.textTertiary : .white)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(draft.isEmpty ? Theme.surface2 : Theme.violet))
            }
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.leading, 16).padding(.trailing, 7)
        .frame(height: 50)
        .background(Capsule().fill(Theme.surface1))
        .overlay(Capsule().strokeBorder(captureFocused ? Theme.violet : Theme.hairline,
                                        lineWidth: captureFocused ? 1.5 : 1))
        .padding(.horizontal, 20)
    }

    private func submit() {
        withAnimation(.snappy) { store.quickAdd(title: draft) }
        draft = ""
    }

    private func chips(_ inbox: [TaskItem]) -> some View {
        let open = inbox.filter { !$0.isInboxCompleted }
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                chip(.all, "All", open.count, Theme.violetSoft)
                chip(.highPriority, "High Priority", open.filter { $0.priority >= .high }.count, Theme.roseSoft)
                ForEach(TaskCategory.allCases) { c in
                    let n = open.filter { $0.category == c }.count
                    if n > 0 { chip(.category(c), c.label, n, Theme.color(for: c)) }
                }
            }
            .padding(.horizontal, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func chip(_ value: Filter, _ title: String, _ count: Int, _ color: Color) -> some View {
        let active = filter == value
        return Button {
            withAnimation(.snappy) { filter = value }
        } label: {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 6, height: 6)
                Text(title)
                Text("\(count)").foregroundStyle(Theme.textSecondary)
            }
            .font(Theme.body(13, 650))
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(Capsule().fill(active ? color.opacity(0.15) : Theme.surface1))
            .overlay(Capsule().strokeBorder(active ? color : Theme.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var empty: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray").font(.system(size: 30)).foregroundStyle(Theme.violetSoft)
            Text("Inbox zero").font(Theme.display(18, 600)).foregroundStyle(Theme.textPrimary)
            Text("Tasks without a date or time land here.").font(Theme.body(14)).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 50)
    }
}

// MARK: - Card

private struct InboxCard: View {
    @Environment(TaskStore.self) private var store
    var task: TaskItem
    /// Narrow column (iPad backlog): icon-only Schedule, no category tag, no indent.
    var compact = false
    var onEdit: (TaskItem) -> Void

    private var done: Bool { task.isInboxCompleted }
    @AppStorage(SettingsKey.cardPalette) private var cardPalette: CardPalette = CardPalette.saved
    private var accent: Color { Theme.color(for: task.category) }
    private var stripe: AnyShapeStyle { Theme.stripe(for: task.id, category: task.category, palette: cardPalette) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Button {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                        store.toggle(task.id, on: task.inboxDay)
                    }
                } label: {
                    ZStack {
                        Circle().strokeBorder(done ? Theme.emerald : Theme.textSecondary.opacity(0.7), lineWidth: 1.5)
                        if done {
                            Circle().fill(Theme.emerald)
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                                .foregroundStyle(Theme.canvas)
                        }
                    }
                    .frame(width: 22, height: 22)
                    .frame(width: 32, height: 32)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .sensoryFeedback(.success, trigger: done) { _, new in new }
                .padding(.top, -4)

                VStack(alignment: .leading, spacing: 4) {
                    Text(task.title)
                        .font(Theme.display(15, 600))
                        .foregroundStyle(done ? Theme.textSecondary : Theme.textPrimary)
                        .strikethrough(done, color: Theme.textSecondary)
                        .lineLimit(2)
                    if !task.notes.isEmpty {
                        Text(task.notes).font(Theme.body(13)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                }
                Spacer(minLength: 4)
                if task.priority != .none {
                    TagPill(text: task.priority.label, color: Theme.color(for: task.priority))
                }
            }

            HStack(spacing: 8) {
                if let day = task.inboxDay {
                    Label(day.formatted(.dateTime.month(.abbreviated).day()), systemImage: "calendar")
                        .font(Theme.body(12, 650))
                        .foregroundStyle(Theme.violetSoft)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(Theme.violet.opacity(0.12)))
                }
                if !compact {
                    Text("#\(task.category.rawValue)")
                        .font(Theme.body(12, 600))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Capsule().fill(accent.opacity(0.1)))
                }
                if !task.subtasks.isEmpty {
                    Label("\(task.subtasks.filter(\.isDone).count)/\(task.subtasks.count)", systemImage: "checklist")
                        .font(Theme.body(12, 600)).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                if !done {
                    Button {
                        // A dated task keeps its date and gets a time.
                        var t = task
                        t.start = TaskEditorView.suggestedStart(on: task.inboxDay ?? .now)
                        t.isAllDay = false
                        onEdit(t)
                    } label: {
                        Label("Schedule", systemImage: "calendar.badge.plus")
                            .labelStyle(CompactLabelStyle(iconOnly: true))
                            .font(Theme.body(12, 650))
                            .lineLimit(1)
                            .fixedSize()
                            .foregroundStyle(Theme.violetSoft)
                            .padding(.horizontal, 12).padding(.vertical, 7)
                            .background(Capsule().fill(Theme.violet.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Schedule")
                }
            }
            .padding(.leading, compact ? 0 : 40)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Theme.surface1.opacity(0.9)))
        .overlay(alignment: .leading) {
            Rectangle().fill(stripe).opacity(done ? 0.3 : 1).frame(width: 5)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Theme.hairline))
        .shadow(color: Theme.cardShadow, radius: 12, y: 4)
        .opacity(done ? 0.7 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 22))
        .onTapGesture { onEdit(task) }
        .contextMenu {
            Button("Edit", systemImage: "pencil") { onEdit(task) }
            Button("Schedule for Today", systemImage: "calendar") {
                var t = task
                t.start = TaskEditorView.suggestedStart(on: .now)
                t.isAllDay = false
                store.upsert(t)
            }
            Divider()
            Button("Delete", systemImage: "trash", role: .destructive) { store.delete(task.id) }
        }
    }
}

private struct CompactLabelStyle: LabelStyle {
    var iconOnly: Bool
    func makeBody(configuration: Configuration) -> some View {
        if iconOnly {
            configuration.icon
        } else {
            Label(configuration)
        }
    }
}
