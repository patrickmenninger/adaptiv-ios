import Foundation

/// `GET /v1/usage`: every feature, API call and coach tool with its count, least used first.
public struct UsageViewData: Sendable, Equatable, Decodable {
    public enum Source: String, Hashable, Sendable {
        case app, api, mcp
    }

    public struct Item: Sendable, Equatable, Decodable, Identifiable {
        public let source: ServerValue<Source>
        public let name: String
        /// Rarely needed by design, so a low count says nothing.
        public let rare: Bool
        public let count: Int
        public let failed: Int
        public let firstDay: CalendarDate?
        public let lastDay: CalendarDate?

        public var id: String { "\(source.rawValue) \(name)" }
    }

    /// The first day with a count.
    public let since: CalendarDate?
    public let items: [Item]
}

extension UsageViewData: APIView {
    public static var path: String { "v1/usage" }
}

extension APIClient {
    private struct UsageCounted: Decodable {
        let counted: Bool
    }

    public func sendUsage(_ batch: UsageBatch) async throws {
        _ = try await withoutReports.post("v1/usage", body: batch, as: UsageCounted.self)
    }
}

/// The Usage page: what was never used comes first, by source.
public struct UsagePage: Sendable, Equatable {
    public struct Row: Sendable, Equatable, Identifiable {
        public let id: String
        public let name: String
        public let detail: String
        public let count: Int
    }

    public let subtitle: String
    /// Unused and not rare by design: what could be cut.
    public let unused: [Row]
    public let used: [Row]
    public let rare: [Row]

    public init(_ view: UsageViewData, source: UsageViewData.Source) {
        subtitle = view.since.map { "Counted since \(DateText.formatCalendarDate("\($0)", style: .medium))." } ?? "Nothing has been counted yet."
        let items = view.items.filter { $0.source.value == source }
        func rows(_ items: [UsageViewData.Item]) -> [Row] { items.map(Self.row) }
        rare = rows(items.filter(\.rare))
        unused = rows(items.filter { !$0.rare && $0.count == 0 })
        used = rows(items.filter { !$0.rare && $0.count > 0 }.reversed())
    }

    private static func row(_ item: UsageViewData.Item) -> Row {
        var parts: [String] = []
        if let day = item.lastDay { parts.append("last on \(DateText.formatCalendarDate("\(day)", style: .medium))") }
        if item.failed > 0 { parts.append("\(item.failed) failed") }
        return Row(
            id: item.id, name: item.name, detail: parts.isEmpty ? "never used" : parts.joined(separator: ", "),
            count: item.count)
    }

    /// The whole page as text, for the share sheet.
    public static func text(_ view: UsageViewData) -> String {
        let lines = view.items.map { "\($0.count)\t\($0.failed)\t\($0.source.rawValue)\t\($0.name)\($0.rare ? "\trare" : "")" }
        return (["count\tfailed\tsource\tname"] + lines).joined(separator: "\n")
    }
}
