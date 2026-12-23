import Foundation

// Port of `domain/sessions/rest.ts`.

/// The running rest timer as stored with the log. `endsAtMs` is milliseconds since 1970.
public struct RestTimer: Sendable, Equatable, Codable {
    public static let nextLimit = 200

    public var endsAtMs: Double
    /// Seconds.
    public var total: Int
    public var blockId: UUID?
    /// Unticking this row stops the timer.
    public var rowKey: UUID?
    /// The exercise just done.
    public var name: String?
    /// The label of the next set.
    public var next: String?

    public var endsAt: Date { Date(timeIntervalSince1970: endsAtMs / 1000) }

    public init(
        endsAtMs: Double, total: Int, blockId: UUID? = nil, rowKey: UUID? = nil, name: String? = nil,
        next: String? = nil
    ) {
        self.endsAtMs = endsAtMs
        self.total = total
        self.blockId = blockId
        self.rowKey = rowKey
        self.name = name
        self.next = next
    }

    private enum CodingKeys: String, CodingKey {
        case total, rowKey, name, next
        case endsAtMs = "endsAt"
        case blockId = "blockKey"
    }

    /// An optional field of the wrong type is dropped.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        endsAtMs = try values.decode(Double.self, forKey: .endsAtMs)
        total = try values.decode(Int.self, forKey: .total)
        blockId = try? values.decode(UUID.self, forKey: .blockId)
        rowKey = try? values.decode(UUID.self, forKey: .rowKey)
        name = try? values.decode(String.self, forKey: .name)
        let text = try? values.decode(String.self, forKey: .next)
        next = text.flatMap { $0.utf16.count <= Self.nextLimit ? $0 : nil }
    }

    /// Nil when missing, not JSON or malformed.
    public static func parse(_ raw: String?) -> RestTimer? {
        guard let raw else { return nil }
        return try? JSONDecoder().decode(RestTimer.self, from: Data(raw.utf8))
    }

    /// Moved by `seconds`; it never ends before `now`, and its total never drops below 1 s.
    public func adjusted(by seconds: Int, now: Date) -> RestTimer {
        var timer = self
        timer.endsAtMs = max(Rest.milliseconds(now), endsAtMs + Double(seconds) * 1000)
        timer.total = max(1, total + seconds)
        return timer
    }
}

public enum Rest {
    /// Rest when nothing is planned, overridden or set in the library.
    public static let defaultSeconds = 90
    public static let maxSeconds = 3600
    public static let stepSeconds = 15
    /// Offered in the rest sheet; 0 is "Off".
    public static let presets = [30, 60, 90, 120, 180, 0]

    public static func clamp(_ seconds: Double) -> Int {
        guard !seconds.isNaN else { return 0 }
        return Int(min(Double(maxSeconds), max(0, JSNumber.round(seconds))))
    }

    /// Seconds of rest for a block: the override, else the planned rest, else the library's, else 90. 0
    /// means no timer. It is both what a card shows and what a logged set starts.
    public static func seconds(_ block: LogBlock, overrides: [UUID: Int], libraryDefault: Int?) -> Int {
        clamp(Double(overrides[block.id] ?? block.restS ?? libraryDefault ?? defaultSeconds))
    }

    /// "1:30", or "Off" for 0.
    public static func text(_ seconds: Int) -> String {
        seconds <= 0 ? "Off" : "\(seconds / 60):\(CivilTime.pad(seconds % 60, 2))"
    }

    /// Keeps only numbers, clamped; nil when nothing valid is left.
    public static func sanitizeOverrides(_ value: JSONValue) -> [String: Int]? {
        guard case .object(let object) = value else { return nil }
        let valid = object.compactMapValues { entry -> Int? in
            switch entry {
            case .int(let seconds): clamp(Double(seconds))
            case .double(let seconds) where seconds.isFinite: clamp(seconds)
            default: nil
            }
        }
        return valid.isEmpty ? nil : valid
    }

    static func milliseconds(_ date: Date) -> Double {
        (date.timeIntervalSince1970 * 1000).rounded(.down)
    }
}
