import Foundation
import Testing

@testable import AdaptivKit

/// The activity page on the three recorded activities says what the web app's own page says about them
/// (`activity-expected.json`, see the fixtures README), in both units.
struct ActivityParityTests {
    private struct Chart: Decodable, Equatable {
        let title: String
        let note: String?
        let summary: String
        let ticks: [String]
        let top: String?
        let bottom: String?
    }

    private struct Values: Decodable, Equatable {
        let metrics: [String]
        let scores: [String]
        let zones: [String]
        let charts: [Chart]
    }

    private struct Expected: Decodable {
        let subtitle: String
        let sport: String
        let type: String
        let km: Values
        let mi: Values
    }

    private func values(_ garmin: GarminDetailContent) -> Values {
        Values(
            metrics: garmin.metrics.map { "\($0.label): \($0.value)" },
            scores: garmin.scores.map { "\($0.label): \($0.value)" }, zones: garmin.zones.map(\.time),
            charts: garmin.charts.map {
                Chart(
                    title: $0.title, note: $0.note, summary: $0.summary, ticks: $0.series.ticks.map(\.label),
                    top: $0.topLabel, bottom: $0.bottomLabel)
            })
    }

    @Test(arguments: ["activity-gps", "activity-no-gps", "activity-no-hr"])
    func equalsTheWebPage(_ name: String) throws {
        let expected = try #require(try decodeFixture([String: Expected].self, "activity-expected")[name])
        for (unit, web) in [("km", expected.km), ("mi", expected.mi)] {
            let data = try edited(name) { $0["units"] = ["distance": unit, "pace": unit, "weight": "kg"] }
            let page = ActivityDetail(try decoded(ActivityViewData.self, from: data), now: Date())
            #expect(page.subtitle == expected.subtitle)
            #expect(page.sport == expected.sport)
            #expect(page.type == expected.type)
            #expect(values(page.garmin) == web)
        }
    }
}
