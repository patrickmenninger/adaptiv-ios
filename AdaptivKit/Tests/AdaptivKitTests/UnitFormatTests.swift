import Testing

@testable import AdaptivKit

/// Cases of `units.test.ts` and `cardio-builder.test.ts` (durations), then tables whose expected
/// values were printed by Node 24 running the TypeScript sources.
@Suite struct UnitFormatTests {
    typealias U = UnitFormat

    @Test func weight() {
        #expect(U.toKg(225, .lb) == 102.06)
        #expect(U.fromKg(102.06, .lb) == 225)
        #expect(U.toKg(100, .kg) == 100)
        #expect(abs(U.toKg(82.555, .kg) - 82.56) < 0.01)
        #expect(U.fromKg(82.5, .kg) == 82.5)
        #expect(U.formatWeight(102.06, .lb) == "225 lb")
        #expect(U.formatWeight(60, .kg) == "60 kg")
    }

    @Test func distance() {
        #expect(U.formatDistance(800, .km) == "800 m")
        #expect(U.formatDistance(1000, .km) == "1 km")
        #expect(U.formatDistance(1500) == "1.5 km")
        #expect(U.formatDistance(12070, .km) == "12.07 km")
        #expect(U.formatDistance(12070, .mi) == "7.50 mi")
        #expect(U.formatDistance(1609.344, .mi) == "1.00 mi")
        #expect(U.formatDistance(100, .mi) == "0.06 mi")
        #expect(U.toMetres(1.5, .mi) == 2414)
        #expect(U.toMetres(5, .km) == 5000)
        #expect(U.toMetres(400, .m) == 400)
        #expect(U.distanceInputValue(2414, .mi) == "1.5")
        #expect(U.distanceInputValue(5000, .km) == "5")
        #expect(U.distanceInputValue(400, .m) == "400")
        for mi in [1, 3.1, 10, 26.2] {
            #expect(abs(Double(U.distanceInputValue(U.toMetres(mi, .mi), .mi))! - mi) < 0.0005)
        }
        #expect(U.displayDistanceUnit(sport: "swim", .mi) == .km)
        #expect(U.displayDistanceUnit(sport: "run", .mi) == .mi)
        #expect(U.displayDistanceUnit(sport: nil, .km) == .km)
    }

    @Test func sportDistance() {
        #expect(U.formatSportDistance(3150, sport: "swim", .km) == "3,150 m")
        #expect(U.formatSportDistance(3150, sport: "swim", .mi) == "3,150 m")
        #expect(U.formatSportDistance(950, sport: "swim", .km) == "950 m")
        #expect(U.formatSportDistance(3150.4, sport: "swim", .km) == "3,150 m")
        #expect(U.formatSportDistance(5000, sport: "run", .km) == "5 km")
        #expect(U.formatSportDistance(5000, sport: "run", .mi) == U.formatDistance(5000, .mi))
        #expect(U.formatSportDistance(3150, sport: nil, .km) == U.formatDistance(3150, .km))
        #expect(U.formatSportDistance(3150, sport: nil, .mi) == U.formatDistance(3150, .mi))
    }

    @Test func pace() {
        #expect(U.formatPace(280, .km) == "4:40 /km")
        #expect(U.formatPace(279.6, .mi) == "7:30 /mi")
        #expect(U.formatPace(298.3, .mi) == "8:00 /mi")
        #expect(U.formatPace(299.6, .km) == "5:00 /km")
        #expect(U.paceToInput(239.5, .km) == "4:00")
        #expect(U.parsePace("7:30", .mi) == .seconds(279.6))
        #expect(U.parsePace("8:00", .mi) == .seconds(298.3))
        #expect(U.parsePace("4:15", .km) == .seconds(255))
        #expect(U.parsePace("", .mi) == .empty)
        #expect(U.parsePace("5:75", .mi) == .raw("5:75"))
        #expect(U.parsePace("abc", .km) == .raw("abc"))
        for text in ["6:00", "7:30", "9:59", "10:15"] {
            guard case .seconds(let s) = U.parsePace(text, .mi) else {
                Issue.record("not parsed: \(text)")
                continue
            }
            #expect(U.paceToInput(s, .mi) == text)
        }
    }

    @Test func volume() {
        #expect(U.formatVolume(992.8, .lb) == "2,189 lb")
        #expect(U.formatVolume(7017.4, .kg) == "7,017 kg")
        #expect(U.formatVolume(0, .kg) == "0 kg")
        #expect(U.formatVolume(2.45 * 0.45359237, .lb) == "2 lb")
    }

