import AdaptivKit
import SwiftUI
import WidgetKit
import os

struct ExtrasEntry: TimelineEntry {
    let date: Date
    let extras: WidgetExtras?
    /// In the profile's timezone; nil with nothing saved.
    let today: CalendarDate?

    /// Only this morning's.
    var morning: WidgetExtras.Morning? { extras?.morning.flatMap { $0.date == today ? $0 : nil } }
}

/// Reads what the app last saved, and turns the page at midnight. The extension makes no requests.
struct ExtrasProvider: TimelineProvider {
    func placeholder(in context: Context) -> ExtrasEntry { ExtrasEntry(date: .now, extras: nil, today: nil) }

    func getSnapshot(in context: Context, completion: @escaping (ExtrasEntry) -> Void) {
        completion(entry(saved(), at: .now))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ExtrasEntry>) -> Void) {
        let now = Date.now
        guard let snapshot = saved() else {
            completion(Timeline(entries: [entry(nil, at: now)], policy: .after(now.addingTimeInterval(60 * 60))))
            return
        }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: snapshot.timezone) ?? .current
        let midnights = (1...7).compactMap {
            calendar.date(byAdding: .day, value: $0, to: calendar.startOfDay(for: now))
        }
        completion(Timeline(entries: ([now] + midnights).map { entry(snapshot, at: $0) }, policy: .atEnd))
    }

    private func entry(_ snapshot: WidgetSnapshot?, at date: Date) -> ExtrasEntry {
        ExtrasEntry(
            date: date, extras: snapshot?.extras,
            today: snapshot.flatMap { DateText.today(in: $0.timezone, now: date) })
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

struct DaysToGoWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.daysToGo, provider: ExtrasProvider()) { entry in
            DaysToGoFamily(entry: entry).containerBackground(WidgetColor.background, for: .widget)
        }
        .configurationDisplayName("Days to go")
        .description("Your goal, and the weeks up to it.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct DaysToGoFamily: View {
    let entry: ExtrasEntry
    @Environment(\.widgetFamily) private var family

    init(entry: ExtrasEntry) { self.entry = entry }

    var body: some View {
        DaysToGoView(goal: entry.extras?.goal, today: entry.today, isWide: family == .systemMedium)
    }
}

struct ConsistencyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.consistency, provider: ExtrasProvider()) { entry in
            ConsistencyFamily(entry: entry).containerBackground(WidgetColor.background, for: .widget)
        }
        .configurationDisplayName("Consistency")
        .description("The days you trained.")
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private struct ConsistencyFamily: View {
    let entry: ExtrasEntry
    @Environment(\.widgetFamily) private var family

    init(entry: ExtrasEntry) { self.entry = entry }

    var body: some View {
        ConsistencyWidgetView(
            training: entry.extras?.training, today: entry.today, style: family == .systemMedium ? .wide : .squares)
    }
}

struct WeeksInARowWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.weeksInARow, provider: ExtrasProvider()) { entry in
            ConsistencyWidgetView(training: entry.extras?.training, today: entry.today, style: .row)
                .containerBackground(WidgetColor.background, for: .widget)
        }
        .configurationDisplayName("Weeks in a row")
        .description("How long you have kept training.")
        .supportedFamilies([.systemSmall])
        .contentMarginsDisabled()
    }
}

/// The Lock Screen: the next workout, or in a circle the sleep score.
struct MorningWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.morning, provider: ExtrasProvider()) { entry in
            MorningFamily(entry: entry).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Next workout and sleep")
        .description("Today's next workout, or last night's Garmin sleep score.")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular])
    }
}

private struct MorningFamily: View {
    let entry: ExtrasEntry
    @Environment(\.widgetFamily) private var family

    init(entry: ExtrasEntry) { self.entry = entry }

    var body: some View {
        MorningWidgetView(morning: entry.morning, part: family == .accessoryCircular ? .sleep : .workout)
    }
}

struct HrvWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetKinds.hrv, provider: ExtrasProvider()) { entry in
            MorningWidgetView(morning: entry.morning, part: .hrv).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("HRV")
        .description("Last night's heart rate variability from Garmin.")
        .supportedFamilies([.accessoryCircular])
    }
}
