import AppIntents
import SwiftUI
import WidgetKit

struct TodayTimelineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "TodayTimeline", provider: DayProvider()) { entry in
            TodayWidgetView(entry: entry)
                .containerBackground(for: .widget) { WidgetBackground() }
                // Widgets are designed for the dark Obsidian Aurora palette.
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("Today's Timeline")
        .description("Your day at a glance. Pending items stay highlighted until you tick them.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

struct WidgetBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x1C2230), Color(hex: 0x10141D)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle().fill(Theme.violet.opacity(0.18)).blur(radius: 50).offset(x: -70, y: -80)
        }
    }
}

struct TodayWidgetView: View {
    @Environment(\.widgetFamily) private var family
    var entry: DayEntry

    var body: some View {
        switch family {
        case .systemSmall: SmallTimelineView(entry: entry)
        case .systemMedium: MediumTimelineView(entry: entry)
        default: LargeTimelineView(entry: entry)
        }
    }
}

// MARK: - Shared pieces

struct StatusPill: View {
    var entry: DayEntry
    var compact = false

    var body: some View {
        let overdue = entry.snapshot.overdueCount
        let (text, color): (String, Color) = {
            if entry.totalCount == 0 { return ("Free", Theme.textSecondary) }
            if overdue > 0 { return (compact ? "\(overdue)" : "\(overdue) Overdue", Theme.roseSoft) }
            if entry.doneCount == entry.totalCount { return ("All done", Theme.emeraldSoft) }
            if entry.snapshot.status == .inProgress { return ("Live", Theme.cyanSoft) }
            return ("On track", Theme.emeraldSoft)
        }()
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 5, height: 5)
            Text(text).lineLimit(1)
        }
        .font(Theme.body(10, 750))
        .foregroundStyle(color)
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(overdue > 0 ? Theme.roseDeep.opacity(0.55) : color.opacity(0.15)))
        .overlay(Capsule().strokeBorder(overdue > 0 ? Theme.rose.opacity(0.6) : .clear, lineWidth: 1))
    }
}

/// Tappable round node used by the square widget.
struct NodeButton: View {
    var occurrence: Occurrence
    var now: Date
    var size: CGFloat = 18

    var body: some View {
        let status = occurrence.status(at: now)
        Button(intent: ToggleTaskIntent(taskID: occurrence.task.id, dayKey: occurrence.dayKey)) {
            ZStack {
                switch status {
                case .done:
                    Circle().fill(Theme.cyanSoft)
                    Image(systemName: "checkmark").font(.system(size: size * 0.45, weight: .heavy))
                        .foregroundStyle(Theme.canvas)
                case .overdue:
                    Circle().fill(Theme.canvas)
                    Circle().strokeBorder(Theme.roseSoft, lineWidth: 1.5)
                case .inProgress:
                    Circle().fill(Theme.canvas)
                    Circle().strokeBorder(Theme.cyanSoft, lineWidth: 1.5)
                    Circle().fill(Theme.cyanSoft).padding(size * 0.3)
                case .upcoming:
                    Circle().fill(Color(hex: 0x2A3040))
                    Circle().strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                }
            }
            .frame(width: size, height: size)
            .widgetAccentable(status == .done)
        }
        .buttonStyle(.plain)
    }
}

/// Square checkbox used by the large widget.
struct BoxButton: View {
    var occurrence: Occurrence
    var now: Date

    var body: some View {
        let status = occurrence.status(at: now)
        Button(intent: ToggleTaskIntent(taskID: occurrence.task.id, dayKey: occurrence.dayKey)) {
            ZStack {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(status == .done ? Theme.emeraldSoft : Color.black.opacity(0.45))
                switch status {
                case .done:
                    Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy))
                        .foregroundStyle(Theme.canvas)
                case .overdue:
                    RoundedRectangle(cornerRadius: 3).fill(Theme.roseSoft).padding(6)
                case .inProgress:
                    Circle().fill(Theme.cyanSoft).padding(7)
                case .upcoming:
                    Circle().fill(Theme.color(for: occurrence.task.category)).padding(8)
                }
            }
            .frame(width: 24, height: 24)
            .shadow(color: status == .done ? Theme.emerald.opacity(0.6) : .clear, radius: 5)
        }
        .buttonStyle(.plain)
    }
}

struct NowRow: View {
    var date: Date
    var compact = false
    var body: some View {
        HStack(spacing: 6) {
            Text("NOW \(date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))")
                .font(Theme.display(compact ? 9 : 11, 700))
                .foregroundStyle(Theme.cyanSoft)
                .padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(Color.white.opacity(0.06)))
                .fixedSize()
            Rectangle()
                .fill(LinearGradient(colors: [Theme.cyanSoft.opacity(0.8), .clear],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(height: 1.5)
        }
    }
}

private func timeText(_ d: Date) -> String {
    d.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())
}

private func rangeText(_ o: Occurrence) -> String {
    o.isAllDay ? "Anytime" : "\(timeText(o.start)) – \(timeText(o.end))"
}

