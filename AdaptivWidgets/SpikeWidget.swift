import SwiftUI
import WidgetKit

struct SpikeEntry: TimelineEntry {
    let date: Date
    let bundleID: String
    let groupID: String
    let method: String
    let defaultsValue: String
    let fileValue: String

    static func current() -> SpikeEntry {
        let resolution = AppGroup.resolve()
        let store = SharedStore(resolution: resolution)
        return SpikeEntry(
            date: .now,
            bundleID: resolution.bundleID,
            groupID: resolution.groupID ?? "none",
            method: resolution.method.rawValue,
            defaultsValue: store.readDefaults(),
            fileValue: store.readFile()
        )
    }
}

struct SpikeProvider: TimelineProvider {
    func placeholder(in context: Context) -> SpikeEntry {
        SpikeEntry(date: .now, bundleID: "-", groupID: "-", method: "-", defaultsValue: "-", fileValue: "-")
    }

    func getSnapshot(in context: Context, completion: @escaping (SpikeEntry) -> Void) {
        completion(SpikeEntry.current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<SpikeEntry>) -> Void) {
        let entry = SpikeEntry.current()
        completion(Timeline(entries: [entry], policy: .after(Date.now.addingTimeInterval(15 * 60))))
    }
}

struct SpikeWidgetView: View {
    let entry: SpikeEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("Widget spike").font(.caption.bold())
            line("group", entry.groupID)
            line("method", entry.method)
            line("defaults", entry.defaultsValue)
            line("file", entry.fileValue)
            if family == .systemMedium {
                line("bundle", entry.bundleID)
            }
        }
        .font(.system(size: 9, design: .monospaced))
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func line(_ title: String, _ value: String) -> some View {
        Text("\(title): \(value)").lineLimit(2).minimumScaleFactor(0.6)
    }
}

struct SpikeWidget: Widget {
    let kind = "SpikeWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SpikeProvider()) { entry in
            SpikeWidgetView(entry: entry)
        }
        .configurationDisplayName("Adaptiv spike")
        .description("Shows the shared App Group data.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
