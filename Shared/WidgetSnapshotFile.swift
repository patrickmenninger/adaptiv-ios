import AdaptivKit
import Foundation
import os

/// The widget's snapshot as a file in the App Group, which the app writes and the extension reads.
struct WidgetSnapshotFile: WidgetSnapshotStore {
    static let fileName = "week-widget.json"

    /// Nil when this install has no App Group.
    private let directory: URL?
    private let groupID: String?

    init(directory: URL?, groupID: String? = nil) {
        self.directory = directory
        self.groupID = groupID
    }

    static func appGroup() -> WidgetSnapshotFile {
        let resolution = AppGroup.resolve()
        return WidgetSnapshotFile(directory: resolution.containerURL, groupID: resolution.groupID)
    }

    func read() throws -> Data? {
        let file = try fileURL()
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        do {
            return try Data(contentsOf: file)
        } catch {
            throw WidgetStoreError.notRead
        }
    }

    func write(_ data: Data) throws {
        let file = try fileURL()
        removeSpikeLeftovers()
        do {
            try FileManager.default.createDirectory(
                at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            // Readable by the widget while the phone is locked, after the first unlock.
            try data.write(to: file, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        } catch {
            throw WidgetStoreError.notWritten
        }
    }

    func delete() throws -> Bool {
        let file = try fileURL()
        removeSpikeLeftovers()
        guard FileManager.default.fileExists(atPath: file.path) else { return false }
        do {
            try FileManager.default.removeItem(at: file)
            return true
        } catch {
            throw WidgetStoreError.notDeleted
        }
    }

    private func fileURL() throws -> URL {
        guard let directory else { throw WidgetStoreError.noContainer }
        return directory.appending(path: Self.fileName)
    }

    /// The T-101 spike stored a timestamp in the group, as a default and as a file.
    private func removeSpikeLeftovers() {
        if let groupID {
            UserDefaults(suiteName: groupID)?.removeObject(forKey: "lastTimestamp")
        }
        guard let file = directory?.appending(path: "lastTimestamp.txt"),
            FileManager.default.fileExists(atPath: file.path)
        else { return }
        do {
            try FileManager.default.removeItem(at: file)
        } catch {
            Logger(subsystem: "Adaptiv", category: "widget")
                .error("Removing the spike's file failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}
