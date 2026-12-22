import Foundation
import Testing

@testable import AdaptivKit

private func at(_ text: String) -> Date { Instant(text)!.date }

/// Cases of `time-format.test.ts` and `lib/dates.test.ts`, then tables printed by Node 24.
@Suite struct TimeAndDateTests {
    @Test func twelveHour() {
        let cases = [
            ("00:00", "12:00 AM"), ("12:00", "12:00 PM"), ("18:00", "6:00 PM"), ("00:05", "12:05 AM"),
            ("23:59", "11:59 PM"), ("06:30:00", "6:30 AM"), ("6:05", "6:05 AM"),
            ("10:30:45", "10:30 AM"), ("10:30:45.123", "10:30 AM"),
        ]
        for (input, expected) in cases { #expect(TimeFormat.formatTime12(input) == expected) }
        for bad in [nil, "", "nope", "24:00", "12:60", "12", "1:2", "12:30:5", "12:30."] {
            #expect(TimeFormat.formatTime12(bad) == nil)
        }
        #expect(TimeFormat.splitTime12("18:00") == Time12(time: "6:00", period: "PM"))
        #expect(TimeFormat.splitTime12("06:30:00") == Time12(time: "6:30", period: "AM"))
        #expect(TimeFormat.splitTime12("00:00") == Time12(time: "12:00", period: "AM"))
        #expect(TimeFormat.splitTime12(nil) == nil)
        #expect(TimeFormat.splitTime12("x") == nil)
    }

    @Test func instants() {
        let iso = "2026-12-01T18:14:00Z"
        #expect(TimeFormat.formatInstantTime12(iso, timeZone: "UTC") == "6:14 PM")
        #expect(TimeFormat.formatInstantTime12(iso, timeZone: "America/New_York") == "1:14 PM")
        #expect(TimeFormat.formatInstantTime12(iso, timeZone: "Europe/Berlin") == "7:14 PM")
        #expect(TimeFormat.formatInstantTime12("2026-12-01T00:00:00Z", timeZone: "UTC") == "12:00 AM")
        #expect(TimeFormat.formatInstantTime12(at("2026-12-01T12:00:00Z"), timeZone: "UTC") == "12:00 PM")
        #expect(TimeFormat.formatInstantTime12("2026-07-01T18:00:00Z", timeZone: "America/New_York") == "2:00 PM")
        #expect(TimeFormat.formatInstantTime12("nope", timeZone: "UTC") == nil)
        #expect(TimeFormat.formatInstantTime12(iso, timeZone: "Not/AZone") == nil)
        #expect(
            TimeFormat.mediumDateTime12(at("2026-12-03T17:30:00Z"), timeZone: "Europe/Berlin")
                == "3 Dec 2026, 6:30 PM")
    }

    @Test func todayAndTomorrow() {
        let now = at("2026-03-01T03:30:00Z")
        #expect(DateText.today(in: "UTC", now: now)?.description == "2026-03-01")
        #expect(DateText.today(in: "America/Los_Angeles", now: now)?.description == "2026-02-28")
        #expect(DateText.today(in: "Pacific/Auckland", now: now)?.description == "2026-03-01")
        #expect(DateText.tomorrow(in: "UTC", now: now)?.description == "2026-03-02")
        #expect(DateText.tomorrow(in: "America/Los_Angeles", now: now)?.description == "2026-03-01")
        for (instant, expected) in [
            ("2026-02-28T12:00:00Z", "2026-03-01"), ("2026-12-31T12:00:00Z", "2027-01-01"),
            ("2028-02-28T12:00:00Z", "2028-02-29"),
        ] {
            #expect(DateText.tomorrow(in: "UTC", now: at(instant))?.description == expected)
        }
        #expect(DateText.today(in: "Not/AZone", now: now) == nil)
    }

    @Test(arguments: [
        ("2026-03-08T04:59:00Z", "America/New_York", "2026-03-07"),
        ("2026-03-08T05:00:00Z", "America/New_York", "2026-03-08"),
        ("2026-11-01T03:59:00Z", "America/New_York", "2026-10-31"),
        ("2026-11-01T04:00:00Z", "America/New_York", "2026-11-01"),
        ("2026-10-20T23:30:00Z", "Pacific/Auckland", "2026-10-21"),
        ("2026-10-20T01:30:00Z", "America/Los_Angeles", "2026-10-19"),
    ])
    func localDates(instant: String, zone: String, expected: String) {
        #expect(DateText.localDate(of: instant, timeZone: zone)?.description == expected)
    }

    @Test func calendarDateWords() {
        #expect(DateText.formatCalendarDate("2026-10-28") == "28 Oct 2026")
        #expect(DateText.formatCalendarDate("2026-10-28", style: .weekday) == "Wed 28 Oct")
        #expect(DateText.formatCalendarDate("2026-10-28", style: .weekdayYear) == "Wed, 28 Oct 2026")
        #expect(DateText.formatCalendarDate("2026-01-01") == "1 Jan 2026")
        #expect(DateText.formatCalendarDate("2026-12-31") == "31 Dec 2026")
        #expect(DateText.formatCalendarDate("2028-02-29") == "29 Feb 2028")
        for bad in ["not a date", "2026-02-30", "2026-10-28T10:00:00Z"] {
            #expect(DateText.formatCalendarDate(bad) == bad)
        }
    }

