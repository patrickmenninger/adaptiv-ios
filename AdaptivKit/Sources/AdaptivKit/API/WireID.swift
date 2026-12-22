import Foundation

extension UUID {
    /// As the API wants it: lower-case (`uuidString` is upper-case).
    var wire: String { uuidString.lowercased() }
}

extension KeyedEncodingContainer {
    /// Sends `null` for nil, so that a field is never forgotten.
    mutating func encodeID(_ id: UUID?, forKey key: Key) throws {
        try encode(id?.wire, forKey: key)
    }

    /// Leaves the field out for nil.
    mutating func encodeIDIfPresent(_ id: UUID?, forKey key: Key) throws {
        try encodeIfPresent(id?.wire, forKey: key)
    }
}
