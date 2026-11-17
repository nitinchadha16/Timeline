import SwiftUI
import WidgetKit

@main
struct TimelineWidgetsBundle: WidgetBundle {
    var body: some Widget {
        TodayTimelineWidget()
        LockScreenTimelineWidget()
    }
}
