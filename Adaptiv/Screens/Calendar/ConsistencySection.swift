import AdaptivKit
import SwiftUI

/// The last half year, a square per day, darker with more training.
struct ConsistencySection: View {
    let map: CalendarHeatMap
    @State private var selected: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Consistency", detail: reading ?? "Last 6 months", size: 20)
            HStack(alignment: .firstTextBaseline, spacing: 26) {
                figure(map.daysPerWeek, "days a week")
                figure(map.weeksInARow, map.rowLabel)
            }
            HeatMap(map: map, selected: $selected)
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

    private var reading: String? {
        guard let selected, map.columns.indices.contains(selected / 7) else { return nil }
        return map.columns[selected / 7].readings[selected % 7]
    }

    private func figure(_ value: String, _ label: String) -> some View {
        (Text(value).font(.dm(26)).foregroundStyle(Theme.foreground)
            + Text(" \(label)").font(.dm(14)).foregroundStyle(Theme.muted))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

private struct HeatMap: View {
    let map: CalendarHeatMap
    /// The day the finger is on: 7 for each week, and the day in it.
    @Binding var selected: Int?

    private static let gap: CGFloat = 3
    private static let monthHeight: CGFloat = 14

    var body: some View {
        GeometryReader { proxy in
            let gap = Self.gap
            let side = side(proxy.size.width)
            HStack(alignment: .top, spacing: gap) {
                ForEach(Array(map.columns.enumerated()), id: \.element.id) { place, column in
                    VStack(spacing: gap) {
                        Text(column.month ?? " ")
                            .font(.dm(12))
                            .foregroundStyle(Theme.muted)
                            .fixedSize()
                            .frame(width: side, height: Self.monthHeight, alignment: .leading)
                        ForEach(column.levels.indices, id: \.self) { index in
                            if let level = column.levels[index] {
                                Self.square(level).frame(width: side, height: side)
                                    .overlay {
                                        if selected == place * 7 + index {
                                            RoundedRectangle(cornerRadius: 4)
                                                .strokeBorder(Theme.foreground, lineWidth: 2)
                                                .padding(-2)
                                        }
                                    }
                            } else {
                                Color.clear.frame(width: side, height: side)
                            }
                        }
                    }
                }
            }
        }
        .aspectRatio(CGFloat(max(map.columns.count, 1)) / 8.4, contentMode: .fit)
        .holdToRead($selected) { point, size in
            let step = side(size.width) + Self.gap
            guard step > 0 else { return nil }
            let column = min(Int(point.x / step), map.columns.count - 1)
            let day = min(max(Int((point.y - Self.monthHeight - Self.gap) / step), 0), 6)
            // On a day still to come: the last one before it.
            return map.columns[column].levels.prefix(day + 1).lastIndex { $0 != nil }.map { column * 7 + $0 }
        }
        .accessibilityElement()
        .accessibilityLabel(map.accessibilityLabel)
    }

    private func side(_ width: CGFloat) -> CGFloat {
        (width - Self.gap * CGFloat(map.columns.count - 1)) / CGFloat(max(map.columns.count, 1))
    }

    static func square(_ level: Int) -> some View {
        let color = [Theme.heat0, Theme.heat1, Theme.heat2, Theme.heat3, Theme.heat4][min(max(level, 0), 4)]
        return RoundedRectangle(cornerRadius: 3).fill(color)
    }
}