    @Test func goalDistance() {
        #expect(U.goalDistanceToKm(62, .mi) == 99.779)
        #expect(U.goalDistanceToKm(99.7794, .km) == 99.7794)
        for mi in [62, 26.2, 100, 0.5, 1242, 13.1] {
            #expect(U.goalDistanceInputValue(U.goalDistanceToKm(mi, .mi), .mi) == JSNumber.string(mi))
        }
        #expect(U.goalDistanceInputValue(160, .km) == "160")
        #expect(U.goalDistanceInputValue(99.779, .km) == "99.779")
        #expect(U.formatGoalDistance(99.779, .mi) == "62 mi")
        #expect(U.formatGoalDistance(42.195, .mi) == "26.22 mi")
        #expect(U.formatGoalDistance(2000, .mi) == "1,242.74 mi")
        #expect(U.formatGoalDistance(90, .km) == "90 km")
        #expect(U.maxGoalDistance(2000, .mi) == 1242)
        #expect(U.maxGoalDistance(2000, .km) == 2000)
    }

    @Test func durations() {
        #expect(DurationText.parse("") == .empty)
        #expect(DurationText.parse("5:00") == .seconds(300))
        #expect(DurationText.parse("1:05:30") == .seconds(3930))
        for bad in ["5:75", "abc", "300", "0:75", "1:2:3:4", "5：00", "-1:00"] {
            #expect(DurationText.parse(bad) == .raw(bad))
        }
        #expect(DurationText.format(seconds: 300) == "5:00")
        #expect(DurationText.format(seconds: 3930) == "1:05:30")
    }

    @Test(arguments: [
        (0.30000000000000004, "0.30000000000000004"), (1e+21, "1e+21"), (1e-7, "1e-7"),
        (0.0000015, "0.0000015"), (100, "100"), (-2.5, "-2.5"),
        (123456789012345680, "123456789012345680"), (5e-324, "5e-324"),
        (0.3333333333333333, "0.3333333333333333"),
    ])
    func numberText(value: Double, expected: String) {
        #expect(JSNumber.string(value) == expected)
    }

    @Test(arguments: [
        (0.125, "0.13"), (0.375, "0.38"), (0.625, "0.63"), (-0.125, "-0.13"), (1.005, "1.00"),
        (2.675, "2.67"), (0.005, "0.01"), (0.015, "0.01"), (1234.5, "1234.50"), (-0.001, "-0.00"),
    ])
    func toFixed(value: Double, expected: String) {
        #expect(JSNumber.fixed2(value) == expected)
    }

    @Test func roundsLikeJavaScript() {
        #expect(JSNumber.round(2.5) == 3)
        #expect(JSNumber.round(-2.5) == -2)
        #expect(JSNumber.round(0.49999999999999994) == 0)
    }

    @Test(arguments: [
        (0, "0 m", "0.00 mi", "0 m", "0", "0"),
        (0.5, "0.5 m", "0.00 mi", "1 m", "0.0005", "0.0003"),
        (999, "999 m", "0.62 mi", "999 m", "0.999", "0.6207"),
        (999.5, "999.5 m", "0.62 mi", "1,000 m", "0.9995", "0.6211"),
        (1000, "1 km", "0.62 mi", "1,000 m", "1", "0.6214"),
        (1004, "1 km", "0.62 mi", "1,004 m", "1.004", "0.6239"),
        (1005, "1.01 km", "0.62 mi", "1,005 m", "1.005", "0.6245"),
        (1015, "1.02 km", "0.63 mi", "1,015 m", "1.015", "0.6307"),
        (21097.5, "21.1 km", "13.11 mi", "21,098 m", "21.0975", "13.1094"),
        (42195, "42.2 km", "26.22 mi", "42,195 m", "42.195", "26.2188"),
        (1234567, "1234.57 km", "767.12 mi", "1,234,567 m", "1234.567", "767.1244"),
    ])
    func distanceTable(m: Double, km: String, mi: String, swim: String, inKm: String, inMi: String) {
        #expect(U.formatDistance(m, .km) == km)
        #expect(U.formatDistance(m, .mi) == mi)
        #expect(U.formatSportDistance(m, sport: "swim", .km) == swim)
        #expect(U.distanceInputValue(m, .km) == inKm)
        #expect(U.distanceInputValue(m, .mi) == inMi)
    }

