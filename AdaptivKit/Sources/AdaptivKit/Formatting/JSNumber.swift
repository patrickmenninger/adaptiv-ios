import Foundation

/// JavaScript's rounding and number formatting, so ported strings match the web app exactly.
enum JSNumber {
    /// `Math.round`: halves go toward positive infinity.
    static func round(_ value: Double) -> Double {
        let floor = value.rounded(.down)
        let result = value - floor >= 0.5 ? floor + 1 : floor
        return result == 0 && value.sign == .minus ? -0.0 : result
    }

    /// `Math.round(v * 10 ** places) / 10 ** places`.
    static func round(_ value: Double, places: Int) -> Double {
        var factor = 1.0
        for _ in 0..<places { factor *= 10 }
        return round(value * factor) / factor
    }

    /// `String(value)`: the shortest digits that round-trip, without a trailing ".0".
    static func string(_ value: Double) -> String {
        if value.isNaN { return "NaN" }
        if value.isInfinite { return value < 0 ? "-Infinity" : "Infinity" }
        if value == 0 { return "0" }

        // Swift gives the same shortest digits; only the layout differs.
        let parts = abs(value).description.split(separator: "e")
        let mantissa = parts[0].split(separator: ".", omittingEmptySubsequences: false)
        let whole = String(mantissa[0])
        var digits = whole + (mantissa.count > 1 ? String(mantissa[1]) : "")
        var point = whole.count + (parts.count > 1 ? Int(parts[1]) ?? 0 : 0)
        while digits.hasPrefix("0") {
            digits.removeFirst()
            point -= 1
        }
        while digits.hasSuffix("0") { digits.removeLast() }

        let sign = value < 0 ? "-" : ""
        let count = digits.count
        if count <= point, point <= 21 {
            return sign + digits + String(repeating: "0", count: point - count)
        }
        if point > 0, point <= 21 {
            return sign + digits.prefix(point) + "." + digits.dropFirst(point)
        }
        if point > -6, point <= 0 {
            return sign + "0." + String(repeating: "0", count: -point) + digits
        }
        let exponent = point - 1
        let tail = count > 1 ? "." + String(digits.dropFirst()) : ""
        return sign + String(digits.prefix(1)) + tail + "e" + (exponent < 0 ? "" : "+") + String(exponent)
    }

    /// `value.toFixed(2)`, rounding the exact binary value with ties away from zero.
    static func fixed2(_ value: Double) -> String {
        if value == 0 { return "0.00" }
        // `%.2f` rounds the exact value but sends ties to even. A double lies exactly between two
        // hundredths only when it is an odd number of eighths, so nudge just those upward.
        let eighths = abs(value) * 8
        if eighths == eighths.rounded(.down), eighths.truncatingRemainder(dividingBy: 2) == 1 {
            let magnitude = String(format: "%.2f", abs(value).nextUp)
            return value < 0 ? "-" + magnitude : magnitude
        }
        return String(format: "%.2f", value)
    }

    /// `value.toLocaleString("en-US")` for values with at most three decimals.
    static func grouped(_ value: Double) -> String {
        let text = string(abs(value))
        let parts = text.split(separator: ".", maxSplits: 1)
        let whole = Array(parts[0])
        var result = value.sign == .minus ? "-" : ""
        for (index, digit) in whole.enumerated() {
            if index > 0, (whole.count - index) % 3 == 0 { result.append(",") }
            result.append(digit)
        }
        if parts.count > 1 { result += "." + parts[1] }
        return result
    }
}
