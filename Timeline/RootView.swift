import SwiftUI

enum AppTab: Hashable { case timeline, inbox, notes, settings }

/// Routes "add" and "edit" requests to the editor sheet.
struct EditorRequest: Identifiable {
    var id = UUID()
    var task: TaskItem
    var isNew: Bool
}

struct RootView: View {
    @Environment(TaskStore.self) private var store
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var tab: AppTab = .timeline
    @State private var selectedDay = Calendar.current.startOfDay(for: .now)
    @State private var filter: TaskCategory?
    @State private var editor: EditorRequest?
    @State private var showSettings = false
    @State private var showScan = false
    @AppStorage(SettingsKey.calendarScan) private var calendarScan = true

    private var onScan: (() -> Void)? { calendarScan ? { showScan = true } : nil }

    var body: some View {
        Group {
            if sizeClass == .regular {
                WorkspaceView(tab: $tab, selectedDay: $selectedDay, filter: $filter,
                              onEdit: edit, onAdd: addNew, onScan: onScan)
            } else {
                compact
            }
        }
        #if DEBUG
        .onAppear {
            // Screenshot hooks: `-uiTab inbox|settings`, `-uiEditor 1`
            let args = UserDefaults.standard
            switch args.string(forKey: "uiTab") {
            case "inbox": tab = .inbox
            case "notes": tab = .notes
            case "settings": if sizeClass == .regular { tab = .settings } else { showSettings = true }
            default: break
            }
            if args.bool(forKey: "uiEditor") { addNew() }
        }
        #endif
        .sheet(item: $editor) { request in
            TaskEditorView(original: request.task, isNew: request.isNew)
                .presentationDetents([.large])
                .presentationSizing(.page)
                .presentationCornerRadius(32)
                .presentationBackground(Theme.canvas)
        }
        .sheet(isPresented: $showScan) {
            CalendarScanView()
                .presentationDetents([.large])
                .presentationCornerRadius(32)
                .presentationBackground(Theme.canvas)
        }
        .sheet(isPresented: $showSettings) {
            SettingsScreen(showsClose: true)
                .presentationDetents([.large])
                .presentationCornerRadius(32)
                .presentationBackground(Theme.canvas)
        }
    }

    private var compact: some View {
        ZStack(alignment: .bottom) {
            Theme.canvas.ignoresSafeArea()
            AuroraBackground()

            Group {
                switch tab {
                case .inbox:
                    InboxScreen(onEdit: edit, onSettings: { showSettings = true })
                case .notes:
                    NotesScreen(onSettings: { showSettings = true })
                case .timeline, .settings:
                    TimelineScreen(selectedDay: $selectedDay, filter: $filter, onEdit: edit,
                                   onSettings: { showSettings = true }, onScan: onScan)
                }
            }
            .safeAreaPadding(.bottom, 84)

            BottomBar(tab: $tab, inboxCount: store.openInboxCount, onAdd: addNew,
                      onSettings: { showSettings = true })
                .padding(.horizontal, 20)
                .padding(.bottom, 4)
        }
    }

    private func edit(_ task: TaskItem) {
        editor = EditorRequest(task: task, isNew: false)
    }

    private func addNew() {
        var task = TaskItem(title: "")
        if tab != .inbox {
            task.start = TaskEditorView.suggestedStart(on: selectedDay)
        }
        editor = EditorRequest(task: task, isNew: true)
    }
}

// MARK: - iPad workspace

/// Regular width: sidebar · timeline · unscheduled backlog (when there is room).
private struct WorkspaceView: View {
    @Environment(TaskStore.self) private var store
    @Binding var tab: AppTab
    @Binding var selectedDay: Date
    @Binding var filter: TaskCategory?
    var onEdit: (TaskItem) -> Void
    var onAdd: () -> Void
    var onScan: (() -> Void)?

