import Foundation

// Port of `domain/sessions/weight-limit.ts`.

public enum WeightLimit {
    /// The server's cap on a set's weight.
    public static let maxKg = 1000.0

    /// "0 to 2,204.6 lb".
    public static func rangeText(_ unit: WeightUnit) -> String {
        "0 to \(JSNumber.grouped(UnitFormat.fromKg(maxKg, unit))) \(unit.rawValue)"
    }

    /// "Weight must be 0 to 2,204.6 lb".
    public static func message(_ unit: WeightUnit) -> String {
        "Weight must be \(rangeText(unit))"
    }

    /// The error for a typed weight (display unit), or nil. Compared in kg; `exactKg` wins.
    public static func check(_ weight: Double?, unit: WeightUnit, exactKg: Double? = nil) -> String? {
        guard let weight else { return nil }
        guard weight.isFinite, weight >= 0 else { return message(unit) }
        return (exactKg ?? UnitFormat.toKg(weight, unit)) > maxKg ? message(unit) : nil
    }
}
