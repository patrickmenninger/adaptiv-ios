import Foundation

public enum WeightUnit: String, Sendable, Codable, CaseIterable {
    case kg, lb
}

public enum DistanceUnit: String, Sendable, Codable, CaseIterable {
    case km, mi
}

/// Pace per km or per mile.
public enum PaceUnit: String, Codable, Hashable, Sendable {
    case km, mi
    /// Swims, whatever the profile says. Never sent or stored.
    case m100 = "100 m"

    /// The profile's choices.
    public static let profileUnits: [PaceUnit] = [.km, .mi]

    /// What a sport's pace is shown and typed in.
    public func forSport(_ sport: String?) -> PaceUnit {
        sport == Sport.swim.rawValue ? .m100 : self
    }

    public var metres: Double {
        switch self {
        case .km: 1000
        case .mi: UnitFormat.metresPerMile
        case .m100: 100
        }
    }
}

/// A length input unit: the profile distance unit, or metres (swim distances stay in metres).
public enum LengthUnit: String, Sendable, Codable, CaseIterable {
    case m, km, mi

    public init(_ unit: DistanceUnit) {
        self = unit == .mi ? .mi : .km
    }
}

/// Port of `domain/units.ts`. Storage is kg, metres and seconds per km.
public enum UnitFormat {
    public static let kgPerLb = 0.45359237
    public static let metresPerMile = 1609.344

    // MARK: Weight

    /// Display-unit value to kilograms, rounded to 2 decimals (storage precision).
    public static func toKg(_ value: Double, _ unit: WeightUnit) -> Double {
        JSNumber.round(unit == .lb ? value * kgPerLb : value, places: 2)
    }

    /// Kilograms to the display unit, rounded to 1 decimal.
    public static func fromKg(_ kg: Double, _ unit: WeightUnit) -> Double {
        JSNumber.round(unit == .lb ? kg / kgPerLb : kg, places: 1)
    }

    public static func formatWeight(_ kg: Double, _ unit: WeightUnit) -> String {
        "\(JSNumber.string(fromKg(kg, unit))) \(unit.rawValue)"
    }

    /// A total volume: converted exactly, then a whole number with a thousands separator.
    public static func formatVolume(_ kg: Double, _ unit: WeightUnit) -> String {
        "\(JSNumber.grouped(JSNumber.round(unit == .lb ? kg / kgPerLb : kg))) \(unit.rawValue)"
    }

    // MARK: Distance

    private static func metres(per unit: LengthUnit) -> Double {
        switch unit {
        case .mi: metresPerMile
        case .km: 1000
        case .m: 1
        }
    }

    /// Below 1 km "N m", else km with up to 2 decimals. Miles are always "X.XX mi".
    public static func formatDistance(_ m: Double, _ unit: DistanceUnit = .km) -> String {
        if unit == .mi { return "\(JSNumber.fixed2(m / metresPerMile)) mi" }
        return m < 1000 ? "\(JSNumber.string(m)) m" : "\(JSNumber.string(JSNumber.round(m / 10) / 100)) km"
    }

    /// The unit for inputs and pace: swims stay metric under the mile setting.
    /// To print a distance use `formatSportDistance`.
    public static func displayDistanceUnit(sport: String?, _ unit: DistanceUnit) -> DistanceUnit {
        sport == "swim" ? .km : unit
    }

    /// A swim in whole metres with a thousands separator, anything else per `formatDistance`.
    public static func formatSportDistance(_ m: Double, sport: String?, _ unit: DistanceUnit) -> String {
        sport == "swim" ? "\(JSNumber.grouped(JSNumber.round(m))) m" : formatDistance(m, unit)
    }

    /// Stored metres as a distance input shows them (up to 4 decimals).
    public static func distanceInputValue(_ m: Double, _ unit: LengthUnit) -> String {
        JSNumber.string(JSNumber.round(m / metres(per: unit), places: 4))
    }

    /// An input value to metres, rounded to 0.1 m.
    public static func toMetres(_ value: Double, _ unit: LengthUnit) -> Double {
        JSNumber.round(value * metres(per: unit), places: 1)
    }

    // MARK: Goal distance (stored as km)

    public static func goalDistanceToKm(_ value: Double, _ unit: DistanceUnit) -> Double {
        unit == .mi ? JSNumber.round((value * metresPerMile) / 1000, places: 3) : value
    }

    /// The largest whole distance in `unit` that is within `maxKm`.
    public static func maxGoalDistance(_ maxKm: Double, _ unit: DistanceUnit) -> Double {
        unit == .mi ? ((maxKm * 1000) / metresPerMile).rounded(.down) : maxKm
    }

    private static func goalDistance(_ km: Double, in unit: DistanceUnit) -> Double {
        unit == .mi ? JSNumber.round((km * 1000) / metresPerMile, places: 2) : km
    }

    public static func goalDistanceInputValue(_ km: Double, _ unit: DistanceUnit) -> String {
        JSNumber.string(goalDistance(km, in: unit))
    }

    public static func formatGoalDistance(_ km: Double, _ unit: DistanceUnit) -> String {
        let value = goalDistance(km, in: unit)
        return "\(unit == .mi ? JSNumber.grouped(value) : JSNumber.string(value)) \(unit.rawValue)"
    }

    // MARK: Pace

    private static func clock(_ totalSeconds: Double) -> String {
        let s = JSNumber.round(totalSeconds)
        return "\(JSNumber.string((s / 60).rounded(.down))):"
            + DurationText.pad2(JSNumber.string(s.truncatingRemainder(dividingBy: 60)))
    }

    /// Seconds per km as whole seconds per `unit`.
    private static func pace(_ secondsPerKm: Double, in unit: PaceUnit) -> Double {
        JSNumber.round(unit == .km ? secondsPerKm : (secondsPerKm * unit.metres) / 1000)
    }

    /// "4:40 /km" or "7:30 /mi".
    public static func formatPace(_ secondsPerKm: Double, _ unit: PaceUnit) -> String {
        "\(paceToInput(secondsPerKm, unit)) /\(unit.rawValue)"
    }

    /// The text a pace input shows (h:mm:ss from one hour up).
    public static func paceToInput(_ secondsPerKm: Double, _ unit: PaceUnit) -> String {
        let s = pace(secondsPerKm, in: unit)
        return s >= 3600 ? DurationText.format(seconds: s) : clock(s)
    }

    /// Pace text per `unit` to seconds per km, rounded to 0.1 s.
    public static func parsePace(_ text: String, _ unit: PaceUnit) -> ParsedDuration {
        let parsed = DurationText.parse(text)
        guard case .seconds(let p) = parsed else { return parsed }
        return .seconds(JSNumber.round(unit == .km ? p : (p * 1000) / unit.metres, places: 1))
    }
}
