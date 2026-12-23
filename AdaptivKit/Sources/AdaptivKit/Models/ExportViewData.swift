import Foundation

/// `GET /v1/views/export`: the CSV datasets that exist, not their data.
public struct ExportViewData: Sendable, Equatable, Decodable {
    public struct Dataset: Sendable, Equatable, Identifiable, Decodable {
        public let key: String
        public let title: String
        public let description: String

        public var id: String { key }
    }

    public let datasets: [Dataset]
}

/// One dataset from `GET /v1/export/:dataset`. Some hold Garmin activity data, so it is never cached
/// (rule P34-2).
public struct CSVFile: Sendable, Equatable {
    /// A plain file name ending in `.csv`, safe to use in a path.
    public let name: String
    /// The server's bytes, unchanged.
    public let data: Data

    /// The name the server gave in `Content-Disposition`, or `adaptiv-<dataset>.csv` if it gave none
    /// that is a plain name.
    static func fileName(disposition: String?, dataset: String) -> String {
        for part in (disposition ?? "").split(separator: ";") {
            let pair = part.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            guard pair.count == 2, pair[0].trimmingCharacters(in: .whitespaces).lowercased() == "filename"
            else { continue }
            var name = pair[1].trimmingCharacters(in: .whitespaces)
            if name.count >= 2, name.hasPrefix("\""), name.hasSuffix("\"") {
                name = String(name.dropFirst().dropLast())
            }
            if isPlainCSVName(name) { return name }
        }
        return "adaptiv-\(dataset).csv"
    }

    /// Letters, digits and `_`, which is all a dataset key may hold.
    static func isDatasetKey(_ key: String) -> Bool {
        !key.isEmpty && key.unicodeScalars.allSatisfy { isLetterOrDigit($0) || $0 == "_" }
    }

    private static func isPlainCSVName(_ name: String) -> Bool {
        name.hasSuffix(".csv") && !name.hasPrefix(".") && name.utf8.count <= 100
            && name.unicodeScalars.allSatisfy { isLetterOrDigit($0) || ".-_".unicodeScalars.contains($0) }
    }

    private static func isLetterOrDigit(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar {
        case "a"..."z", "A"..."Z", "0"..."9": true
        default: false
        }
    }
}
