import AdaptivKit
import SwiftUI

/// The last half year, a square per day, darker with more training.
struct ConsistencySection: View {
    let map: CalendarHeatMap

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Consistency", detail: "Last 6 months", size: 20)
            HStack(alignment: .firstTextBaseline, spacing: 26) {
                figure(map.daysPerWeek, "days a week")
                figure(map.weeksInARow, map.rowLabel)
            }
            HeatMap(map: map)
            HStack(spacing: 4) {
                Spacer()
                Text("Rest")
                ForEach(0..<5, id: \.self) { HeatMap.square($0).frame(width: 11, height: 11) }
                Text("2h or more")
            }
            .font(.dm(12))
            .foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
        }
        .onAppear { Usage.count(.calendarConsistency) }
    }

    private func figure(_ value: String, _ label: String) -> some View {
        (Text(value).font(.dm(26)).foregroundStyle(Theme.foreground)
            + Text(" \(label)").font(.dm(14)).foregroundStyle(Theme.muted))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// The squares alone, for the page and the widget.
struct HeatMap: View {
    let map: CalendarHeatMap
    var showsMonths = true

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 3
            let side = (proxy.size.width - gap * CGFloat(map.columns.count - 1)) / CGFloat(max(map.columns.count, 1))
            HStack(alignment: .top, spacing: gap) {
                ForEach(map.columns) { column in
                    VStack(spacing: gap) {
                        if showsMonths {
                            Text(column.month ?? " ")
                                .font(.dm(12))
                                .foregroundStyle(Theme.muted)
                                .fixedSize()
                                .frame(width: side, height: 14, alignment: .leading)
                        }
                        ForEach(column.levels.indices, id: \.self) { index in
                            if let level = column.levels[index] {
                                Self.square(level).frame(width: side, height: side)
                            } else {
                                Color.clear.frame(width: side, height: side)
                            }
                        }
                    }
                }
            }
        }
        .aspectRatio(CGFloat(max(map.columns.count, 1)) / (showsMonths ? 8.4 : 7), contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel(map.accessibilityLabel)
    }

    static func square(_ level: Int) -> some View {
        let color = [Theme.heat0, Theme.heat1, Theme.heat2, Theme.heat3, Theme.heat4][min(max(level, 0), 4)]
        return RoundedRectangle(cornerRadius: 3).fill(color)
    }
}
