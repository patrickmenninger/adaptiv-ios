import Foundation
import Testing

@testable import AdaptivKit

struct UsageTests {
    private let file = FileManager.default.temporaryDirectory
        .appending(path: "usage-\(UUID().uuidString)/usage.json")
    private let day = CalendarDate("2026-12-24")!

    private func counter(_ today: CalendarDate? = nil) -> UsageCounter {
        let today = today ?? day
        return UsageCounter(file: file, today: { today })
    }

    private actor Sent {
        var batches: [UsageBatch] = []
        func add(_ batch: UsageBatch) { batches.append(batch) }
    }

    @Test func countsPerDayAndFeatureAndSurvivesARestart() async {
        await counter().count(.home)
        await counter().count(.home)
        await counter(CalendarDate("2026-12-25")!).count(.calendarMonth)
        let sent = Sent()
        await counter().send { await sent.add($0) }
        let batches = await sent.batches
        #expect(batches.count == 1)
        #expect(batches.first?.items == [
            .init(name: "home", day: day, count: 2),
            .init(name: "calendar.month", day: CalendarDate("2026-12-25")!, count: 1),
        ])
        #expect(batches.first?.batch == batches.first?.batch.lowercased())
        // Nothing is left.
        await counter().send { await sent.add($0) }
        #expect(await sent.batches.count == 1)
    }

    @Test func anUnansweredBatchIsSentAgainAsItWas() async {
        let sent = Sent()
        await counter().count(.home)
        await counter().send { await sent.add($0); throw APIError.network(code: -1009) }
        await counter().count(.home)
        await counter().send { await sent.add($0) }
        let batches = await sent.batches
        #expect(batches.count == 3)
        #expect(batches[0] == batches[1])
        #expect(batches[2].batch != batches[1].batch)
        #expect(batches.dropFirst().flatMap(\.items).map(\.count) == [1, 1])
    }

    @Test func aRefusedBatchIsDropped() async {
        let sent = Sent()
        await counter().count(.home)
        await counter().send { await sent.add($0); throw APIError.badRequest(message: nil, details: [], issues: []) }
        await counter().send { await sent.add($0) }
        #expect(await sent.batches.count == 1)
    }

    @Test func daysTheServerRefusesAreForgotten() async {
        await counter(CalendarDate("2026-01-01")!).count(.home)
        let sent = Sent()
        await counter().send { await sent.add($0) }
        #expect(await sent.batches.isEmpty)
    }

    @Test func reportsHoldNoIdAndOnlyWhatNeedsAFix() {
        let path = "v1/goals/22222222-2222-4222-8222-222222222222/update"
        let refused = APIError.badRequest(message: "private", details: ["private"], issues: [])
        #expect(
            ProblemReport.of(refused, path: path, isWrite: true)
                == ProblemReport(
                    .writeRejected, route: "v1/goals/:id/update", errorName: "badRequest", errorCode: "0 issues"))
        for error in [APIError.network(code: -1009), .signedOut, .server(status: 500), .notFound] {
            #expect(ProblemReport.of(error, path: path, isWrite: true) == nil)
        }
    }

    @Test func decodesTheFixture() throws {
        let view = try JSONDecoder().decode(UsageViewData.self, from: try fixture("usage"))
        #expect(view.items.count == 8)
        #expect(view.items.allSatisfy { $0.source.value != nil })
    }

    @Test func thePagePutsTheUnusedFirst() throws {
        let view = try JSONDecoder().decode(UsageViewData.self, from: Data("""
            {"since":"2026-12-24","items":[
            {"source":"app","name":"goals","rare":false,"count":0,"failed":0,"firstDay":null,"lastDay":null},
            {"source":"app","name":"export","rare":true,"count":0,"failed":0,"firstDay":null,"lastDay":null},
            {"source":"api","name":"GET /v1/views/home","rare":false,"count":4,"failed":1,"firstDay":"2026-12-24","lastDay":"2026-12-24"},
            {"source":"app","name":"home","rare":false,"count":9,"failed":0,"firstDay":"2026-12-24","lastDay":"2026-12-24"}]}
            """.utf8))
        let page = UsagePage(view, source: .app)
        #expect(page.unused.map(\.name) == ["goals"])
        #expect(page.used.map(\.name) == ["home"])
        #expect(page.rare.map(\.name) == ["export"])
        #expect(page.unused.first?.detail == "never used")
        #expect(UsagePage(view, source: .api).used.first?.detail.hasSuffix("1 failed") == true)
        #expect(UsagePage.text(view).split(separator: "\n").count == 5)
    }
}
