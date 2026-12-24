import AdaptivKit
import SwiftUI

/// The last 7 days, uncovered by the card: each graph comes in as the card passes it and then draws itself.
struct RecoveryGraphs: View {
    let state: RecoveryState
    /// How far the card is down, 0 to 1.
    let shown: CGFloat
    let retry: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let view = state.content?.value {
                    let graphs = HomeGraphs(view)
                    part(0.2) { SleepGraph(graphs: graphs, isDrawn: $0) }
                    part(0.4) { HRVGraph(graphs: graphs, isDrawn: $0) }
                    part(0.6) { RestingGraph(graphs: graphs, isDrawn: $0) }
                    part(0.75) { BatteryGraph(graphs: graphs, isDrawn: $0) }
                    RecoveryLink()
                } else if let error = state.error {
                    Text(error.message).font(.dm(15)).foregroundStyle(Theme.skyText)
                    if error.isRetryable { Button("Try again", action: retry).buttonStyle(.pill(.white)) }
                } else {
                    ProgressView().tint(.white).frame(maxWidth: .infinity, minHeight: 120)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .refreshable { retry() }
    }

    private func part<Graph: View>(_ from: CGFloat, @ViewBuilder _ graph: (Bool) -> Graph) -> some View {
        let isIn = shown >= from
        return graph(isIn)
            .opacity(isIn ? 1 : 0)
            .offset(y: isIn ? 0 : 14)
            .animation(.easeOut(duration: 0.35), value: isIn)
    }
}

/// The full Recovery page: longer ranges, stress and training load.
private struct RecoveryLink: View {
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        Button("30 and 90 days") { navigator.open(.recovery) }
            .font(.dm(15, .medium))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 44)
    }
}

private struct GraphTitle: View {
    let title: String
    let detail: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.dm(17, .medium)).foregroundStyle(.white)
            Spacer(minLength: 8)
            if let detail { Text(detail).font(.dm(14)).foregroundStyle(Theme.skyText) }
        }
    }
}

/// The letters under a graph.
private struct DayLetters: View {
    let days: [HomeGraphs.Day]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(days) { day in
                Text(day.letter)
                    .font(.dm(12, day.isToday ? .bold : .regular))
                    .foregroundStyle(day.isToday ? .white : Theme.skyText)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.trailing, GraphLayout.margin)
        .accessibilityHidden(true)
    }
}

private enum GraphLayout {
    /// The room for the scale on the right.
    static let margin: CGFloat = 30

    static func x(_ index: Int, width: CGFloat) -> CGFloat { (CGFloat(index) + 0.5) * (width - margin) / 7 }
}

private struct SleepGraph: View {
    let graphs: HomeGraphs
    let isDrawn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            GraphTitle(title: "Sleep", detail: graphs.sleepText)
            HStack(spacing: 16) {
                ForEach(HomeGraphs.Stage.allCases, id: \.self) { stage in
                    HStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 3).fill(Self.color(stage)).frame(width: 8, height: 8)
                        Text(stage.rawValue).font(.dm(13)).foregroundStyle(Theme.skyText)
                    }
                }
            }
            GeometryReader { proxy in
                let size = proxy.size
                let tallest = max(graphs.nights.compactMap { $0?.heightS }.max() ?? 0, HomeGraphs.sleepLineS) * 1.06
                let line = size.height * (1 - HomeGraphs.sleepLineS / tallest)
                Path { path in
                    path.move(to: CGPoint(x: 0, y: line))
                    path.addLine(to: CGPoint(x: size.width - GraphLayout.margin, y: line))
                }
                .stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                Text("8h").font(.dm(12)).foregroundStyle(Theme.skyText)
                    .position(x: size.width - 10, y: line)
                ForEach(graphs.nights.indices, id: \.self) { index in
                    if let night = graphs.nights[index] {
                        bar(night)
                            .frame(width: 22, height: size.height * night.heightS / tallest)
                            .clipShape(RoundedRectangle(cornerRadius: 5))
                            .scaleEffect(y: isDrawn ? 1 : 0, anchor: .bottom)
                            .animation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.6).delay(Double(index) * 0.045), value: isDrawn)
                            .position(
                                x: GraphLayout.x(index, width: size.width),
                                y: size.height * (1 - night.heightS / tallest / 2))
                    }
                }
            }
            .frame(height: 116)
            .accessibilityElement()
            .accessibilityLabel(graphs.spokenSleep)
            DayLetters(days: graphs.days)
        }
    }

    private func bar(_ night: HomeGraphs.Night) -> some View {
        GeometryReader { proxy in
            VStack(spacing: 1.5) {
                if night.stages.isEmpty {
                    Color.white.opacity(0.55)
                } else {
                    let room = proxy.size.height - 1.5 * CGFloat(night.stages.count - 1)
                    ForEach(night.stages.reversed(), id: \.stage) { part in
                        Self.color(part.stage).frame(height: max(room * part.seconds / night.heightS, 0))
                    }
                }
            }
        }
    }

    static func color(_ stage: HomeGraphs.Stage) -> Color {
        switch stage {
        case .deep: Theme.stDeep
        case .light: Theme.stLight
        case .rem: Theme.stRem
        case .awake: Theme.stAwake
        }
    }
}

