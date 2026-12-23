import Foundation
import Testing

@testable import AdaptivKit

private func makeParent() throws -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("export-tests-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

@Suite struct ExportFilesTests {
    @Test(arguments: [
        ("adaptiv-goals-2026-12-23.csv", "adaptiv-goals-2026-12-23.csv"),
        ("../../etc/passwd", "passwd"),
        (#"a\b\c.csv"#, "c.csv"),
        ("..", "adaptiv-export.csv"),
        (".", "adaptiv-export.csv"),
        ("", "adaptiv-export.csv"),
        ("folder/", "folder"),
        (".hidden.csv", "hidden.csv"),
        ("a\u{0}b\n.csv", "ab.csv"),
        ("C:file.csv", "Cfile.csv"),
    ])
    func safeName(raw: String, expected: String) {
        #expect(ExportFiles.safeName(raw) == expected)
    }

    @Test func aVeryLongNameKeepsItsExtension() {
        let name = ExportFiles.safeName(String(repeating: "é", count: 300) + ".csv")
        #expect(name.utf8.count <= ExportFiles.maxNameBytes && name.hasSuffix(".csv"))
        #expect(name.hasPrefix("éé"))
    }

    @Test func writesTheBytesUnchangedAndRemovesThem() throws {
        let parent = try makeParent()
        defer { try? FileManager.default.removeItem(at: parent) }
        let other = parent.appendingPathComponent("keep.txt")
        try Data("mine".utf8).write(to: other)

        let files = ExportFiles(parent: parent)
        let bytes = Data([0xef, 0xbb, 0xbf, 0x61, 0x2c, 0x62, 0x0d, 0x0a, 0x00, 0xff])
        let first = try files.write(CSVFile(name: "a.csv", data: bytes))
        let second = try files.write(CSVFile(name: "a.csv", data: Data("h\r\n".utf8)))
        #expect(first.lastPathComponent == "a.csv" && first != second)
        #expect(try Data(contentsOf: first) == bytes)

        // Nothing that was not written here is removed.
        try files.remove(other)
        #expect(exists(other))
        try files.remove(first)
        #expect(!exists(first) && !exists(first.deletingLastPathComponent()) && exists(second))
        try files.remove(first)

        // Leftovers of an earlier run, with a new instance.
        try ExportFiles(parent: parent).removeAll()
        #expect(!exists(files.directory) && exists(other))
        try files.removeAll()
    }
}