    @Test func homeDateTime() {
        let now = at("2026-10-28T12:00:00Z")
        #expect(
            DateText.formatDateTime("2026-10-25T05:43:00Z", timeZone: "America/New_York", now: now)
                == "Sun, Oct 25 · 1:43 AM")
        #expect(DateText.formatDateTime("2026-10-25T05:43:00Z", timeZone: "UTC", now: now) == "Sun, Oct 25 · 5:43 AM")
        #expect(
            DateText.formatDateTime("2025-12-31T23:30:00Z", timeZone: "UTC", now: now)
                == "Wed, Dec 31, 2025 · 11:30 PM")
        #expect(DateText.formatDateTime("nope", timeZone: "UTC", now: now) == "nope")
        #expect(DateText.formatDateTime("2026-10-25T05:43:00Z", timeZone: "Not/AZone", now: now) == nil)
    }

    @Test(arguments: [
        ("2026-01-05", "5 Jan 2026", "Mon 5 Jan", "Mon, 5 Jan 2026", "Mon, Jan 5, 2026", "Mon, Jan 5"),
        ("2026-09-05", "5 Sept 2026", "Sat 5 Sept", "Sat, 5 Sept 2026", "Sat, Sep 5, 2026", "Sat, Sep 5"),
        ("2024-02-29", "29 Feb 2024", "Thu 29 Feb", "Thu, 29 Feb 2024", "Thu, Feb 29, 2024", "Thu, Feb 29"),
        ("1999-12-31", "31 Dec 1999", "Fri 31 Dec", "Fri, 31 Dec 1999", "Fri, Dec 31, 1999", "Fri, Dec 31"),
        ("1500-03-01", "1 Mar 1500", "Thu 1 Mar", "Thu, 1 Mar 1500", "Thu, Mar 1, 1500", "Thu, Mar 1"),
        ("0001-02-03", "3 Feb 1", "Sat 3 Feb", "Sat, 3 Feb 1", "Sat, Feb 3, 1", "Sat, Feb 3"),
        ("0000-01-01", "1 Jan 1", "Sat 1 Jan", "Sat, 1 Jan 1", "Sat, Jan 1, 1", "Sat, Jan 1"),
        ("2025-02-29", "2025-02-29", "2025-02-29", "2025-02-29", "Sat, Mar 1, 2025", "Sat, Mar 1"),
    ])
    func dateTable(date: String, medium: String, weekday: String, weekdayYear: String, us: String, usNoYear: String) {
        #expect(DateText.formatCalendarDate(date) == medium)
        #expect(DateText.formatCalendarDate(date, style: .weekday) == weekday)
        #expect(DateText.formatCalendarDate(date, style: .weekdayYear) == weekdayYear)
        #expect(DateText.formatShortDate(date) == us)
        #expect(DateText.formatShortDate(date, withYear: false) == usNoYear)
    }

    @Test(arguments: zip(
        1...12,
        ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sept", "Oct", "Nov", "Dec"]))
    func britishMonths(month: Int, name: String) {
        let date = "2026-\(month < 10 ? "0" : "")\(month)-05"
        #expect(DateText.formatCalendarDate(date) == "5 \(name) 2026")
    }

    @Test(arguments: [
        ("2026-09-30T23:59:59.999999+00:00", "UTC", "Wed, Sep 30 · 11:59 PM", "30 Sept 2026, 11:59 PM", "2026-09-30"),
        ("2026-03-08T07:00:00Z", "America/New_York", "Sun, Mar 8 · 3:00 AM", "8 Mar 2026, 3:00 AM", "2026-03-08"),
        ("2026-01-01T02:00:00+02:00", "America/Los_Angeles", "Wed, Dec 31, 2025 · 4:00 PM", "31 Dec 2025, 4:00 PM", "2025-12-31"),
        ("2026-10-04T13:30:00Z", "Australia/Lord_Howe", "Mon, Oct 5 · 12:30 AM", "5 Oct 2026, 12:30 AM", "2026-10-05"),
        ("2026-06-15T18:15:00Z", "Asia/Kathmandu", "Tue, Jun 16 · 12:00 AM", "16 Jun 2026, 12:00 AM", "2026-06-16"),
        ("2025-12-31T12:00:00Z", "Pacific/Kiritimati", "Thu, Jan 1 · 2:00 AM", "1 Jan 2026, 2:00 AM", "2026-01-01"),
    ])
    func zoneTable(instant: String, zone: String, home: String, medium: String, day: String) {
        let now = at("2026-10-28T12:00:00Z")
        #expect(DateText.formatDateTime(instant, timeZone: zone, now: now) == home)
        #expect(TimeFormat.mediumDateTime12(at(instant), timeZone: zone) == medium)
        #expect(DateText.localDate(of: instant, timeZone: zone)?.description == day)
    }
}
