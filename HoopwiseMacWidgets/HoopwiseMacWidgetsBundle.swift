import WidgetKit
import SwiftUI

/// The Mac's desktop and Notification Center widgets. The widgets themselves
/// are the iPhone's (SAMWidgets/NextUpWidget.swift, WidgetSuite.swift — one
/// copy, compiled by both extensions); the Mac app writes what they show
/// (Shared/Services/WidgetSnapshotWriter.swift).
@main
struct HoopwiseMacWidgetsBundle: WidgetBundle {
    var body: some Widget {
        NextUpWidget()
        TodayWidget()
        AttentionWidget()
        CadenceWidget()
    }
}