/// Builds the visible list with a NOW marker spliced in.
private enum WidgetRow: Identifiable {
    case item(Occurrence)
    case now
    var id: String {
        if case .item(let o) = self { return o.id }
        return "now"
    }
}

private func rows(_ items: [Occurrence], now: Date) -> [WidgetRow] {
    var result: [WidgetRow] = []
    var inserted = false
    for o in items {
        if !inserted, o.start > now { result.append(.now); inserted = true }
        result.append(.item(o))
    }
    if !inserted { result.append(.now) }
    return result
}

// MARK: - Small (square)

struct SmallTimelineView: View {
    var entry: DayEntry

    var body: some View {
        // 3 tasks + the NOW row is what fits in the square without overflowing.
        let items = entry.visible(limit: 3)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.violetSoft)
                Text("Timeline").font(Theme.display(13, 650)).foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 2)
                StatusPill(entry: entry, compact: entry.snapshot.overdueCount > 0)
            }
            Spacer(minLength: 6)

            if items.isEmpty {
                Text("Nothing scheduled today")
                    .font(Theme.body(12, 600)).foregroundStyle(Theme.textSecondary)
                Spacer()
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(rows(items, now: entry.date)) { row in
                        switch row {
                        case .now:
                            HStack(spacing: 6) {
                                Circle().fill(Theme.cyanSoft).frame(width: 7, height: 7)
                                    .shadow(color: Theme.cyanSoft, radius: 3)
                                    .frame(width: 18)
                                NowRow(date: entry.date, compact: true)
                            }
                        case .item(let o):
                            smallRow(o)
                        }
                    }
                }
                .background(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.12)).frame(width: 1.5).padding(.leading, 8.25)
                        .padding(.vertical, 8)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private func smallRow(_ o: Occurrence) -> some View {
        let status = o.status(at: entry.date)
        let tint: Color = status == .overdue ? Theme.roseSoft : status == .done ? Theme.textSecondary : Theme.textPrimary
        return HStack(spacing: 6) {
            NodeButton(occurrence: o, now: entry.date)
            Text(o.task.title)
                .font(Theme.body(12, 650))
                .foregroundStyle(tint)
                .strikethrough(status == .done)
                .lineLimit(1)
            Spacer(minLength: 2)
            Text(o.isAllDay ? "–" : timeText(o.start))
                .font(Theme.display(10, 600)).monospacedDigit()
                .foregroundStyle(status == .overdue ? Theme.roseSoft : Theme.textSecondary)
        }
        .background(alignment: .leading) {
            if status == .overdue {
                Capsule().fill(Theme.rose.opacity(0.14)).padding(.leading, -2).padding(.trailing, -4)
                    .padding(.vertical, -2)
            }
        }
    }
}

// MARK: - Medium (landscape)

struct MediumTimelineView: View {
    var entry: DayEntry

    var body: some View {
        // 3 tasks + the NOW row is the most that fits; a 4th pushed content past the edges.
        let items = entry.visible(limit: 3)
        HStack(spacing: 14) {
            // Left: summary
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Image(systemName: "clock.fill").font(.system(size: 12)).foregroundStyle(Theme.violetSoft)
                        Text("Today").font(Theme.display(14, 650)).foregroundStyle(Theme.textPrimary)
                    }
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                        .font(Theme.body(11, 600)).foregroundStyle(Theme.textSecondary)
                }
                Spacer(minLength: 4)
                ProgressRing(done: entry.doneCount, total: entry.totalCount, status: entry.snapshot.status)
                    .frame(width: 50, height: 50)
                Spacer(minLength: 4)
                StatusPill(entry: entry)
            }
            .frame(width: 84, alignment: .leading)
            .padding(.leading, 4)

            // Right: rows
            VStack(alignment: .leading, spacing: 3) {
                if items.isEmpty {
                    Spacer()
                    Text("Nothing scheduled today").font(Theme.body(13, 600)).foregroundStyle(Theme.textSecondary)
                    Spacer()
                } else {
                    ForEach(rows(items, now: entry.date)) { row in
                        switch row {
                        case .now: NowRow(date: entry.date, compact: true).padding(.leading, 24)
                        case .item(let o): mediumRow(o)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.trailing, 4)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 6)
        .frame(maxHeight: .infinity)
    }

    private func mediumRow(_ o: Occurrence) -> some View {
        let status = o.status(at: entry.date)
        return HStack(spacing: 8) {
            NodeButton(occurrence: o, now: entry.date, size: 18)
            VStack(alignment: .leading, spacing: 0) {
                Text(o.task.title)
                    .font(Theme.body(12, 650))
                    .foregroundStyle(status == .done ? Theme.textSecondary
                                     : status == .overdue ? Theme.roseSoft : Theme.textPrimary)
                    .strikethrough(status == .done)
                    .lineLimit(1)
                Text(rangeText(o))
                    .font(Theme.display(9, 500)).monospacedDigit()
                    .foregroundStyle(status == .overdue ? Theme.roseSoft.opacity(0.8) : Theme.textSecondary)
            }
            Spacer(minLength: 2)
            if status == .overdue {
                TagPill(text: "Late", color: Theme.roseSoft)
            }
        }
        .padding(.vertical, 1).padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 9, style: .continuous)
            .fill(status == .overdue ? Theme.rose.opacity(0.12) : .clear))
    }
}

