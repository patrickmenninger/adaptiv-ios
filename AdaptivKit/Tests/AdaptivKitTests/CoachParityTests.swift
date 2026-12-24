import Foundation
import Testing

@testable import AdaptivKit

/// The coach screens against what the web app's own code gives (`coach-expected.json`).
struct CoachParityTests {
    struct Expected: Decodable {
        struct Markdown: Decodable {
            let source: String
            let blocks: [JSONValue]
        }
        struct Head: Decodable {
            let title: String
            let scheduled_date: String
        }
        struct Proposal: Decodable {
            let type: String
            let payload: JSONValue?
            let target: UUID?
            let targets: [String]
            let subject: String
            let planGoalId: String?
        }
        struct Recommendations: Decodable {
            let items: [JSONValue]
            let other: [UUID]
            let eating: [UUID]
            let labels: [String: String]
        }
        struct Covers: Decodable {
            let from: CalendarDate
            let to: CalendarDate
            let at: Instant
            let zone: String
            let text: String
        }
        struct Cursor: Decodable {
            let generatedAt: String
            let id: UUID
            let cursor: String
        }
        let markdown: [Markdown]
        let changeTypes: [[String]]
        let statuses: [[String]]
        let heads: [String: Head]
        let proposals: [Proposal]
        let recommendations: Recommendations
        let covers: [Covers]
        let cursors: [Cursor]
    }

    private func expected() throws -> Expected {
        try decodeFixture(Expected.self, "coach-expected")
    }

    // The web app's shape of a block, so that the two compare as plain values.

    private func json(_ inline: MarkdownInline) -> JSONValue {
        switch inline {
        case .text(let text): .object(["type": .string("text"), "text": .string(text)])
        case .code(let text): .object(["type": .string("code"), "text": .string(text)])
        case .bold(let children): .object(["type": .string("bold"), "children": list(children)])
        case .italic(let children): .object(["type": .string("italic"), "children": list(children)])
        }
    }

    private func list(_ nodes: [MarkdownInline]) -> JSONValue { .array(nodes.map(json)) }

    private func json(_ block: MarkdownBlock) -> JSONValue {
        switch block {
        case .heading(let level, let children):
            .object(["type": .string("heading"), "level": .number(Double(level)), "children": list(children)])
        case .paragraph(let children): .object(["type": .string("paragraph"), "children": list(children)])
        case .list(let ordered, let start, let items):
            .object([
                "type": .string("list"), "ordered": .bool(ordered), "start": .number(Double(start)),
                "items": .array(items.map(list)),
            ])
        case .code(let text): .object(["type": .string("code"), "text": .string(text)])
        case .rule: .object(["type": .string("rule")])
        }
    }

    @Test func markdownBlocksEqualTheWebApps() throws {
        let cases = try expected().markdown
        #expect(cases.count > 70)
        for item in cases {
            let blocks = ReportMarkdown.parse(item.source).map { json($0) }
            #expect(blocks == item.blocks, "\(String(reflecting: item.source.prefix(120)))")
        }
    }

    @Test func labelsEqualTheWebApps() throws {
        let data = try expected()
        for pair in data.changeTypes { #expect(CoachProposalText.changeTypeLabel(pair[0]) == pair[1]) }
        for pair in data.statuses { #expect(CoachProposalText.statusLabel(pair[0]) == pair[1]) }
    }

    @Test func proposalSubjectsEqualTheWebApps() throws {
        let data = try expected()
        var heads: [UUID: CoachViewData.Head] = [:]
        for (id, head) in data.heads {
            let body = try JSONSerialization.data(withJSONObject: [
                "title": head.title, "scheduled_date": head.scheduled_date, "status": "planned",
            ])
            heads[try #require(UUID(uuidString: id))] = try decoded(CoachViewData.Head.self, from: body)
        }
        let row = try #require(UUID(uuidString: "5eed0000-0000-4000-8000-000000000600"))
        for item in data.proposals {
            let targets = CoachProposalText.targets(payload: item.payload, target: item.target)
            #expect(targets == item.targets)
            let subject = CoachProposalText.subject(
                changeType: item.type, payload: item.payload, targets: targets, heads: heads)
            #expect(subject == item.subject, "\(item.type) \(String(describing: item.payload))")
            let target = CoachProposalText.target(id: row, changeType: item.type, payload: item.payload)
            let goal = item.planGoalId.flatMap { UUID(uuidString: $0) }
            #expect(target == goal.map { .planReview(goalID: $0, proposalID: row) } ?? .proposal(row))
        }
    }

    @Test func recommendationsKeepTheWebAppsOrder() throws {
        let data = try expected().recommendations
        let items = try data.items.map { item -> Recommendation in
            guard case .object(var fields) = item else { throw CocoaError(.coderReadCorrupt) }
            fields["report_id"] = .string("5eed0000-0000-4000-8000-000000000071")
            fields["title"] = .string("Title")
            fields["body"] = .string("Body")
            fields["created_at"] = .string("2026-12-23T07:40:03Z")
            return try decoded(Recommendation.self, from: JSONEncoder().encode(fields))
        }
        let shown = CoachRecommendations(items)
        #expect(shown.other.map(\.id) == data.other)
        #expect(shown.eating.map(\.id) == data.eating)
        for card in shown.other + shown.eating where card.label != "urgent" {
            #expect(card.label == data.labels[card.style.rawValue])
        }
    }

    @Test func coverLinesAndCursorsEqualTheWebApps() throws {
        let data = try expected()
        for item in data.covers {
            let text = CoachReportText.covers(
                from: item.from, to: item.to, generatedAt: item.at, timeZone: item.zone)
            #expect(text == item.text)
        }
        for item in data.cursors {
            #expect(CoachReportText.cursor(generatedAt: item.generatedAt, id: item.id) == item.cursor)
        }
    }
}
