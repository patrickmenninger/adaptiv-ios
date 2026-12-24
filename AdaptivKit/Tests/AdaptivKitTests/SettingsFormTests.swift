import Foundation
import Testing

@testable import AdaptivKit

/// The recorded profile with values changed.
private func profile(_ changes: [String: Any] = [:]) throws -> Profile {
    let data = try edited("settings") { object in
        edit(&object, "profile") { values in
            for (key, value) in changes { values[key] = value }
        }
    }
    return try decoded(SettingsViewData.self, from: data).profile
}

private func draft(_ changes: [String: Any] = [:]) throws -> SettingsDraft {
    SettingsDraft(try profile(changes))
}

@Suite struct SettingsDraftTests {
    @Test func startsAsStored() throws {
        let draft = try draft()
        #expect(draft.fields.displayName == "Alex" && draft.fields.timezone == "America/New_York")
        #expect(draft.fields.maxHr == "" && draft.fields.ftp == "" && draft.fields.css == "")
        #expect(!draft.isDirty && draft.problems().isEmpty)
        let body = try #require(draft.body())
        #expect(body.expectedUpdatedAt == "2026-12-22T16:22:44.446206+00:00")
        #expect(body.maxHrBpm == nil && body.cssSPer100m == nil && body.runThresholdPaceSPerKm == nil)
    }

    @Test func untouchedTimesAreSentAsStored() throws {
        var draft = try draft(["css_s_per_100m": 95.5, "run_threshold_pace_s_per_km": 280.4])
        #expect(draft.fields.css == "1:36" && draft.fields.thresholdPace == "4:40")
        #expect(draft.body()?.cssSPer100m == 95.5)
        #expect(draft.body()?.runThresholdPaceSPerKm == 280.4)

        // Typed and restored counts as untouched.
        draft.fields.css = "1:40"
        #expect(draft.isDirty && draft.body()?.cssSPer100m == 100)
        draft.fields.css = "1:36"
        #expect(!draft.isDirty && draft.body()?.cssSPer100m == 95.5)
        draft.fields.css = " 1:36 "
        #expect(draft.body()?.cssSPer100m == 95.5)
    }

    @Test func untouchedPaceAtTheLimitInMilesIsNotRefused() throws {
        // 120 s/km shows as 3:13 per mile, which reads back below the limit.
        let draft = try draft(["pace_unit": "mi", "run_threshold_pace_s_per_km": 120])
        #expect(draft.fields.thresholdPace == "3:13")
        #expect(draft.body()?.runThresholdPaceSPerKm == 120)
    }

    @Test func thresholdPaceIsReadInTheSavedUnit() throws {
        var draft = try draft(["run_threshold_pace_s_per_km": 280])
        draft.fields.paceUnit = .mi
        draft.fields.thresholdPace = "5:00"
        let body = try #require(draft.body())
        #expect(draft.thresholdUnit == .km && body.paceUnit == .mi && body.runThresholdPaceSPerKm == 300)

        draft.saved(body, updatedAt: "2027-01-01T00:00:00+00:00")
        #expect(draft.thresholdUnit == .mi && draft.fields.thresholdPace == "8:03")
        #expect(!draft.isDirty)
        #expect(draft.body()?.runThresholdPaceSPerKm == 300)
        #expect(draft.body()?.expectedUpdatedAt == "2027-01-01T00:00:00+00:00")
    }

    @Test func milesAreConverted() throws {
        var draft = try draft(["pace_unit": "mi"])
        draft.fields.thresholdPace = "7:30"
        #expect(draft.body()?.runThresholdPaceSPerKm == 279.6)
    }

    @Test(arguments: [
        ("100", Int?.some(100)), ("230", 230), (" 150 ", 150), ("", nil), ("   ", nil), ("\u{a0}\t", nil),
        ("150.0", 150),
    ])
    func maxHeartRate(text: String, value: Int?) throws {
        var draft = try draft(["max_hr_bpm": 190])
        draft.fields.maxHr = text
        #expect(draft.problems().isEmpty)
        #expect(draft.body()?.maxHrBpm == value)
    }

