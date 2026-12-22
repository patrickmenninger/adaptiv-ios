import Foundation
import Testing

@testable import AdaptivKit

/// The activity page's content. The expected strings follow `garmin-details.tsx` by hand.
@Suite struct ActivityDetailTests {
    private let now = Date(timeIntervalSince1970: 1_797_955_200)  // 2026-12-22 16:00 UTC

    private func detail(_ data: Data) throws -> ActivityDetail {
        ActivityDetail(try decoded(ActivityViewData.self, from: data), now: now)
    }

    private func detail(_ name: String) throws -> ActivityDetail {
        try detail(fixture(name))
    }

    private func lines(_ metrics: [GarminDetailContent.Metric]) -> [String] {
        metrics.map { "\($0.label): \($0.value)" }
    }

    @Test func runWithGPS() throws {
        let page = try detail("activity-gps")
        #expect(page.title == "Run Intervals, 6 x 800 m")
        #expect(page.subtitle == "Wed, Dec 16 · 6:00 PM (America/New_York)")
        #expect(page.sport == "Running")
        #expect(page.type == "run")
        #expect(page.newRecords.isEmpty)
        #expect(
            lines(page.garmin.metrics) == [
                "Duration: 46:50", "Moving time: 46:50", "Distance: 10.35 km",
                "Avg pace (calculated): 4:31 /km", "Avg HR: 148 bpm", "Max HR: 178 bpm",
                "Avg cadence: 171 spm", "Elevation gain: 55 m", "Elevation loss: 74 m",
                "Calories: 597 kcal",
            ])
        #expect(
            lines(page.garmin.scores) == [
                "Garmin Training Effect: aerobic: 4.1", "Garmin Training Effect: anaerobic: 2.4",
                "Garmin training load: 122",
            ])
        #expect(page.garmin.zones.map(\.time) == ["5:44", "11:57", "10:31", "13:23", "6:13"])
        #expect(page.garmin.zones[3].fraction == 1)
        #expect(page.garmin.zones[0].fraction == 344.0 / 803.0)
        #expect(page.garmin.strengthSets.isEmpty)
    }

    @Test func routeHasEveryStoredPoint() throws {
        let data = try decodeFixture(ActivityViewData.self, "activity-gps")
        let samples = try #require(data.samples)
        let stored = zip(try #require(samples.lat), try #require(samples.lon))
            .filter { $0.0 != nil && $0.1 != nil }.count
        let route = try #require(try detail("activity-gps").garmin.route)
        #expect(stored == 563)
        #expect(route.pointCount == stored)
        #expect(route.lines.reduce(0) { $0 + $1.count } == stored)
    }

    @Test func charts() throws {
        let garmin = try detail("activity-gps").garmin
        #expect(garmin.hasSamples)
        // No power was recorded, so it has no chart.
        #expect(garmin.charts.map(\.title) == ["Heart rate", "Pace", "Altitude", "Cadence"])
        #expect(
            garmin.charts.map(\.summary) == [
                "Heart rate over 47 minutes, from 98 to 178 bpm",
                "Pace over 47 minutes, from 180 to 376 s per km",
                "Altitude over 47 minutes, from 7 to 23 m",
                "Cadence over 47 minutes, from 160 to 192 spm",
            ])
        #expect(
            garmin.charts.map(\.note) == [
                nil,
                "calculated from speed, faster is higher; walking and stops (slower than 11:07 /km) left out",
                nil,
                "calculated, steps per minute",
            ])
        let heartRate = garmin.charts[0]
        #expect(heartRate.series.ticks.map(\.label) == ["10m", "20m", "30m", "40m"])
        #expect(heartRate.topLabel == "178")
        #expect(heartRate.bottomLabel == "98")
        #expect(heartRate.tip(at: 1) == "0:05 · 107 bpm")
        // Faster (fewer seconds) is at the top.
        let pace = garmin.charts[1]
        #expect(pace.isInverted)
        #expect(pace.topLabel == "3:00")
        #expect(pace.bottomLabel == "6:16")
        #expect(pace.tip(at: 0) == "0:00 · 5:49 /km")
        #expect(heartRate.nearestIndex(t: 7) == 1)
        #expect(heartRate.nearestIndex(t: 7.5) == 1)
        #expect(heartRate.nearestIndex(t: 8) == 2)
        #expect(heartRate.nearestIndex(t: -10) == 0)
        #expect(heartRate.nearestIndex(t: 99_999) == 562)
        #expect(heartRate.tip(at: 563) == nil)
    }

    @Test func gapsStayGaps() throws {
        let data = try edited("activity-gps") { object in
            edit(&object, "samples") { samples in
                var heartRate = samples["hr_bpm"] as? [Any] ?? []
                var latitude = samples["lat"] as? [Any] ?? []
                for index in 100..<200 {
                    heartRate[index] = NSNull()
                    latitude[index] = NSNull()
                }
                samples["hr_bpm"] = heartRate
                samples["lat"] = latitude
            }
        }
        let garmin = try detail(data).garmin
        #expect(garmin.charts[0].series.segments.count == 2)
        #expect(garmin.charts[0].tip(at: 150) == "12:30 · No data")
        #expect(garmin.route?.lines.count == 2)
        #expect(garmin.route?.pointCount == 463)
    }

    @Test func laps() throws {
        let garmin = try detail("activity-gps").garmin
        #expect(garmin.lapSpeedLabel == "Pace (calculated)")
        #expect(garmin.laps.count == 14)
        #expect(
            garmin.laps.prefix(3).map { [$0.title, $0.distance, $0.time, $0.speed, $0.heartRate] } == [
                ["Lap 1", "2 km", "11:20", "5:40 /km", "138 bpm"],
                ["Lap 2", "800 m", "2:26", "3:03 /km", "168 bpm"],
                ["Lap 3", "248 m", "1:30", "6:04 /km", "150 bpm"],
            ])
        #expect(garmin.laps.allSatisfy { $0.power == nil })
    }

    @Test func swimLapsWithMissingValuesAndPower() throws {
        let data = try edited("activity-gps") { object in
            edit(&object, "activity") { $0["sport"] = "lap_swimming" }
            edit(&object, "units") { $0["distance"] = "mi" }
            edit(&object, "samples") {
                $0["laps"] = [
                    ["index": 0, "distanceM": 1500, "elapsedS": 61, "avgPowerW": 210.4],
                    ["index": 1],
                ]
            }
        }
        let garmin = try detail(data).garmin
        #expect(garmin.lapSpeedLabel == "Avg speed")
        #expect(
            garmin.laps.map { [$0.distance, $0.time, $0.speed, $0.heartRate, $0.power ?? "none"] } == [
                ["1,500 m", "1:01", "—", "—", "210 W"],
                ["—", "—", "—", "—", "—"],
            ])
        // A swim stays metric, has no pace chart and keeps its cadence as recorded.
        #expect(garmin.metrics.contains { $0.label == "Distance" && $0.value == "10,351 m" })
        #expect(garmin.metrics.contains { $0.label == "Avg speed" && $0.value == "13.3 km/h" })
        #expect(!garmin.charts.contains { $0.title == "Pace" })
        #expect(garmin.charts.last?.note == "rpm as recorded")
    }

    @Test func lapsNotReadOrEmptyShowNone() throws {
        for laps in [NSNull(), [Any]()] as [Any] {
            let data = try edited("activity-gps") { object in
                edit(&object, "samples") { $0["laps"] = laps }
            }
            #expect(try detail(data).garmin.laps.isEmpty)
        }
    }

    @Test func runWithoutGPSOrSamples() throws {
        let page = try detail("activity-no-gps")
        #expect(page.title == "Parity activity 51")
        #expect(page.subtitle == "Tue, Dec 22 · 12:20 AM (America/New_York)")
        #expect(
            lines(page.garmin.metrics) == [
                "Duration: 20:10", "Distance: 3.3 km", "Avg HR: 139 bpm", "Max HR: 159 bpm",
            ])
        #expect(page.garmin.route == nil)
        #expect(!page.garmin.hasSamples)
        #expect(page.garmin.charts.isEmpty)
        #expect(page.garmin.scores.isEmpty)
        #expect(page.garmin.zones.isEmpty)
        #expect(page.garmin.laps.isEmpty)
    }

    @Test func strengthWithoutHeartRate() throws {
        let page = try detail("activity-no-hr")
        #expect(page.type == "strength")
        #expect(lines(page.garmin.metrics) == ["Duration: 40:00"])
    }

    @Test func aDistanceOfZeroHidesDistanceAndSpeed() throws {
        let data = try edited("activity-no-hr") { object in
            edit(&object, "activity") {
                $0["distance_m"] = 0
                $0["avg_speed_mps"] = 0
            }
        }
        #expect(lines(try detail(data).garmin.metrics) == ["Duration: 40:00"])
    }

    @Test func powerZonesSetsAndRecords() throws {
        let data = try edited("activity-no-hr") { object in
            edit(&object, "activity") { activity in
                activity["avg_power_w"] = 201.5
                activity["normalized_power_w"] = 215
                edit(&activity, "extra_metrics") {
                    $0["hrTimeInZone_2"] = 90
                    $0["hrTimeInZone_3"] = 0
                    $0["summarizedExerciseSets"] = [
                        ["category": "BENCH_PRESS", "sets": 3, "reps": 24],
                        ["category": "UNKNOWN", "reps": 10],
                        ["sets": 2],
                        ["category": "SQUAT"],
                    ]
                }
            }
            object["newRecords"] = [
                ["key": "run_5k", "value": 1361, "previous": 1400],
                ["key": "bike_power_5min", "value": 265],
            ]
        }
        let page = try detail(data)
        #expect(
            lines(page.garmin.metrics) == [
                "Duration: 40:00", "Avg power: 202 W", "Normalized power: 215 W",
            ])
        #expect(page.garmin.zones.map(\.time) == ["—", "1:30", "0:00", "—", "—"])
        #expect(page.garmin.zones.map(\.fraction) == [0, 1, 0, 0, 0])
        #expect(
            page.garmin.strengthSets.map(\.name) == [
                "Bench Press", "Unspecified Exercise", "Unspecified Exercise", "Squat",
            ])
        #expect(page.garmin.strengthSets.map(\.detail) == ["3 sets · 24 reps", "10 reps", "2 sets", ""])
        #expect(page.newRecordsTitle == "New records")
        #expect(page.newRecords.map(\.title) == ["5K", "5-minute power"])
        #expect(page.newRecords.map(\.value) == ["22:41", "265 W"])
        #expect(page.newRecords.map(\.note) == ["was 23:20", "First result"])
    }

    @Test func recordsThatCouldNotBeReadShowNothing() throws {
        let data = try edited("activity-gps") { $0["newRecords"] = NSNull() }
        #expect(try detail(data).newRecords.isEmpty)
    }

    @Test func aFlatSeriesHasOneLabel() throws {
        let data = try edited("activity-gps") { object in
            edit(&object, "samples") {
                $0["altitude_m"] = [Any](repeating: 12, count: 563)
            }
        }
        let altitude = try #require(try detail(data).garmin.charts.first { $0.title == "Altitude" })
        #expect(altitude.topLabel == "12")
        #expect(altitude.bottomLabel == nil)
    }

    @Test func aLongRecordingIsThinnedKeepingGapsAndExtremes() throws {
        var values: [Double?] = (0..<10_000).map { Double($0 % 50) }
        values[1234] = 900
        values[4321] = -5
        for index in 5000..<5100 { values[index] = nil }
        values[5050] = 7  // a lone point in the gap
        let t = (0..<10_000).map(Double.init)
        let full = try #require(ActivityChart.series(t: t, values: values))
        let thin = ActivityChartData.thinned(full, to: 800)
        let points = thin.segments.flatMap { $0 }
        #expect(thin.segments.count == 3)
        #expect(thin.segments[1] == [ActivityChart.Point(t: 5050, value: 7)])
        #expect(points.count <= 820)
        #expect(points.contains { $0.value == 900 })
        #expect(points.contains { $0.value == -5 })
        #expect(points.first?.t == 0)
        #expect(points.last?.t == 9999)
        #expect(zip(points, points.dropFirst()).allSatisfy { $0.t < $1.t })
        #expect(thin.min == -5 && thin.max == 900)
    }
}
