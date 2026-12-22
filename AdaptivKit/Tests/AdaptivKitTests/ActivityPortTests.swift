import Foundation
import Testing

@testable import AdaptivKit

/// The cases of `domain/activities/format.test.ts`, `chart.test.ts`, `route-geo.test.ts` and
/// `unlinkExplanation` in `link-routes.test.ts`.
@Suite struct ActivityFormatTests {
    private typealias F = ActivityFormat

    @Test func pace() {
        #expect(F.formatPace(F.paceSPerKm(3)) == "5:33 /km")
        #expect(F.formatPace(F.paceSPerKm(1000.0 / 332)) == "5:32 /km")
        #expect(F.paceSPerKm(0.49) == nil)
        #expect(F.paceSPerKm(0) == nil)
        #expect(F.paceSPerKm(nil) == nil)
        #expect(F.paceSPerKm(.nan) == nil)
        #expect(F.paceSPerKm(0.5) == 2000)
        #expect(F.formatPace(nil) == nil)
        #expect(F.paceSPerKm(1.4, minSpeedMps: F.paceChartMinSpeedMps) == nil)
        #expect(abs((F.paceSPerKm(1.5, minSpeedMps: F.paceChartMinSpeedMps) ?? 0) - 666.67) < 0.05)
        #expect(F.formatSpeed(10) == "36.0 km/h")
        #expect(F.formatSpeed(nil) == nil)
    }

    @Test func units() {
        #expect(F.formatPace(F.paceSPerKm(3), .mi) == "8:56 /mi")
        #expect(F.formatPace(300, .km) == "5:00 /km")
        #expect(F.formatPace(nil, .mi) == nil)
        #expect(F.paceInUnit(300, .km) == 300)
        #expect(abs(F.paceInUnit(300, .mi) - 482.8) < 0.05)
        #expect(F.formatSpeed(10, .mi) == "22.4 mi/h")
        #expect(F.formatSpeed(10, .km) == "36.0 km/h")
        #expect(F.formatSpeed(nil, .mi) == nil)
        #expect(F.activityDistanceUnit("running", .mi) == .mi)
        #expect(F.activityDistanceUnit("cycling", .mi) == .mi)
        #expect(F.activityDistanceUnit("lap_swimming", .mi) == .km)
        #expect(F.activityDistanceUnit("open_water_swimming", .mi) == .km)
        #expect(F.activityDistanceUnit(nil, .mi) == .mi)
        #expect(F.activityDistanceUnit("running", .km) == .km)
        #expect(F.formatActivityDistance(3150, typeKey: "lap_swimming", .mi) == "3,150 m")
    }

    @Test func cadence() {
        #expect(F.formatCadence(161.4, field: "averageRunningCadenceInStepsPerMinute") == "161 spm")
        #expect(F.formatCadence(85, field: "averageBikingCadenceInRevPerMinute") == "85 rpm")
        #expect(F.formatCadence(nil, field: nil) == nil)
        let running = F.cadenceSeries([80, nil, 82], running: true)
        #expect(running.values == [160, nil, 164])
        #expect(running.unit == "spm")
        let riding = F.cadenceSeries([80, nil], running: false)
        #expect(riding.values == [80, nil])
        #expect(riding.unit == "rpm")
    }

    @Test func display() {
        #expect(F.formatTrainingEffect(3.46) == "3.5")
        #expect(F.formatTrainingEffect(0) == "0.0")
        #expect(F.formatTrainingEffect(nil) == nil)
        #expect(ActivityText.sportLabel("strength_training") == "Strength training")
        #expect(ActivityText.sportLabel("lap_swimming") == "Lap Swimming")
        #expect(ActivityText.sportLabel(nil) == "Activity")
        let keys: [String?] = [
            "running", "trail_running", "treadmill_running", "cycling", "indoor_cycling", "lap_swimming",
            "open_water_swimming", "strength_training", "hiit", "walking", nil,
        ]
        #expect(
            keys.map(ActivityText.workoutType)
                == ["run", "run", "run", "bike", "bike", "swim", "swim", "strength", "hiit", "other", "other"])
    }

    /// Expected strings are the output of Node's `Number.prototype.toFixed(1)`.
    @Test(
        arguments: zip(
            [0, -0.0, 0.05, 0.15, 0.25, 0.35, 0.75, 1.25, 2.45, 3.45, -0.25, -0.04, 1.005, 9.95, 99.95, 100.25],
            [
                "0.0", "0.0", "0.1", "0.1", "0.3", "0.3", "0.8", "1.3", "2.5", "3.5", "-0.3", "-0.0", "1.0", "9.9",
                "100.0", "100.3",
            ]))
    func fixedOneDecimal(value: Double, expected: String) {
        #expect(JSNumber.fixed1(value) == expected)
    }

    @Test func unlinkExplanation() {
        func text(auto: Bool = false, garmin: Bool = false, origin: String? = "user", title: String? = "Easy run")
            -> String
        {
            F.unlinkExplanation(auto: auto, garminSession: garmin, planOrigin: origin, planTitle: title)
        }
        #expect(
            text(auto: true, garmin: true)
                == "Unlink returns Easy run to planned. Garmin won't complete it again on its own.")
        #expect(text(garmin: true) == "Unlink returns Easy run to planned.")
        let added = text(garmin: true, origin: "garmin", title: "Bike")
        #expect(added.contains("removes the workout added from this activity (Bike)"))
        #expect(added.contains("comes back to planned"))
        #expect(text().contains("Both stay; only the link is deleted."))
        #expect(text(origin: nil, title: nil).contains("only the link is deleted"))
    }
}