    @Test(arguments: [
        ("99", "Max heart rate must be 100-230"), ("231", "Max heart rate must be 100-230"),
        ("0", "Max heart rate must be 100-230"), ("150.5", "Max heart rate must be a whole number"),
        ("150,5", "Max heart rate must be a whole number"), ("abc", "Max heart rate must be a whole number"),
        ("nan", "Max heart rate must be a whole number"),
    ])
    func wrongMaxHeartRate(text: String, message: String) throws {
        var draft = try draft()
        draft.fields.maxHr = text
        #expect(draft.problems()[.maxHr] == message)
        #expect(draft.body() == nil)
    }

    @Test func ftp() throws {
        var draft = try draft()
        for (text, value) in [("50", 50), ("600", 600)] {
            draft.fields.ftp = text
            #expect(draft.body()?.ftpW == value)
        }
        for text in ["49", "601"] {
            draft.fields.ftp = text
            #expect(draft.problems()[.ftp] == "FTP must be 50-600")
        }
        draft.fields.ftp = "200.5"
        #expect(draft.problems()[.ftp] == "FTP must be a whole number")
    }

    @Test func css() throws {
        var draft = try draft()
        for (text, value) in [("0:40", 40.0), ("5:00", 300), ("1:45", 105)] {
            draft.fields.css = text
            #expect(draft.body()?.cssSPer100m == value)
        }
        for text in ["0:39", "5:01", "1:00:00"] {
            draft.fields.css = text
            #expect(draft.problems()[.css] == "CSS must be between 0:40 and 5:00 per 100 m.")
        }
        for text in ["105", "1:5", "1:75", "fast"] {
            draft.fields.css = text
            #expect(draft.problems()[.css] == "Enter CSS as m:ss, for example 1:45.")
        }
    }

    @Test func thresholdPaceMessages() throws {
        var km = try draft()
        for (text, value) in [("2:00", 120.0), ("15:00", 900)] {
            km.fields.thresholdPace = text
            #expect(km.body()?.runThresholdPaceSPerKm == value)
        }
        km.fields.thresholdPace = "1:59"
        #expect(km.problems()[.thresholdPace] == "Threshold pace must be between 2:00 and 15:00 per km.")
        km.fields.thresholdPace = "x"
        #expect(km.problems()[.thresholdPace] == "Enter the threshold pace as m:ss, for example 4:40.")

        var mi = try draft(["pace_unit": "mi"])
        mi.fields.thresholdPace = "30:00"
        #expect(mi.problems()[.thresholdPace] == "Threshold pace must be between 3:13 and 24:08 per mi.")
        mi.fields.thresholdPace = "x"
        #expect(mi.problems()[.thresholdPace] == "Enter the threshold pace as m:ss, for example 7:30.")
    }

    @Test func allProblemsAtOnce() throws {
        var draft = try draft()
        draft.fields.displayName = String(repeating: "a", count: 101)
        draft.fields.maxHr = "1"
        draft.fields.ftp = "1"
        draft.fields.css = "1"
        draft.fields.thresholdPace = "1"
        let problems = draft.problems()
        #expect(Set(problems.fields.keys) == [.displayName, .maxHr, .ftp, .css, .thresholdPace])
        #expect(problems[.displayName] == "Display name can be at most 100 characters.")
    }

    @Test func displayName() throws {
        var draft = try draft()
        draft.fields.displayName = "  Sam \u{a0}"
        #expect(draft.body()?.displayName == "Sam")
        draft.fields.displayName = "   "
        #expect(draft.body() != nil && draft.body()?.displayName == nil)
        // Counted as JavaScript does, in UTF-16.
        draft.fields.displayName = String(repeating: "😀", count: 50)
        #expect(draft.problems().isEmpty)
        draft.fields.displayName += "a"
        #expect(draft.problems()[.displayName] != nil)

        let spaced = try self.spacedName()
        #expect(spaced.body()?.displayName == " Alex ")
    }

    private func spacedName() throws -> SettingsDraft {
        try draft(["display_name": " Alex "])
    }

