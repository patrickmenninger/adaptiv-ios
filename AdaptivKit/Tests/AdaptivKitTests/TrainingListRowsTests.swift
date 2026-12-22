import Foundation
import Testing
@testable import AdaptivKit

@Suite struct TrainingListRowsTests {
    private let now = Instant("2026-12-22T12:00:00Z")?.date ?? Date()

    private func history(_ name: String = "history") throws -> HistoryViewData {
        try decodeFixture(HistoryViewData.self, name)
    }

    @Test func pageContent() {
        #expect(ListPageContent(rowCount: 0, isOlderPage: false) == .empty)
        #expect(ListPageContent(rowCount: 0, isOlderPage: true) == .noOlder)
        #expect(ListPageContent(rowCount: 3, isOlderPage: false) == .rows)
        #expect(ListPageContent(rowCount: 3, isOlderPage: true) == .rows)
    }

    @Test func historyRowWithItsGarminLink() throws {
        let view = try history()
        let links = try decodeFixture(HistoryGarminViewData.self, "history-garmin").links
        let first = try #require(view.rows.first)
        let row = HistoryRowSummary(
            first, link: links[first.id], timeZone: view.timezone, unit: view.distanceUnit, now: now)
        #expect(row.type == "swim")
        #expect(row.title == "Swim, Endurance")
        #expect(row.when == "Mon, Dec 21 · 7:02 AM · 1:01:40")
        #expect(row.detail == "3,400 m · 1:01:40")
        #expect(row.garmin == "Garmin: 3,400 m · 127 bpm")
        #expect(row.chips.map(\.text) == ["Cardio", "Completed"])
        #expect(row.chips.map(\.tone) == [.type, .success])
        #expect(
            row.accessibilityLabel
                == "Swim, Endurance, Mon, Dec 21, 7:02 AM, 1:01:40, 3,400 m, 1:01:40, "
                + "Garmin: 3,400 m, 127 bpm, Cardio, Completed")
    }

    @Test func historyRowChangesAndTones() throws {
        let view = try history()
        let rows = view.rows.map {
            HistoryRowSummary($0, link: nil, timeZone: view.timezone, unit: view.distanceUnit, now: now)
        }
        let short = try #require(rows.first { $0.title == "Parity Short Run" })
        #expect(short.detail.hasSuffix(" · 1 change"))
        #expect(short.garmin == nil)
        #expect(short.chips.last == HistoryRowSummary.Chip(text: "Incomplete", tone: .warning))
        let watch = try #require(rows.first { $0.title == "Parity Watch Run" })
        #expect(watch.chips.map(\.text) == ["Cardio", "Garmin", "Completed"])
    }

    @Test func historyRowLeavesMissingValuesOut() throws {
        let data = try edited("history") { view in
            editFirst(&view, "rows") { row in
                for key in ["plan_title", "sport", "active_duration_s", "distance_m", "duration_s"] {
                    row[key] = NSNull()
                }
                row["status"] = "abandoned"
            }
        }
        let first = try #require(try decoded(HistoryViewData.self, from: data).rows.first)
        let row = HistoryRowSummary(first, link: nil, timeZone: "America/New_York", unit: .km, now: now)
        #expect(row.type == "other")
        #expect(row.title == "Unplanned cardio session")
        #expect(row.when == "Mon, Dec 21 · 7:02 AM")
        #expect(row.detail == "No results entered")
        #expect(row.chips.last?.tone == .neutral)
        // A timezone this device does not know: no date rather than a wrong one.
        let unknown = HistoryRowSummary(first, link: nil, timeZone: "Nowhere/Town", unit: .km, now: now)
        #expect(unknown.when == nil)
    }

    @Test func activityRows() throws {
        let view = try decodeFixture(ActivitiesViewData.self, "activities")
        let rows = view.rows.map {
            ActivityRowSummary($0, timeZone: view.timezone, unit: view.distanceUnit, now: now)
        }
        let first = try #require(rows.first)
        #expect(first.type == "run")
        #expect(first.title == "Parity activity 51")
        #expect(first.subtitle == "Running · Tue, Dec 22 · 12:20 AM")
        #expect(first.stats == "3.3 km · 20:10 · 139 bpm avg")
        let strength = rows[1]
        #expect(strength.stats == "40:00")
        #expect(strength.accessibilityLabel == "Parity activity 52, Strength training, Mon, Dec 21, 7:00 PM, 40:00")
    }

    @Test func activityRowWithoutValues() throws {
        let data = try edited("activities") { view in
            editFirst(&view, "rows") { row in
                for key in ["name", "sport", "duration_s", "avg_hr_bpm"] { row[key] = NSNull() }
                row["distance_m"] = 0
            }
        }
        let first = try #require(try decoded(ActivitiesViewData.self, from: data).rows.first)
        let row = ActivityRowSummary(first, timeZone: "America/New_York", unit: .mi, now: now)
        #expect(row.title == "Activity")
        #expect(row.type == "other")
        #expect(row.stats == nil)
    }
}
