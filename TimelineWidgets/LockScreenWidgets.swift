import SwiftUI
import WidgetKit

struct LockScreenTimelineWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LockScreenTimeline", provider: DayProvider()) { entry in
            LockScreenView(entry: entry)
                .containerBackground(for: .widget) { Color.clear }
                // Widgets are designed for the dark Obsidian Aurora palette.
                .environment(\.colorScheme, .dark)
        }
        .configurationDisplayName("Timeline")
        .description("Progress and what's pending, on your Lock Screen.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LockScreenView: View {
    @Environment(\.widgetFamily) private var family
    var entry: DayEntry

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryInline: inline
        default: rectangular
        }
    }

    // Square: progress gauge, with a "!" badge when something is overdue.
    private var circular: some View {
        let total = max(entry.totalCount, 1)
        return Gauge(value: Double(entry.doneCount), in: 0...Double(total)) {
            Image(systemName: "checklist")
        } currentValueLabel: {
            if entry.snapshot.overdueCount > 0 {
                VStack(spacing: -2) {
                    Image(systemName: "exclamationmark").font(.system(size: 11, weight: .black))
                    Text("\(entry.snapshot.overdueCount)").font(.system(size: 16, weight: .bold, design: .rounded))
                }
            } else {
                Text("\(entry.doneCount)/\(entry.totalCount)").font(.system(size: 14, weight: .bold, design: .rounded))
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .widgetAccentable()
    }

    private var inline: some View {
        Group {
            if entry.snapshot.overdueCount > 0, let t = entry.snapshot.focusTitle {
                Label("\(entry.snapshot.overdueCount) pending · \(t)", systemImage: "exclamationmark.circle")
            } else if let t = entry.snapshot.focusTitle, let s = entry.snapshot.focusStart {
                Label("\(t) · \(s.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
            } else {
                Label("\(entry.doneCount)/\(entry.totalCount) done", systemImage: "checkmark.circle")
            }
        }
    }

    // Long: up to 3 rows, pending ones inverted so they pop on the Lock Screen.
    private var rectangular: some View {
        let items = entry.visible(limit: 3)
        return VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 4) {
                Image(systemName: "list.bullet.rectangle").font(.system(size: 11, weight: .bold))
                Text("Timeline").font(.system(size: 12, weight: .bold, design: .rounded))
                Spacer()
                if entry.snapshot.overdueCount > 0 {
                    Text("\(entry.snapshot.overdueCount) LATE")
                        .font(.system(size: 9, weight: .heavy, design: .rounded))
                        .padding(.horizontal, 4).padding(.vertical, 1)
                        .background(Capsule().fill(.primary))
                        .foregroundStyle(.background)
                        .widgetAccentable()
                } else {
                    Text("\(entry.doneCount)/\(entry.totalCount)")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                }
            }
            if items.isEmpty {
                Text("Nothing scheduled").font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            }
            ForEach(items) { o in
                let status = o.status(at: entry.date)
                HStack(spacing: 4) {
                    Image(systemName: symbol(status)).font(.system(size: 10, weight: .bold))
                    Text(o.task.title)
                        .font(.system(size: 12, weight: status == .overdue || status == .inProgress ? .bold : .medium))
                        .strikethrough(status == .done)
                        .lineLimit(1)
                    Spacer(minLength: 2)
                    Text(o.isAllDay ? "–" : o.start.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute()))
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
                .foregroundStyle(status == .done ? .secondary : .primary)
                .widgetAccentable(status == .overdue)
            }
        }
    }

    private func symbol(_ s: OccurrenceStatus) -> String {
        switch s {
        case .done: "checkmark.circle.fill"
        case .inProgress: "circle.inset.filled"
        case .overdue: "exclamationmark.circle.fill"
        case .upcoming: "circle"
        }
    }
}

#Preview("Lock – Long", as: .accessoryRectangular) {
    LockScreenTimelineWidget()
} timeline: { DayEntry.placeholder }

#Preview("Lock – Square", as: .accessoryCircular) {
    LockScreenTimelineWidget()
} timeline: { DayEntry.placeholder }
