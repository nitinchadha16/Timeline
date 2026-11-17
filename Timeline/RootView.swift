import SwiftUI

enum AppTab: Hashable { case timeline, inbox }

/// Routes "add" and "edit" requests to the editor sheet.
struct EditorRequest: Identifiable {
    var id = UUID()
    var task: TaskItem
    var isNew: Bool
}

struct RootView: View {
    @Environment(TaskStore.self) private var store
    @State private var tab: AppTab = .timeline
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var editor: EditorRequest?

    var body: some View {
        ZStack(alignment: .bottom) {
            Theme.canvas.ignoresSafeArea()
            AuroraBackground()

            Group {
                switch tab {
                case .timeline:
                    TimelineScreen(selectedDay: $selectedDay, onEdit: edit)
                case .inbox:
                    InboxScreen(onEdit: edit)
                }
            }
            .safeAreaPadding(.bottom, 84)

            BottomBar(tab: $tab, inboxCount: store.openInboxCount, onAdd: addNew)
                .padding(.horizontal, 20)
                .padding(.bottom, 4)
        }
        #if DEBUG
        .onAppear {
            // Screenshot hooks: `-uiTab inbox`, `-uiEditor 1`
            let args = UserDefaults.standard
            if args.string(forKey: "uiTab") == "inbox" { tab = .inbox }
            if args.bool(forKey: "uiEditor") { addNew() }
        }
        #endif
        .sheet(item: $editor) { request in
            TaskEditorView(original: request.task, isNew: request.isNew)
                .presentationDetents([.large])
                .presentationCornerRadius(32)
                .presentationBackground(Theme.canvas)
        }
    }

    private func edit(_ task: TaskItem) {
        editor = EditorRequest(task: task, isNew: false)
    }

    private func addNew() {
        var task = TaskItem(title: "")
        if tab == .timeline {
            task.start = TaskEditorView.suggestedStart(on: selectedDay)
        }
        editor = EditorRequest(task: task, isNew: true)
    }
}

// MARK: - Bottom bar

private struct BottomBar: View {
    @Binding var tab: AppTab
    var inboxCount: Int
    var onAdd: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.timeline, "Timeline", "clock")
            Button(action: onAdd) {
                Image(systemName: "plus")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 64, height: 64)
                    .background(
                        Circle().fill(LinearGradient(colors: [Theme.violet, Theme.violetDeep],
                                                     startPoint: .top, endPoint: .bottom))
                    )
                    .shadow(color: Theme.violet.opacity(0.55), radius: 18)
            }
            .offset(y: -18)
            .accessibilityLabel("Add task or meeting")
            item(.inbox, "Inbox", "tray", badge: inboxCount)
        }
        .frame(height: 68)
        .glassEffect(.regular.tint(Theme.surface1.opacity(0.85)), in: Capsule())
    }

    private func item(_ value: AppTab, _ title: String, _ symbol: String, badge: Int = 0) -> some View {
        let active = tab == value
        return Button {
            withAnimation(.snappy) { tab = value }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: active ? symbol + ".fill" : symbol)
                    .font(.system(size: 20, weight: .medium))
                    .overlay(alignment: .topTrailing) {
                        if badge > 0 {
                            Text("\(badge)")
                                .font(Theme.body(10, 800))
                                .foregroundStyle(Theme.canvas)
                                .padding(.horizontal, 5).frame(minWidth: 16, minHeight: 16)
                                .background(Capsule().fill(Theme.cyanSoft))
                                .offset(x: 10, y: -8)
                        }
                    }
                Text(title).font(Theme.body(11, 650))
                Circle().fill(active ? Theme.cyanSoft : .clear).frame(width: 4, height: 4)
            }
            .foregroundStyle(active ? Theme.textPrimary : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Soft violet/cyan glows behind content.
struct AuroraBackground: View {
    var body: some View {
        ZStack {
            Circle().fill(Theme.violet.opacity(0.14)).frame(width: 260).blur(radius: 90)
                .offset(x: -140, y: -330)
            Circle().fill(Theme.cyan.opacity(0.10)).frame(width: 280).blur(radius: 100)
                .offset(x: 150, y: -180)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
