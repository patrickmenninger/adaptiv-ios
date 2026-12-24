import Foundation
import Testing

@testable import AdaptivKit

private struct Reference: Decodable {
    struct Expected: Decodable {
        struct Arc: Decodable {
            let sport: String
            let color: String
            let start: Double
            let length: Double
        }

        struct Rings: Decodable {
            let inner: [Arc]
            let outer: [Arc]
        }

        let days: String
        let percent: String
        let rows: [[String]]
        let completed: String
        let badge: String
        let untimed: String?
        let rings: Rings
    }

    struct Case: Decodable {
        let name: String
        let summary: WeekSummaryViewData
        let expected: Expected
    }

    let cases: [Case]
}

private func week(
    _ start: String = "2026-12-21", _ end: String = "2026-12-27", change: (inout [String: Any]) -> Void = { _ in }
) throws -> WeekSummaryViewData {
    try decoded(
        WeekSummaryViewData.self,
        from: edited("week-summary") {
            $0["weekStart"] = start
            $0["weekEnd"] = end
            change(&$0)
        })
}

private func weekMoment(_ text: String) throws -> Date {
    try #require(Instant(text)).date
}

private func hex(_ value: ThemeValue) -> String {
    let digits = String(value.rgb, radix: 16)
    return "#" + String(repeating: "0", count: 6 - digits.count) + digits
}

private func expectArcs(_ arcs: [WeekWidgetContent.Arc], _ expected: [Reference.Expected.Arc], _ name: String) {
    #expect(arcs.map(\.id) == expected.map(\.sport), "\(name)")
    #expect(arcs.map { hex($0.color) } == expected.map(\.color), "\(name)")
    for (arc, other) in zip(arcs, expected) {
        #expect(abs(arc.start - other.start) <= 1e-12, "\(name)")
        #expect(abs(arc.length - other.length) <= 1e-12, "\(name)")
    }
}

@Suite struct WeekWidgetContentTests {
    @Test func matchesTheWebAppForEveryRecordedCase() throws {
        let reference = try decodeFixture(Reference.self, "week-widget-expected")
        #expect(reference.cases.count >= 9)
        for item in reference.cases {
            let content = WeekWidgetContent(item.summary)
            let expected = item.expected
            let name = Comment(rawValue: item.name)
            #expect(content.title == "This Week", name)
            #expect(content.days == expected.days, name)
            #expect(content.percent == expected.percent, name)
            #expect(content.rows.map { [$0.label, $0.completed, $0.planned] } == expected.rows, name)
            #expect(content.completed == expected.completed, name)
            #expect(content.badge == expected.badge, name)
            #expect(content.untimed == expected.untimed, name)
            expectArcs(content.inner, expected.rings.inner, item.name)
            expectArcs(content.outer, expected.rings.outer, item.name)
        }
    }

    @Test func oneSentenceHoldsTheNumbers() throws {
        let text = WeekWidgetContent(try week()).accessibilityText
        #expect(
            text
                == "This week, Mon – Sun: 27% done, 3.5 of 12.9 hours completed, 9.1 hours left; "
                + "Run 1.3 of 4.7 hours; Lift 1.3 of 3.4 hours; Swim 1.0 of 1.8 hours; "
                + "Bike 0.0 of 3.0 hours; Other 0.0 of 0.0 hours.")
    }

    @Test func nothingPlannedAndUntimedAreSaid() throws {
        let content = WeekWidgetContent(
            try week {
                $0["plannedS"] = 0
                $0["completedS"] = 0
                $0["leftS"] = 0
                $0["percent"] = NSNull()
                $0["sports"] = [Any]()
                $0["untimedPlans"] = 1
            })
        #expect(content.percent == "—")
        #expect(content.isNothingPlanned)
        #expect(content.accessibilityText == "This week, Mon – Sun: nothing planned, 0.0 hours completed; 1 untimed workout.")
    }

    @Test func anUnknownSportIsShownAsOther() throws {
        let content = WeekWidgetContent(
            try week {
                editFirst(&$0, "sports") { $0["sport"] = "rowing" }
            })
        let row = try #require(content.rows.first)
        #expect(row.label == "Rowing")
        #expect(row.sport == .other)
        #expect(row.color == ThemeToken.cOther.dark)
        #expect(content.inner.first?.color == ThemeToken.cOther.dark)
        #expect(content.inner.first?.id == "rowing")
    }

    @Test func thePlaceholderHasNoNumbersOfAWeek() {
        let content = WeekWidgetContent.placeholder
        #expect(content.percent == "—")
        #expect(content.rows.count == 5)
        #expect(content.inner.isEmpty)
    }
}