struct ProgressRing: View {
    var done: Int
    var total: Int
    var status: DayStatus

    var body: some View {
        let fraction = total == 0 ? 0 : Double(done) / Double(total)
        ZStack {
            Circle().stroke(Color.white.opacity(0.08), lineWidth: 6)
            Circle().trim(from: 0, to: fraction)
                .stroke(Theme.color(for: status), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: -2) {
                Text("\(done)/\(total)").font(Theme.display(15, 700)).foregroundStyle(Theme.textPrimary)
                Text("done").font(Theme.body(8, 700)).foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - Large (long)

struct LargeTimelineView: View {
    var entry: DayEntry

    var body: some View {
        let items = entry.visible(limit: 6)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "clock")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color(hex: 0x23005C))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Theme.violetSoft))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Today's Flow").font(Theme.display(18, 650)).foregroundStyle(Theme.textPrimary)
                    Text("\(entry.date.formatted(.dateTime.month(.abbreviated).day())) • \(entry.totalCount) items")
                        .font(Theme.body(11, 600)).foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                StatusPill(entry: entry)
            }

            if items.isEmpty {
                Spacer()
                Text("Nothing scheduled today").font(Theme.body(14, 600)).foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(rows(items, now: entry.date)) { row in
                        switch row {
                        case .now:
                            HStack(spacing: 10) {
                                Circle().fill(Theme.cyanSoft).frame(width: 10, height: 10)
                                    .shadow(color: Theme.cyanSoft, radius: 4)
                                    .frame(width: 24)
                                NowRow(date: entry.date)
                            }
                        case .item(let o):
                            largeRow(o)
                        }
                    }
                }
                .background(alignment: .leading) {
                    Rectangle().fill(Color.white.opacity(0.1)).frame(width: 1.5).padding(.leading, 11.25)
                        .padding(.vertical, 12)
                }
                Spacer(minLength: 0)
            }

            HStack {
                Label("TAP BOXES TO RESOLVE", systemImage: "hand.tap")
                    .font(Theme.body(10, 750)).foregroundStyle(Theme.cyanSoft)
                Spacer()
                Text("\(entry.doneCount)/\(entry.totalCount) done")
                    .font(Theme.body(11, 650)).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func largeRow(_ o: Occurrence) -> some View {
        let status = o.status(at: entry.date)
        return HStack(spacing: 10) {
            BoxButton(occurrence: o, now: entry.date)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(o.task.title)
                        .font(Theme.body(14, 700))
                        .foregroundStyle(status == .done ? Theme.textSecondary : Theme.textPrimary)
                        .strikethrough(status == .done)
                        .lineLimit(1)
                    if status == .overdue {
                        Text("OVERDUE").font(Theme.body(8, 800)).foregroundStyle(Theme.roseSoft)
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Capsule().fill(Theme.roseDeep.opacity(0.7)))
                    }
                }
                Text(o.isAllDay ? "Anytime" : "\(rangeText(o)) (\(DurationFormat.short(o.task.durationMinutes)))")
                    .font(Theme.display(11, 500)).monospacedDigit()
                    .foregroundStyle(status == .overdue ? Theme.roseSoft : Theme.textSecondary)
            }
            Spacer(minLength: 4)
            trailing(o, status)
        }
        .padding(.vertical, 3).padding(.horizontal, 6)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .fill(status == .overdue ? Theme.rose.opacity(0.12) : .clear))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
            .strokeBorder(status == .overdue ? Theme.rose.opacity(0.35) : .clear, lineWidth: 1))
        .padding(.horizontal, -6)
    }

    @ViewBuilder
    private func trailing(_ o: Occurrence, _ status: OccurrenceStatus) -> some View {
        switch status {
        case .done:
            Text("DONE").font(Theme.body(10, 800)).foregroundStyle(Theme.emeraldSoft)
        case .inProgress:
            Text("NOW").font(Theme.body(10, 800)).foregroundStyle(Theme.cyanSoft)
        case .overdue:
            Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Theme.roseSoft)
        case .upcoming:
            Text(o.isAllDay ? "TODAY" : relative(o.start)).font(Theme.body(11, 700)).foregroundStyle(Theme.violetSoft)
        }
    }

    private func relative(_ d: Date) -> String {
        let minutes = Int(d.timeIntervalSince(entry.date) / 60)
        return minutes < 60 ? "In \(max(minutes, 1))m" : "In \(minutes / 60)h"
    }
}

// MARK: - Previews

#Preview("Square", as: .systemSmall) {
    TodayTimelineWidget()
} timeline: { DayEntry.placeholder }

#Preview("Landscape", as: .systemMedium) {
    TodayTimelineWidget()
} timeline: { DayEntry.placeholder }

#Preview("Long", as: .systemLarge) {
    TodayTimelineWidget()
} timeline: { DayEntry.placeholder }
