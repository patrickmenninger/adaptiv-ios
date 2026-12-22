import Foundation

/// What a typed duration or pace means: the TypeScript `number | string | null`.
public enum ParsedDuration: Sendable, Equatable {
    /// Nothing was typed.
    case empty
    case seconds(Double)
    /// Not a valid time; passed on unchanged so the server rejects it.
    case raw(String)
}

/// Port of `domain/duration-text.ts`.
public enum DurationText {
    /// "m:ss" or "h:mm:ss".
    public static func parse(_ text: String) -> ParsedDuration {
        let trimmed = jsTrim(text)
        if trimmed.isEmpty { return .empty }
        let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3,
            parts.allSatisfy({ !$0.isEmpty && $0.utf8.allSatisfy { $0 >= 48 && $0 <= 57 } }),
            parts[parts.count - 1].utf8.count == 2,
            parts[parts.count - 2].utf8.count <= 2,
            let minutes = Double(parts[parts.count - 2]),
            let seconds = Double(parts[parts.count - 1])
        else { return .raw(trimmed) }
        let hasHours = parts.count == 3
        let hours = hasHours ? Double(parts[0]) ?? 0 : 0
        if seconds > 59 || (hasHours && minutes > 59) { return .raw(trimmed) }
        return .seconds(hours * 3600 + minutes * 60 + seconds)
    }

    public static func format(seconds s: Double) -> String {
        let hours = (s / 3600).rounded(.down)
        let minutes = (s.truncatingRemainder(dividingBy: 3600) / 60).rounded(.down)
        let rest = pad2(JSNumber.string(s.truncatingRemainder(dividingBy: 60)))
        if hours > 0 {
            return "\(JSNumber.string(hours)):\(pad2(JSNumber.string(minutes))):\(rest)"
        }
        return "\(JSNumber.string(minutes)):\(rest)"
    }

    static func pad2(_ text: String) -> String {
        text.count < 2 ? "0" + text : text
    }
}

/// JavaScript's `String.prototype.trim`.
func jsTrim(_ text: String) -> String {
    func isSpace(_ scalar: Unicode.Scalar) -> Bool {
        scalar == "\u{FEFF}" || (scalar.properties.isWhitespace && scalar != "\u{85}")
    }
    let scalars = text.unicodeScalars
    guard let first = scalars.firstIndex(where: { !isSpace($0) }),
        let last = scalars.lastIndex(where: { !isSpace($0) })
    else { return "" }
    return String(scalars[first...last])
}