@Suite struct WeekWidgetStateTests {
    private func isCurrent(_ snapshot: WidgetSnapshot, _ text: String) throws -> Bool {
        if case .current = WeekWidgetState.at(snapshot, now: try weekMoment(text)) { return true }
        return false
    }

    // Each zone's week runs from midnight to midnight there, whatever the device's zone is.
    @Test(arguments: [
        ("Pacific/Kiritimati", "2026-12-20T10:00:00Z", "2026-12-27T10:00:00Z"),
        ("Pacific/Pago_Pago", "2026-12-21T11:00:00Z", "2026-12-28T11:00:00Z"),
        ("America/New_York", "2026-12-21T05:00:00Z", "2026-12-28T05:00:00Z"),
        ("UTC", "2026-12-21T00:00:00Z", "2026-12-28T00:00:00Z"),
    ])
    func currentOnlyWithinTheWeekOfTheSavedZone(zone: String, first: String, end: String) throws {
        let snapshot = WidgetSnapshot(week: try week(), timezone: zone)
        let start = try weekMoment(first)
        let after = try weekMoment(end)
        #expect(WeekWidgetState.at(snapshot, now: start.addingTimeInterval(-1)) == .ended)
        #expect(try isCurrent(snapshot, first))
        #expect(WeekWidgetState.at(snapshot, now: after.addingTimeInterval(-1)) != .ended)
        #expect(WeekWidgetState.at(snapshot, now: after) == .ended)
        #expect(WeekWidgetState.weekEndInstant(snapshot) == after)
    }

    @Test func aWeekOverAClockChangeEndsAtLocalMidnight() throws {
        // Clocks go forward on 8 March and back on 1 November 2026 in New York.
        let spring = WidgetSnapshot(week: try week("2026-03-02", "2026-03-08"), timezone: "America/New_York")
        #expect(WeekWidgetState.weekEndInstant(spring) == (try weekMoment("2026-03-09T04:00:00Z")))
        let autumn = WidgetSnapshot(week: try week("2026-10-26", "2026-11-01"), timezone: "America/New_York")
        #expect(WeekWidgetState.weekEndInstant(autumn) == (try weekMoment("2026-11-02T05:00:00Z")))
        #expect(try isCurrent(autumn, "2026-11-02T04:30:00Z"))
    }

    @Test func aWeekMayStartOnSunday() throws {
        let snapshot = WidgetSnapshot(week: try week("2026-12-20", "2026-12-26"), timezone: "Europe/London")
        #expect(try isCurrent(snapshot, "2026-12-20T00:00:00Z"))
        #expect(!(try isCurrent(snapshot, "2026-12-27T00:00:00Z")))
        #expect(WeekWidgetContent(snapshot.week).days == "Sun – Sat")
    }

    @Test func noSnapshotIsEmptyAndAnUnknownZoneShowsNoNumbers() throws {
        let now = try weekMoment("2026-12-23T12:00:00Z")
        #expect(WeekWidgetState.at(nil, now: now) == .empty)
        let snapshot = WidgetSnapshot(week: try week(), timezone: "Mars/Olympus_Mons")
        #expect(WeekWidgetState.at(snapshot, now: now) == .ended)
        #expect(WeekWidgetState.weekEndInstant(snapshot) == nil)
        #expect(WeekWidgetState.ended.message != nil)
        #expect(WeekWidgetState.empty.message != nil)
    }
}

@Suite struct WidgetSnapshotTests {
    @Test func roundTripsAndHoldsOnlyTheWeekAndTheZone() throws {
        let snapshot = WidgetSnapshot(week: try week(), timezone: "America/New_York")
        let data = try snapshot.encoded()
        #expect(WidgetSnapshot.decode(data) == snapshot)
        let object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(Set(object.keys) == ["version", "timezone", "week"])
    }

    @Test func aBrokenOrOtherVersionFileIsNoData() throws {
        #expect(WidgetSnapshot.decode(Data("{".utf8)) == nil)
        #expect(WidgetSnapshot.decode(Data()) == nil)
        let data = try WidgetSnapshot(week: try week(), timezone: "UTC").encoded()
        var object = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        object["version"] = WidgetSnapshot.formatVersion + 1
        #expect(WidgetSnapshot.decode(try JSONSerialization.data(withJSONObject: object)) == nil)
    }
}