    @Test(arguments: [
        (0, "0 kg", "0 lb", "0 kg", "0 lb", 0),
        (0.05, "0.1 kg", "0.1 lb", "0 kg", "0 lb", 0.02),
        (2.5, "2.5 kg", "5.5 lb", "3 kg", "6 lb", 1.13),
        (61.25, "61.3 kg", "135 lb", "61 kg", "135 lb", 27.78),
        (100, "100 kg", "220.5 lb", "100 kg", "220 lb", 45.36),
        (142.88, "142.9 kg", "315 lb", "143 kg", "315 lb", 64.81),
        (1000.04, "1000 kg", "2204.7 lb", "1,000 kg", "2,205 lb", 453.61),
        (12345.67, "12345.7 kg", "27217.5 lb", "12,346 kg", "27,218 lb", 5599.9),
    ])
    func weightTable(value: Double, kg: String, lb: String, volumeKg: String, volumeLb: String, asLb: Double) {
        #expect(U.formatWeight(value, .kg) == kg)
        #expect(U.formatWeight(value, .lb) == lb)
        #expect(U.formatVolume(value, .kg) == volumeKg)
        #expect(U.formatVolume(value, .lb) == volumeLb)
        #expect(U.toKg(value, .lb) == asLb)
    }

    @Test(arguments: [
        (0, "0:00 /km", "0:00 /mi"), (59.4, "0:59 /km", "1:36 /mi"), (59.5, "1:00 /km", "1:36 /mi"),
        (240, "4:00 /km", "6:26 /mi"), (299.5, "5:00 /km", "8:02 /mi"),
        (599.6, "10:00 /km", "16:05 /mi"), (2236.9, "37:17 /km", "1:00:00 /mi"),
        (3599.5, "1:00:00 /km", "1:36:33 /mi"), (3661, "1:01:01 /km", "1:38:12 /mi"),
    ])
    func paceTable(seconds: Double, km: String, mi: String) {
        #expect(U.formatPace(seconds, .km) == km)
        #expect(U.formatPace(seconds, .mi) == mi)
    }

    @Test(arguments: [
        ("0:00", ParsedDuration.seconds(0), ParsedDuration.seconds(0)),
        ("1:00", .seconds(60), .seconds(37.3)),
        ("9:59", .seconds(599), .seconds(372.2)),
        ("59:59", .seconds(3599), .seconds(2236.3)),
        ("1:00:00", .seconds(3600), .seconds(2236.9)),
        ("90:00", .seconds(5400), .seconds(3355.4)),
        ("1:60:00", .raw("1:60:00"), .raw("1:60:00")),
        (" 5:00 ", .seconds(300), .seconds(186.4)),
        ("100:00", .raw("100:00"), .raw("100:00")),
        ("5:5", .raw("5:5"), .raw("5:5")),
    ])
    func parsePaceTable(text: String, km: ParsedDuration, mi: ParsedDuration) {
        #expect(U.parsePace(text, .km) == km)
        #expect(U.parsePace(text, .mi) == mi)
    }

    @Test(arguments: [
        (0, "0 km", "0 mi", "0", 0), (1, "1 km", "0.62 mi", "0.62", 1.609),
        (5, "5 km", "3.11 mi", "3.11", 8.047), (10, "10 km", "6.21 mi", "6.21", 16.093),
        (21.0975, "21.0975 km", "13.11 mi", "13.11", 33.953),
        (42.195, "42.195 km", "26.22 mi", "26.22", 67.906),
        (160.934, "160.934 km", "100 mi", "100", 258.998),
        (1609.344, "1609.344 km", "1,000 mi", "1000", 2589.988),
        (2000.5, "2000.5 km", "1,243.05 mi", "1243.05", 3219.493),
    ])
    func goalTable(value: Double, km: String, mi: String, input: String, fromMiles: Double) {
        #expect(U.formatGoalDistance(value, .km) == km)
        #expect(U.formatGoalDistance(value, .mi) == mi)
        #expect(U.goalDistanceInputValue(value, .mi) == input)
        #expect(U.goalDistanceToKm(value, .mi) == fromMiles)
    }

    @Test(arguments: [
        (0, "0:00"), (5, "0:05"), (59, "0:59"), (60, "1:00"), (3599, "59:59"), (3600, "1:00:00"),
        (3661, "1:01:01"), (36000, "10:00:00"), (90.5, "1:30.5"),
    ])
    func durationTable(seconds: Double, expected: String) {
        #expect(DurationText.format(seconds: seconds) == expected)
    }
}