    @Test func unknownTimezoneIsKept() throws {
        let draft = try draft(["timezone": "Nowhere/Unknown"])
        #expect(draft.body()?.timezone == "Nowhere/Unknown")
    }

    @Test func newerStampWithTheSameValuesIsTakenWithoutTouchingTheText() throws {
        var draft = try draft()
        draft.fields.ftp = "250"
        draft.receive(try profile(["coach_auto_apply_enabled": true, "updated_at": "2026-12-23T00:00:00+00:00"]))
        #expect(draft.fields.ftp == "250" && draft.isDirty)
        #expect(draft.body()?.expectedUpdatedAt == "2026-12-23T00:00:00+00:00")
    }

    @Test func changeElsewhereKeepsTheOldStampWhileTyping() throws {
        var draft = try draft()
        draft.fields.ftp = "250"
        draft.receive(try profile(["weight_unit": "lb", "updated_at": "2026-12-23T00:00:00+00:00"]))
        #expect(draft.fields.ftp == "250" && draft.fields.weightUnit == .kg)
        #expect(draft.body()?.expectedUpdatedAt == "2026-12-22T16:22:44.446206+00:00")
    }

    @Test func changeElsewhereReplacesAnUntouchedForm() throws {
        var draft = try draft()
        draft.receive(try profile(["weight_unit": "lb", "updated_at": "2026-12-23T00:00:00+00:00"]))
        #expect(draft.fields.weightUnit == .lb && !draft.isDirty)
        // An older copy changes nothing.
        draft.receive(try profile())
        #expect(draft.fields.weightUnit == .lb)
        #expect(draft.body()?.expectedUpdatedAt == "2026-12-23T00:00:00+00:00")
    }

    @Test func savedAnswerIsRecognised() throws {
        var draft = try draft()
        draft.fields.css = "1:40"
        let body = try #require(draft.body())
        #expect(try profile(["css_s_per_100m": 100]).shows(body))
        #expect(try !profile().shows(body))
        #expect(try !profile(["css_s_per_100m": 100, "timezone": "UTC"]).shows(body))
    }
}

@Suite struct SingleChangeTests {
    @Test func oneChangeSendsTheRestAsStored() throws {
        let draft = try draft(["css_s_per_100m": 95.5, "ftp_w": 240])
        guard case .send(let edited, let body) = draft.changing(.weightUnit, { $0.weightUnit = .lb }) else {
            Issue.record("not sent")
            return
        }
        #expect(edited.fields.weightUnit == .lb)
        #expect(body.weightUnit == .lb && body.cssSPer100m == 95.5 && body.ftpW == 240)
        #expect(body.expectedUpdatedAt == "2026-12-22T16:22:44.446206+00:00")
    }

    @Test func nothingChangedIsNotSent() throws {
        let draft = try draft(["css_s_per_100m": 95.5])
        #expect(draft.changing(.css, { $0.css = "1:36" }) == .unchanged)
        #expect(draft.changing(.weekStart, { $0.weekStart = draft.fields.weekStart }) == .unchanged)
    }

    @Test func refusedValueGivesItsSentence() throws {
        let draft = try draft()
        #expect(draft.changing(.ftp, { $0.ftp = "2" }) == .refused("FTP must be 50-600"))
    }

    @Test func clearedNumberIsSentAsNothing() throws {
        let draft = try draft(["max_hr_bpm": 188])
        guard case .send(_, let body) = draft.changing(.maxHr, { $0.maxHr = "" }) else {
            Issue.record("not sent")
            return
        }
        #expect(body.maxHrBpm == nil)
    }

    @Test func numbersReadWithTheirUnit() throws {
        let draft = try draft(["max_hr_bpm": 188, "pace_unit": "mi", "run_threshold_pace_s_per_km": 280])
        #expect(TrainingNumber.maxHr.display(draft, fields: draft.fields) == "188 bpm")
        #expect(TrainingNumber.thresholdPace.display(draft, fields: draft.fields).hasSuffix("/mi"))
        #expect(TrainingNumber.ftp.display(draft, fields: draft.fields) == "Not set")
    }

