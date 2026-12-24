import Foundation

// Port of the form schema of `domain/sessions/cardio-results.ts`: typed text to what is sent.
// A blank field is nil, "not entered", never 0.

/// The results as typed.
public struct CardioResultsForm: Sendable, Equatable, Codable {
    public var duration = ""
    public var distance = ""
    public var avgHr = ""
    public var maxHr = ""
    public var avgPower = ""
    public var avgCadence = ""
    public var elevationGain = ""
    public var notes = ""

    public static let maxDistanceM = 9_999_999.9
    public static let notesLimit = 1000

    public struct Problem: Error, Sendable, Equatable {
        public let message: String
    }

    public init() {}

    /// The fields of saved results.
    public init(_ results: CardioResults?, sport: String?, distanceUnit: DistanceUnit) {
        guard let results else { return }
        duration = results.durationS.map { DurationText.format(seconds: Double($0)) } ?? ""
        distance =
            results.distanceM.map {
                UnitFormat.distanceInputValue($0, Self.lengthUnit(sport: sport, distanceUnit: distanceUnit))
            } ?? ""
        avgHr = results.avgHrBpm.map(String.init) ?? ""
        maxHr = results.maxHrBpm.map(String.init) ?? ""
        avgPower = results.avgPowerW.map(String.init) ?? ""
        avgCadence = results.avgCadence.map(String.init) ?? ""
        elevationGain = results.elevationGainM.map { JSNumber.string($0) } ?? ""
        notes = results.notes ?? ""
    }

    /// Swims are entered in metres, everything else in the profile's unit.
    public static func lengthUnit(sport: String?, distanceUnit: DistanceUnit) -> LengthUnit {
        if sport == "swim" { return .m }
        return distanceUnit == .mi ? .mi : .km
    }

    private func number(_ text: String, _ what: String) throws(Problem) -> Double? {
        var trimmed = jsTrim(text)
        if trimmed.isEmpty { return nil }
        if let comma = trimmed.firstIndex(of: ",") { trimmed.replaceSubrange(comma...comma, with: ".") }
        guard case .number(let value) = PlanNumber.parse(trimmed) else {
            throw Problem(message: "\(what) must be a number.")
        }
        return value
    }

    private func whole(_ text: String, _ what: String, _ range: ClosedRange<Int>) throws(Problem) -> Int? {
        guard let value = try number(text, what) else { return nil }
        guard value == value.rounded() else { throw Problem(message: "\(what) must be a whole number.") }
        guard value >= Double(range.lowerBound), value <= Double(range.upperBound) else {
            throw Problem(message: "\(what) must be \(range.lowerBound) to \(range.upperBound).")
        }
        return Int(value)
    }

    /// What is sent, or the first thing to fix.
    public func results(unit: LengthUnit) throws(Problem) -> CardioResults {
        var durationS: Int?
        switch DurationText.parse(duration) {
        case .empty: break
        case .raw:
            throw Problem(message: "Enter the duration as h:mm:ss or m:ss, for example 45:30.")
        case .seconds(let seconds):
            guard seconds == seconds.rounded() else {
                throw Problem(message: "Duration must be a whole number of seconds.")
            }
            guard seconds >= 1 else { throw Problem(message: "Duration must be at least 1 second.") }
            guard seconds <= 86400 else { throw Problem(message: "Duration must be at most 24 hours.") }
            durationS = Int(seconds)
        }
        let typedDistance = try number(distance, "Distance")
        if let typedDistance, typedDistance <= 0 { throw Problem(message: "Distance must be more than 0.") }
        let avg = try whole(avgHr, "Average heart rate", 25...250)
        let max = try whole(maxHr, "Max heart rate", 25...250)
        let power = try whole(avgPower, "Average power", 0...2500)
        let cadence = try whole(avgCadence, "Average cadence", 0...300)
        let elevation = try number(elevationGain, "Elevation gain")
        if let elevation {
            guard elevation >= 0 else { throw Problem(message: "Elevation gain must be 0 or more.") }
            guard elevation <= 99999 else { throw Problem(message: "Elevation gain is too large.") }
        }
        let text = jsTrim(notes)
        guard text.utf16.count <= Self.notesLimit else {
            throw Problem(message: "Notes must be at most 1000 characters.")
        }
        let metres = typedDistance.map { UnitFormat.toMetres($0, unit) }
        if let metres, metres > Self.maxDistanceM { throw Problem(message: "Distance is too large.") }
        if let avg, let max, max < avg {
            throw Problem(message: "Max heart rate cannot be below the average.")
        }
        return CardioResults(
            durationS: durationS, distanceM: metres, avgHrBpm: avg, maxHrBpm: max, avgPowerW: power,
            avgCadence: cadence, elevationGainM: elevation.map { JSNumber.round($0, places: 1) },
            notes: text.isEmpty ? nil : text)
    }
}