/// A white line over the days; a missing day breaks it.
private struct DayLine: View {
    let values: [Double?]
    let scale: ClosedRange<Double>
    let isDrawn: Bool
    var lastColor = Color.white

    var body: some View {
        GeometryReader { proxy in
            let points = values.enumerated().map { index, value in
                value.map { CGPoint(x: GraphLayout.x(index, width: proxy.size.width), y: y($0, proxy.size.height)) }
            }
            Path { path in
                var isDown = false
                for point in points {
                    guard let point else {
                        isDown = false
                        continue
                    }
                    if isDown { path.addLine(to: point) } else { path.move(to: point) }
                    isDown = true
                }
            }
            .trim(from: 0, to: isDrawn ? 1 : 0)
            .stroke(.white, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            .animation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.7), value: isDrawn)
            // A day between two gaps has no line, so it gets a point.
            ForEach(points.indices, id: \.self) { index in
                if let point = points[index], index < points.count - 1, points[index + 1] == nil,
                    index == 0 || points[index - 1] == nil
                {
                    Circle().fill(.white).frame(width: 6, height: 6).position(point).opacity(isDrawn ? 1 : 0)
                }
            }
            if let last = points.last ?? nil {
                Circle().fill(lastColor).frame(width: 11, height: 11).position(last)
                    .opacity(isDrawn ? 1 : 0)
                    .animation(.easeOut(duration: 0.25).delay(0.6), value: isDrawn)
            }
        }
    }

    private func y(_ value: Double, _ height: CGFloat) -> CGFloat { Self.y(value, scale, height) }

    static func y(_ value: Double, _ scale: ClosedRange<Double>, _ height: CGFloat) -> CGFloat {
        height * (1 - (value - scale.lowerBound) / (scale.upperBound - scale.lowerBound))
    }
}

private struct ScaleLabel: View {
    let value: Double
    var color = Theme.skyText

    var body: some View {
        Text(value, format: .number.precision(.fractionLength(0))).font(.dm(12)).foregroundStyle(color)
    }
}