    @Test func placeOfATimezone() {
        #expect(SettingsText.place("America/Argentina/Buenos_Aires") == "Buenos Aires")
        #expect(SettingsText.place("UTC") == "UTC")
    }

    @Test func activeTokensAreThoseNotRevoked() throws {
        let view = try decoded(SettingsViewData.self, from: edited("settings") { _ in })
        #expect(CoachAccessText.active(view.tokens) == "1 active")
    }
}

@Suite struct SettingsTextTests {
    @Test func words() {
        #expect(WeekStart.allCases.map(SettingsText.weekday).first == "Sunday")
        #expect(SettingsText.weekday(.saturday) == "Saturday")
        #expect(SettingsText.saved == "Settings saved.")
        #expect(SettingsText.fixFields == "Please fix the highlighted fields.")
        #expect(SettingsText.themeHelp == "Match iPhone follows your device. Saved on this device only.")
    }

    @Test func refusedFieldGetsItsSentence() {
        let result = SettingsText.refusal(
            message: SettingsText.fixFields, details: ["Choose a timezone from the list."],
            issues: [APIIssue(path: [.key("timezone")])])
        #expect(result.problems[.timezone] == "Choose a timezone from the list.")
        #expect(result.details.isEmpty && result.message == SettingsText.fixFields)
    }

    @Test func refusalOfSomethingElseStaysWithTheForm() {
        let result = SettingsText.refusal(
            message: "This page is out of date.", details: [],
            issues: [APIIssue(path: [.key("expected_updated_at")])])
        #expect(result.problems.isEmpty && result.message == "This page is out of date.")
        #expect(SettingsText.refusal(message: nil, details: [], issues: []).message == SettingsText.notSaved)
    }

    @Test func timezones() {
        let names = TimezoneChoices.list(
            known: ["Europe/Oslo", "America/New_York"], extra: ["Nowhere/Unknown", "Europe/Oslo", ""])
        #expect(names == ["America/New_York", "Europe/Oslo", "Nowhere/Unknown", "UTC"])
        #expect(TimezoneChoices.matching(" new york", in: names) == ["America/New_York"])
        #expect(TimezoneChoices.matching("OSLO", in: names) == ["Europe/Oslo"])
        #expect(TimezoneChoices.matching("", in: names) == names)
        #expect(TimezoneChoices.matching("zzz", in: names).isEmpty)
    }

    @Test func themeChoice() {
        #expect(ThemeChoice(stored: nil) == .system)
        #expect(ThemeChoice(stored: "sepia") == .system)
        #expect(ThemeChoice(stored: "dark") == .dark)
        #expect(ThemeChoice.allCases.map(\.label) == ["Match iPhone", "Dark", "Light"])
    }

    @Test func pickerCalendarOnlyChangesTheFirstWeekday() throws {
        #expect(PickerCalendar.make(weekStart: .sunday, deviceFirstWeekday: 2).firstWeekday == 1)
        #expect(PickerCalendar.make(weekStart: .monday, deviceFirstWeekday: 1).firstWeekday == 2)
        #expect(PickerCalendar.make(weekStart: .saturday, deviceFirstWeekday: 1).firstWeekday == 7)
        #expect(PickerCalendar.make(weekStart: nil, deviceFirstWeekday: 7).firstWeekday == 7)
        for start in WeekStart.allCases {
            let calendar = PickerCalendar.make(weekStart: start, deviceFirstWeekday: 1)
            #expect(calendar.identifier == .gregorian && calendar.timeZone.secondsFromGMT() == 0)
            let date = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 12)))
            let parts = calendar.dateComponents([.year, .month, .day], from: date)
            #expect(parts.year == 2026 && parts.month == 3 && parts.day == 1)
        }
    }

    @Test func savedWeekGivesTheWeekStart() throws {
        let week = try decodeFixture(WeekSummaryViewData.self, "week-summary")
        let snapshot = WidgetSnapshot(week: week, timezone: "UTC")
        // The recorded week starts on the recorded profile's Monday.
        #expect(snapshot.profileWeekStart == .monday)
    }
}
