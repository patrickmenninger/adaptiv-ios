import Foundation

/// The logic of `domain/activities/chart.ts` without its SVG path: the app draws with Swift Charts.
public enum ActivityChart {
    /// How a chart writes its values: whole numbers, or m:ss (the value is already seconds per the
    /// display unit).
    public enum ValueKind: Sendable {
        case number, pace
    }

    public struct Point: Sendable, Equatable {
        /// Seconds, as in the samples.
        public let t: Double
        public let value: Double
    }

    public struct Tick: Sendable, Equatable {
        public let t: Double
        /// Minutes since the start, such as "10m".
        public let label: String
    }

    public struct Series: Sendable, Equatable {
        /// Runs without a gap. A missing value ends a run; a lone value is a run of one.
        public let segments: [[Point]]
        /// Of the recorded values.
        public let min: Double
        public let max: Double
        public let ticks: [Tick]

        /// `min...max`, widened when the series is flat so that its line is not on an edge.
        public var domain: ClosedRange<Double> {
            guard min == max else { return min...max }
            let pad = Swift.max(1, abs(min) * 0.05)
            return (min - pad)...(max + pad)
        }
    }

    /// Ticks every 5, 10 or 30 minutes depending on the length; `t` counts from the start.
    public static func timeTicks(durationS: Double) -> [Tick] {
        guard durationS > 0 else { return [] }
        let step: Double = durationS <= 1200 ? 300 : durationS <= 7200 ? 600 : 1800
        return stride(from: step, to: durationS, by: step).map {
            Tick(t: $0, label: "\(JSNumber.string($0 / 60))m")
        }
    }

    /// Nil when nothing was recorded.
    public static func series(t: [Double], values: [Double?]) -> Series? {
        let count = Swift.min(t.count, values.count)
        var segments: [[Point]] = []
        var run: [Point] = []
        var low = Double.infinity
        var high = -Double.infinity
        for index in 0..<count {
            guard let value = values[index], value.isFinite else {
                if !run.isEmpty { segments.append(run) }
                run = []
                continue
            }
            low = Swift.min(low, value)
            high = Swift.max(high, value)
            run.append(Point(t: t[index], value: value))
        }
        if !run.isEmpty { segments.append(run) }
        guard !segments.isEmpty else { return nil }
        let start = t[0]
        let span = Swift.max(1, t[count - 1] - start)
        let ticks = timeTicks(durationS: span).map { Tick(t: start + $0.t, label: $0.label) }
        return Series(segments: segments, min: low, max: high, ticks: ticks)
    }

    public static func formatValue(_ value: Double, kind: ValueKind) -> String {
        switch kind {
        case .pace: UnitFormat.paceToInput(value, .km)
        case .number: JSNumber.string(JSNumber.round(value))
        }
    }

    /// The value bubble at one sample.
    public struct SampleTip: Sendable, Equatable {
        /// Time since the start.
        public let time: String
        /// The unit; empty when there is no value.
        public let label: String
        public let value: String
    }

    /// Nothing recorded says so, never 0.
    public static func sampleTip(elapsedS: Double, value: Double?, kind: ValueKind, unit: String) -> SampleTip {
        let text = value.flatMap { $0.isFinite ? formatValue($0, kind: kind) : nil }
        return SampleTip(
            time: DurationText.format(seconds: JSNumber.round(elapsedS)),
            label: text == nil ? "" : unit, value: text ?? "No data")
    }

    /// The spoken summary of a chart.
    public static func ariaSummary(
        label: String, unit: String, min: Double, max: Double, durationS: Double
    ) -> String {
        let minutes = Swift.max(1, JSNumber.round(durationS / 60))
        func text(_ value: Double) -> String {
            JSNumber.string(abs(value) >= 100 ? JSNumber.round(value) : JSNumber.round(value * 10) / 10)
        }
        return jsTrim("\(label) over \(JSNumber.string(minutes)) minutes, from \(text(min)) to \(text(max)) \(unit)")
    }
}
