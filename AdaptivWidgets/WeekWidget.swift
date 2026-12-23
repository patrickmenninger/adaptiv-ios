import AdaptivKit
import SwiftUI
import WidgetKit
import os

struct WeekWidgetEntry: TimelineEntry {
    let date: Date
    let state: WeekWidgetState
    var isPlaceholder = false
}

/// Reads what the app last saved. The extension makes no requests (decision A6-3).
struct WeekWidgetProvider: TimelineProvider {
    func placeholder(in context: Context) -> WeekWidgetEntry {
        WeekWidgetEntry(date: .now, state: .current(.placeholder), isPlaceholder: true)
    }

    func getSnapshot(in context: Context, completion: @escaping (WeekWidgetEntry) -> Void) {
        let now = Date.now
        completion(WeekWidgetEntry(date: now, state: .at(saved(), now: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WeekWidgetEntry>) -> Void) {
        let now = Date.now
        let snapshot = saved()
        let state = WeekWidgetState.at(snapshot, now: now)
        var entries = [WeekWidgetEntry(date: now, state: state)]
        if case .current = state, let snapshot, let end = WeekWidgetState.weekEndInstant(snapshot) {
            entries.append(WeekWidgetEntry(date: end, state: .ended))
        }
        // The app reloads the widget when it saves. With nothing read, for example before the first
        // unlock, it is tried again later.
        let policy: TimelineReloadPolicy = state == .empty ? .after(now.addingTimeInterval(60 * 60)) : .never
        completion(Timeline(entries: entries, policy: policy))
    }

    private func saved() -> WidgetSnapshot? {
        do {
            return try WidgetSnapshotFile.appGroup().read().flatMap(WidgetSnapshot.decode)
        } catch {
            Logger(subsystem: "Adaptiv", category: "widget")
                .error("Reading the snapshot failed: \(String(describing: error), privacy: .public)")
            return nil
        }
    }
}

struct WeekWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WeekWidgetKind.name, provider: WeekWidgetProvider()) { entry in
            WeekWidgetView(state: entry.state)
                .redacted(reason: entry.isPlaceholder ? .placeholder : [])
                .containerBackground(WeekWidgetView.background, for: .widget)
        }
        .configurationDisplayName("This Week")
        .description("Your planned and completed training time.")
        .supportedFamilies([.systemMedium])
        // The view has its own padding, which is the same in the app's preview.
        .contentMarginsDisabled()
    }
}
