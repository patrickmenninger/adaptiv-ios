import Foundation
import Testing

@testable import AdaptivKit

@Suite struct DateTypeTests {
    @Test(arguments: [
        ("2026-03-04T06:30:00Z", 1_772_605_800.0),
        ("2026-03-04T06:30:00+00:00", 1_772_605_800.0),
        ("2026-03-04T06:30:00.123456+00:00", 1_772_605_800.123456),
        ("2026-03-04T06:30:00.5Z", 1_772_605_800.5),
        ("2026-03-04T08:00:00+01:30", 1_772_605_800.0),
        ("2026-03-04T01:30:00-05:00", 1_772_605_800.0),
    ])
    func parsesInstants(text: String, seconds: Double) throws {
        let instant = try JSONDecoder().decode(Instant.self, from: Data("\"\(text)\"".utf8))
        #expect(abs(instant.date.timeIntervalSince1970 - seconds) < 0.000001)
        let again = try JSONDecoder().decode(Instant.self, from: JSONEncoder().encode(instant))
        #expect(abs(again.date.timeIntervalSince(instant.date)) < 0.000001)
    }

    @Test(arguments: [
        "", "2026-03-04", "2026-03-04T06:30:00", "2026-02-30T06:30:00Z", "2026-03-04T24:00:00Z",
        "2026-03-04T06:30:00.1234567Z", "2026-03-04T06:30:00.Z", "2026-03-04 06:30:00Z",
        "2026-03-04T06:30:00+0100", "2026-03-04T06:30:00Zx",
    ])
    func refusesBadInstants(text: String) {
        #expect(Instant(text) == nil)
    }

    @Test func calendarDatesRoundTripWithoutTimezones() throws {
        let date = try JSONDecoder().decode(CalendarDate.self, from: Data(#""2028-02-29""#.utf8))
        #expect((date.year, date.month, date.day) == (2028, 2, 29))
        #expect(try JSONEncoder().encode(date) == Data(#""2028-02-29""#.utf8))
        for bad in ["2026-02-29", "2026-13-01", "2026-1-01", "2026-01-01T00:00:00Z", "", "２０２６-01-01"] {
            #expect(CalendarDate(bad) == nil)
        }
        #expect(CalendarDate("2026-01-31")! < CalendarDate("2026-02-01")!)
    }
}