    @State private var columns: NavigationSplitViewVisibility = .all
    @State private var newNoteRequest = false

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(tab: $tab, selectedDay: $selectedDay, filter: $filter, onAdd: onAdd, onScan: onScan)
                .navigationSplitViewColumnWidth(min: 260, ideal: 290, max: 320)
                .toolbar(.hidden, for: .navigationBar)
        } detail: {
            detail
                .background {
                    ZStack {
                        Theme.canvas
                        AuroraBackground()
                    }
                    .ignoresSafeArea()
                }
                .toolbar {
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            newNoteRequest = true
                            withAnimation(.snappy) { tab = .notes }
                        } label: {
                            Label("New Note", systemImage: "square.and.pencil")
                                .labelStyle(.titleAndIcon)
                        }
                        .buttonStyle(.bordered)
                        .tint(Theme.violetSoft)
                        .keyboardShortcut("n", modifiers: [.command, .shift])
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button(action: onAdd) {
                            Label("New Task", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Theme.violet)
                        .keyboardShortcut("n", modifiers: .command)
                    }
                }
                .navigationBarTitleDisplayMode(.inline)
        }
        .navigationSplitViewStyle(.balanced)
        .tint(Theme.violetSoft)
        #if DEBUG
        .onAppear {
            // Screenshot hook: `-uiSidebar 0` starts with the sidebar collapsed.
            if UserDefaults.standard.string(forKey: "uiSidebar") == "0" { columns = .detailOnly }
        }
        #endif
    }

    @ViewBuilder private var detail: some View {
        switch tab {
        case .timeline:
            GeometryReader { geo in
                HStack(alignment: .top, spacing: 0) {
                    TimelineScreen(selectedDay: $selectedDay, filter: $filter, onEdit: onEdit, onScan: onScan)
                        .frame(maxWidth: .infinity)
                    if geo.size.width >= 880 {
                        InboxScreen(onEdit: onEdit, isPanel: true)
                            .frame(width: 340)
                            .background(
                                UnevenRoundedRectangle(topLeadingRadius: 28, style: .continuous)
                                    .fill(Theme.surface1.opacity(0.6))
                                    .ignoresSafeArea(edges: .bottom)
                            )
                            .overlay(alignment: .leading) {
                                Rectangle().fill(Theme.hairline).frame(width: 1).ignoresSafeArea(edges: .bottom)
                            }
                    }
                }
            }
        case .inbox:
            InboxScreen(onEdit: onEdit)
        case .notes:
            NotesScreen(newNoteRequest: $newNoteRequest)
        case .settings:
            SettingsScreen()
        }
    }
}

private struct Sidebar: View {
    @Environment(TaskStore.self) private var store
    @Binding var tab: AppTab
    @Binding var selectedDay: Date
    @Binding var filter: TaskCategory?
    var onAdd: () -> Void
    var onScan: (() -> Void)?
    @AppStorage(SettingsKey.handwritingEnabled) private var handwritingEnabled = true