private struct HRVGraph: View {
    let graphs: HomeGraphs
    let isDrawn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            GraphTitle(title: "HRV", detail: graphs.hrvText)
            if let scale = HomeGraphs.scale(graphs.hrv, band: graphs.hrvBand) {
                let last = graphs.hrv.last ?? nil
                let isLow = last.map { value in graphs.hrvBand.map { value < $0.lowerBound } ?? false } ?? false
                ZStack {
                    GeometryReader { proxy in
                        let size = proxy.size
                        if let band = graphs.hrvBand {
                            let top = DayLine.y(band.upperBound, scale, size.height)
                            let bottom = DayLine.y(band.lowerBound, scale, size.height)
                            RoundedRectangle(cornerRadius: 8).fill(.white.opacity(0.17))
                                .frame(width: size.width - GraphLayout.margin, height: bottom - top)
                                .offset(y: top)
                            ScaleLabel(value: band.upperBound).position(x: size.width - 10, y: top)
                            ScaleLabel(value: band.lowerBound).position(x: size.width - 10, y: bottom)
                        }
                        if let last, isLow {
                            ScaleLabel(value: last, color: Theme.skyLow)
                                .position(x: size.width - 10, y: DayLine.y(last, scale, size.height) + 6)
                        }
                    }
                    DayLine(values: graphs.hrv, scale: scale, isDrawn: isDrawn, lastColor: isLow ? Theme.skyLow : .white)
                }
                .frame(height: 88)
                .accessibilityElement()
                .accessibilityLabel(graphs.spoken("HRV", graphs.hrv, unit: "ms"))
                DayLetters(days: graphs.days)
            } else {
                NoGraphData()
            }
        }
    }
}

private struct RestingGraph: View {
    let graphs: HomeGraphs
    let isDrawn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            GraphTitle(title: "Resting heart rate", detail: graphs.restingText)
            if let scale = HomeGraphs.scale(graphs.restingHeartRate) {
                let known = graphs.restingHeartRate.compactMap { $0 }
                ZStack {
                    GeometryReader { proxy in
                        let size = proxy.size
                        ForEach(Array(Set([known.min(), known.max()].compactMap { $0 })), id: \.self) { value in
                            let y = DayLine.y(value, scale, size.height)
                            Rectangle().fill(.white.opacity(0.18))
                                .frame(width: size.width - GraphLayout.margin, height: 1)
                                .offset(y: y)
                            ScaleLabel(value: value).position(x: size.width - 10, y: y)
                        }
                    }
                    DayLine(values: graphs.restingHeartRate, scale: scale, isDrawn: isDrawn)
                }
                .frame(height: 76)
                .accessibilityElement()
                .accessibilityLabel(graphs.spoken("Resting heart rate", graphs.restingHeartRate, unit: "bpm"))
                DayLetters(days: graphs.days)
            } else {
                NoGraphData()
            }
        }
    }
}

private struct BatteryGraph: View {
    let graphs: HomeGraphs
    let isDrawn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            GraphTitle(title: "Body Battery", detail: graphs.batteryText)
            if graphs.battery.contains(where: { $0 != nil }) {
                GeometryReader { proxy in
                    let size = proxy.size
                    // Room for the numbers above and below.
                    let y = { (value: Double) in 18 + (size.height - 36) * (1 - value / 100) }
                    ForEach(graphs.battery.indices, id: \.self) { index in
                        if let day = graphs.battery[index] {
                            let x = GraphLayout.x(index, width: size.width)
                            let isToday = graphs.days[index].isToday
                            Capsule()
                                .fill(isToday ? .white : .white.opacity(0.55))
                                .frame(width: 14, height: max(y(day.bottom) - y(day.top), 14))
                                .scaleEffect(y: isDrawn ? 1 : 0, anchor: .top)
                                .animation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.6).delay(Double(index) * 0.045), value: isDrawn)
                                .position(x: x, y: (y(day.top) + max(y(day.bottom), y(day.top) + 14)) / 2)
                            Text(day.top, format: .number.precision(.fractionLength(0)))
                                .font(.dm(12, .semibold)).foregroundStyle(.white)
                                .position(x: x, y: y(day.top) - 10)
                            Text(day.bottom, format: .number.precision(.fractionLength(0)))
                                .font(.dm(12)).foregroundStyle(Theme.skyText)
                                .position(x: x, y: max(y(day.bottom), y(day.top) + 14) + 10)
                        }
                    }
                }
                .frame(height: 122)
                .accessibilityElement()
                .accessibilityLabel(graphs.spokenBattery)
                DayLetters(days: graphs.days)
            } else {
                NoGraphData()
            }
        }
    }
}

private struct NoGraphData: View {
    var body: some View {
        Text("No Garmin data in the last 7 days.")
            .font(.dm(14))
            .foregroundStyle(Theme.skyText)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}
