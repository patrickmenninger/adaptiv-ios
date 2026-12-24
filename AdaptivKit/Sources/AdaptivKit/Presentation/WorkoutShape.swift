import Foundation

/// A cardio workout as a row of bars: wide is long, tall is hard. For the eye only, so a step without a
/// known time gets a likely width.
public struct WorkoutShape: Sendable, Equatable {
    public enum Tone: Sendable, Equatable {
        case effort, easy
        /// A gap.
        case rest
    }

    public struct Bar: Sendable, Equatable {
        /// Part of the whole width, 0 to 1.
        public let width: Double
        /// 0 to 1.
        public let height: Double
        public let tone: Tone
        /// "Active 2 of 6, 10 min, 4:50–5:00 /km".
        public let reading: String
    }

    public let bars: [Bar]
    /// Only when every step has a time, its own or from distance and pace.
    public let seconds: Double?
    /// Some step goes by distance.
    public let isAbout: Bool
    /// Metres, only when every step but the rests has a distance.
    public let distanceM: Double?
    public let efforts: Int
    /// "10 min" or "800 m" when every effort is as long.
    public let effortLength: String?

    public init(_ steps: [StructureChart.Step], sport: Sport, unit: DistanceUnit, paceUnit: PaceUnit = .km) {
        let widths = steps.map { Self.guess($0, sport) }
        let total = widths.reduce(0, +)
        let readings = StructureChart.readings(steps, sport: sport.rawValue, unit: unit, paceUnit: paceUnit)
        bars = zip(zip(steps, widths), readings).map { step, reading in
            Bar(
                width: total > 0 ? step.1 / total : 0, height: Self.height(step.0), tone: Self.tone(step.0.stepType),
                reading: reading)
        }
        let times = steps.compactMap { StructureChart.time($0).seconds }
        seconds = !steps.isEmpty && times.count == steps.count ? times.reduce(0, +) : nil
        isAbout = steps.contains { ($0.durationS ?? 0) <= 0 && $0.distanceM != nil }
        let moving = steps.filter { $0.stepType != "rest" }
        let distances = moving.compactMap(\.distanceM)
        distanceM = !moving.isEmpty && distances.count == moving.count ? distances.reduce(0, +) : nil

        let active = steps.filter { $0.stepType == "active" }
        efforts = active.count
        if let first = active.first,
            active.allSatisfy({ $0.durationS == first.durationS && $0.distanceM == first.distanceM })
        {
            effortLength = first.durationS.map(Self.length)
                ?? first.distanceM.map { UnitFormat.formatSportDistance($0, sport: sport.rawValue, unit) }
        } else {
            effortLength = nil
        }
    }

    /// "8 min", "45 sec" or "1:30".
    static func length(_ seconds: Double) -> String {
        let whole = Int(seconds.rounded())
        if whole % 60 == 0 { return "\(whole / 60) min" }
        return whole < 60 ? "\(whole) sec" : DurationText.format(seconds: seconds)
    }

    private static func tone(_ type: String) -> Tone {
        switch type {
        case "active": .effort
        case "rest": .rest
        default: .easy
        }
    }

    private static func height(_ step: StructureChart.Step) -> Double {
        if step.stepType != "rest", let zone = step.targets.first(where: { $0.metric == .hrZone }) {
            return min(1, 0.15 + 0.16 * (zone.low + zone.high) / 2)
        }
        return switch step.stepType {
        case "warmup": 0.45
        case "recovery": 0.3
        case "cooldown": 0.38
        case "rest": 0.06
        default: 0.86
        }
    }

    private static func guess(_ step: StructureChart.Step, _ sport: Sport) -> Double {
        if let seconds = StructureChart.time(step).seconds { return seconds }
        if let distance = step.distanceM, distance > 0 {
            // A usual speed, in seconds per metre.
            let pace =
                switch sport {
                case .swim: 1.2
                case .bike: 0.12
                case .run, .other: 0.36
                }
            return distance * pace
        }
        return step.stepType == "rest" || step.stepType == "recovery" ? 60 : 300
    }
}
