import Foundation

/// Any JSON value, for what the server does not guarantee the shape of.
public enum JSONValue: Sendable, Equatable, Codable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    public init(from decoder: any Decoder) throws {
        let value = try decoder.singleValueContainer()
        if value.decodeNil() {
            self = .null
        } else if let flag = try? value.decode(Bool.self) {
            self = .bool(flag)
        } else if let number = try? value.decode(Double.self) {
            self = .number(number)
        } else if let text = try? value.decode(String.self) {
            self = .string(text)
        } else if let items = try? value.decode([JSONValue].self) {
            self = .array(items)
        } else {
            self = .object(try value.decode([String: JSONValue].self))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var value = encoder.singleValueContainer()
        switch self {
        case .null: try value.encodeNil()
        case .bool(let flag): try value.encode(flag)
        case .number(let number): try value.encode(number)
        case .string(let text): try value.encode(text)
        case .array(let items): try value.encode(items)
        case .object(let fields): try value.encode(fields)
        }
    }

    /// Nil for anything but an object with that key.
    public subscript(key: String) -> JSONValue? {
        if case .object(let fields) = self { fields[key] } else { nil }
    }

    public var stringValue: String? {
        if case .string(let text) = self { text } else { nil }
    }
}

extension KeyedDecodingContainer {
    /// An object keyed by row ids. A key that is not an id fails, so no entry is lost without a trace.
    func decodeByID<Value: Decodable>(_ type: Value.Type, forKey key: Key) throws -> [UUID: Value] {
        var result: [UUID: Value] = [:]
        for (text, value) in try decode([String: Value].self, forKey: key) {
            guard let id = UUID(uuidString: text) else {
                throw DecodingError.dataCorruptedError(
                    forKey: key, in: self, debugDescription: "A key is not a UUID")
            }
            result[id] = value
        }
        return result
    }
}