    var body: some View {
        let today = store.occurrences(on: selectedDay)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                brand
                Button(action: onAdd) {
                    Label("New Task", systemImage: handwritingEnabled ? "applepencil.and.scribble" : "plus")
                        .font(Theme.body(15, 750))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity).frame(height: 46)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(LinearGradient(colors: [Theme.violet, Theme.violetDeep],
                                                 startPoint: .top, endPoint: .bottom)))
                        .shadow(color: Theme.violet.opacity(0.35), radius: 12, y: 4)
                }
                .buttonStyle(.plain)
                if let onScan {
                    Button(action: onScan) {
                        Label("Scan Teams Calendar", systemImage: "calendar.badge.plus")
                            .font(Theme.body(14, 700))
                            .foregroundStyle(Theme.violetSoft)
                            .frame(maxWidth: .infinity).frame(height: 40)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Theme.violet.opacity(0.12)))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, -10)
                }

                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Navigate")
                    navRow(.timeline, "Timeline", "clock")
                    navRow(.inbox, "Inbox", "tray", badge: store.openInboxCount)
                    navRow(.notes, "Notes", "doc.text")
                    navRow(.settings, "Settings", "gearshape")
                }

                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Categories · \(selectedDay.formatted(.dateTime.month(.abbreviated).day()))")
                    categoryRow(nil, "All", Theme.violetSoft, today.count)
                    ForEach(TaskCategory.allCases) { c in
                        categoryRow(c, c.label, Theme.color(for: c), today.filter { $0.task.category == c }.count)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    sectionTitle("Jump to date")
                    DatePicker("Date", selection: Binding(
                        get: { selectedDay },
                        set: { d in
                            withAnimation(.snappy) {
                                selectedDay = Calendar.current.startOfDay(for: d)
                                tab = .timeline
                            }
                        }), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(Theme.violet)
                        .labelsHidden()
                        .scaleEffect(0.92, anchor: .topLeading)
                        .frame(height: 300, alignment: .top)
                }
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 20)
        }
        .scrollIndicators(.hidden)
        .background(Theme.surface1.ignoresSafeArea())
    }

    private var brand: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0x1E1B4B), Color(hex: 0x0B0F17)],
                                         startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(
                    AngularGradient(colors: [Theme.cyan, Theme.violet, Color(hex: 0xEC4899), Theme.cyan],
                                    center: .center), lineWidth: 3)
                    .padding(8)
                Image(systemName: "clock.fill").font(.system(size: 11, weight: .bold)).foregroundStyle(.white)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text("Timeline").font(Theme.display(20, 700)).foregroundStyle(Theme.textPrimary)
                Text("AURORA").font(Theme.body(10, 800)).tracking(1.2).foregroundStyle(Theme.violetSoft)
            }
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        Text(text.uppercased())
            .font(Theme.body(11, 800)).tracking(0.8)
            .foregroundStyle(Theme.textSecondary)
            .padding(.leading, 10).padding(.bottom, 4)
    }

    private func navRow(_ value: AppTab, _ title: String, _ symbol: String, badge: Int = 0) -> some View {
        let active = tab == value
        return Button {
            withAnimation(.snappy) { tab = value }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: active ? symbol + ".fill" : symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 22)
                Text(title).font(Theme.body(15, 650))
                Spacer()
                if badge > 0 {
                    Text("\(badge)")
                        .font(Theme.body(11, 800))
                        .foregroundStyle(active ? Theme.violet : Theme.onViolet)
                        .padding(.horizontal, 7).frame(minHeight: 20)
                        .background(Capsule().fill(active ? Color.white : Theme.cyanSoft))
                }
            }
            .foregroundStyle(active ? .white : Theme.textPrimary)
            .padding(.horizontal, 12).frame(height: 44)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? Theme.violet : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }

    private func categoryRow(_ value: TaskCategory?, _ title: String, _ color: Color, _ count: Int) -> some View {
        let active = tab == .timeline && filter == value
        return Button {
            withAnimation(.snappy) { filter = value; tab = .timeline }
        } label: {
            HStack(spacing: 12) {
                Circle().fill(color).frame(width: 10, height: 10)
                    .shadow(color: color.opacity(0.6), radius: active ? 4 : 0)
                    .frame(width: 22)
                Text(title).font(Theme.body(14, active ? 750 : 600))
                Spacer()
                if count > 0 {
                    Text("\(count)").font(Theme.body(12, 700)).foregroundStyle(Theme.textSecondary)
                }
            }
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12).frame(height: 38)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(active ? color.opacity(0.14) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }
}

// MARK: - Bottom bar

private struct BottomBar: View {
    @Binding var tab: AppTab
    var inboxCount: Int
    var onAdd: () -> Void
    var onSettings: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            item(.timeline, "Timeline", "clock")
            item(.notes, "Notes", "doc.text")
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
            Button(action: onSettings) {
                VStack(spacing: 4) {
                    Image(systemName: "gearshape").font(.system(size: 20, weight: .medium))
                    Text("Settings").font(Theme.body(11, 650))
                    Circle().fill(.clear).frame(width: 4, height: 4)
                }
                .foregroundStyle(Theme.textSecondary)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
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