@Suite struct ActivityChartTests {
    private func series(_ t: [Double], _ values: [Double?]) -> ActivityChart.Series? {
        ActivityChart.series(t: t, values: values)
    }

    @Test func nothingRecorded() {
        #expect(series([0, 1], [nil, nil]) == nil)
        #expect(series([], []) == nil)
    }

    @Test func nullsBreakTheLine() throws {
        let s = try #require(series([0, 1, 2, 3, 4], [1, 2, nil, 3, 4]))
        #expect(s.segments.map { $0.map(\.value) } == [[1, 2], [3, 4]])
        #expect(s.segments[1].map(\.t) == [3, 4])
        #expect(s.min == 1)
        #expect(s.max == 4)
    }

    @Test func loneValue() throws {
        let s = try #require(series([0, 10], [nil, 5]))
        #expect(s.segments == [[ActivityChart.Point(t: 10, value: 5)]])
    }

    @Test func flatDomainIsPadded() throws {
        let s = try #require(series([0, 1, 2], [70, 70, 70]))
        #expect(s.min == 70)
        #expect(s.max == 70)
        #expect(s.domain == 66.5...73.5)
        #expect(try #require(series([0, 1], [1, 2])).domain == 1...2)
    }

    @Test func zeroIsAValue() throws {
        #expect(try #require(series([0, 1, 2], [0, 0, 1])).segments.count == 1)
    }

    @Test func ticks() throws {
        #expect(ActivityChart.timeTicks(durationS: 3600).map(\.label) == ["10m", "20m", "30m", "40m", "50m"])
        #expect(ActivityChart.timeTicks(durationS: 0).isEmpty)
        let s = try #require(series([100, 700, 1300], [1, 2, 3]))
        #expect(s.ticks.map(\.t) == [400, 700, 1000])
    }

    @Test func words() {
        #expect(
            ActivityChart.ariaSummary(label: "Heart rate", unit: "bpm", min: 90, max: 171.4, durationS: 3600)
                == "Heart rate over 60 minutes, from 90 to 171 bpm")
        #expect(
            ActivityChart.sampleTip(elapsedS: 754, value: 148.6, kind: .number, unit: "bpm")
                == .init(time: "12:34", label: "bpm", value: "149"))
        #expect(
            ActivityChart.sampleTip(elapsedS: 3725, value: 305, kind: .pace, unit: "/mi")
                == .init(time: "1:02:05", label: "/mi", value: "5:05"))
        #expect(ActivityChart.sampleTip(elapsedS: 0, value: 0, kind: .number, unit: "W").value == "0")
        #expect(
            ActivityChart.sampleTip(elapsedS: 60, value: nil, kind: .number, unit: "bpm")
                == .init(time: "1:00", label: "", value: "No data"))
    }
}

@Suite struct RouteGeoTests {
    private func at(_ latitude: Double, _ longitude: Double) -> RouteGeo.Coordinate {
        .init(latitude: latitude, longitude: longitude)
    }

    @Test func oneLine() throws {
        let geo = try #require(RouteGeo(latitudes: [40, 41, 40.5], longitudes: [-73, -74, -73.5]))
        #expect(geo.lines == [[at(40, -73), at(41, -74), at(40.5, -73.5)]])
        #expect(geo.start == at(40, -73))
        #expect(geo.end == at(40.5, -73.5))
        #expect(geo.southWest == at(40, -74))
        #expect(geo.northEast == at(41, -73))
        #expect(geo.pointCount == 3)
    }

    @Test func gapsInEitherColumn() throws {
        let geo = try #require(RouteGeo(latitudes: [1, 2, nil, 4, 5, 6, 7], longitudes: [1, 2, 3, 4, 5, nil, 7]))
        #expect(geo.lines == [[at(1, 1), at(2, 2)], [at(4, 4), at(5, 5)]])
        #expect(geo.pointCount == 5)
    }

    @Test func lonePoint() throws {
        let geo = try #require(RouteGeo(latitudes: [1, 2, nil, 9], longitudes: [1, 2, nil, 9]))
        #expect(geo.lines.count == 1)
        #expect(geo.end == at(9, 9))
        #expect(geo.northEast == at(9, 9))
    }

    @Test func stationaryAndTooShort() throws {
        let still = try #require(RouteGeo(latitudes: [0, 0], longitudes: [0, 0]))
        #expect(still.southWest == at(0, 0))
        #expect(still.northEast == at(0, 0))
        #expect(RouteGeo(latitudes: [], longitudes: []) == nil)
        #expect(RouteGeo(latitudes: [1, nil], longitudes: [1, 2]) == nil)
    }
}
