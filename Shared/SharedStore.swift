import Foundation

/// Reads and writes the spike's shared value through the App Group, both as a UserDefaults key and as a file.
struct SharedStore: Sendable {
    static let defaultsKey = "lastTimestamp"
    static let fileName = "lastTimestamp.txt"

    let resolution: AppGroupResolution

    var defaults: UserDefaults? {
        resolution.groupID.flatMap { UserDefaults(suiteName: $0) }
    }

    var fileURL: URL? {
        resolution.containerURL?.appendingPathComponent(Self.fileName)
    }

    func readDefaults() -> String {
        defaults?.string(forKey: Self.defaultsKey) ?? "missing"
    }

    func readFile() -> String {
        guard let url = fileURL, let text = try? String(contentsOf: url, encoding: .utf8) else { return "missing" }
        return text
    }

    /// Writes `value` to both stores. Returns an error description, or nil on success.
    func write(_ value: String) -> String? {
        guard let defaults, let url = fileURL else { return "no app group container" }
        defaults.set(value, forKey: Self.defaultsKey)
        do {
            try value.write(to: url, atomically: true, encoding: .utf8)
            return nil
        } catch {
            return "file write failed: \(error.localizedDescription)"
        }
    }
}
