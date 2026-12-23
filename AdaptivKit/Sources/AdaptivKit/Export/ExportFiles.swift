import Foundation

/// The files handed to the share sheet. They live in one folder of ours, each in a subfolder of its own,
/// so that the file keeps the server's name. Nothing else in the folder's parent is ever touched.
public struct ExportFiles: Sendable {
    public static let folderName = "AdaptivExport"
    static let fallbackName = "adaptiv-export.csv"
    static let maxNameBytes = 100

    /// Owned: everything in it may be deleted.
    public let directory: URL
    private let writingOptions: Data.WritingOptions

    /// - Parameter parent: The folder ours is made in, the temporary directory in the app.
    public init(parent: URL, writingOptions: Data.WritingOptions = []) {
        directory = parent.appendingPathComponent(Self.folderName, isDirectory: true)
        self.writingOptions = writingOptions.union(.atomic)
    }

    /// A plain last path component: no separators, control characters or leading dots, and not too long.
    public static func safeName(_ name: String) -> String {
        let last = name.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? ""
        var scalars = String.UnicodeScalarView()
        for scalar in last.unicodeScalars
        where scalar.properties.generalCategory != .control && scalar != ":" {
            scalars.append(scalar)
        }
        let plain = String(scalars).trimmingCharacters(in: .whitespaces)
        let trimmed = String(plain.drop(while: { $0 == "." || $0 == " " }))
        guard !trimmed.isEmpty else { return fallbackName }
        guard trimmed.utf8.count > maxNameBytes else { return trimmed }

        // The extension stays; the rest is cut.
        var ending = ""
        if let dot = trimmed.lastIndex(of: "."), trimmed[dot...].utf8.count <= 10 {
            ending = String(trimmed[dot...])
        }
        var stem = String(trimmed.dropLast(ending.count))
        while stem.utf8.count + ending.utf8.count > maxNameBytes { stem.removeLast() }
        return stem + ending
    }

    /// Writes the server's bytes unchanged.
    public func write(_ file: CSVFile) throws -> URL {
        let folder = directory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(Self.safeName(file.name), isDirectory: false)
        do {
            try file.data.write(to: url, options: writingOptions)
        } catch {
            // What the failed write left is cleared by the next `removeAll` if not now.
            try? FileManager.default.removeItem(at: folder)
            throw error
        }
        return url
    }

    /// Removes one written file with its subfolder. Anything not written here is left alone.
    public func remove(_ url: URL) throws {
        let folder = url.deletingLastPathComponent()
        guard folder.deletingLastPathComponent().standardizedFileURL.path == directory.standardizedFileURL.path,
            FileManager.default.fileExists(atPath: folder.path)
        else { return }
        try FileManager.default.removeItem(at: folder)
    }

    /// Removes every file, also those left by an earlier run.
    public func removeAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }
}
