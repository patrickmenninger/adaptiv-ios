import Foundation
import Testing

@testable import AdaptivKit

private func settingsView(_ changes: [String: Any] = [:]) throws -> SettingsViewData {
    let data = try edited("settings") { object in
        edit(&object, "profile") { values in
            for (key, value) in changes { values[key] = value }
        }
    }
    return try decoded(SettingsViewData.self, from: data)
}

private func weight(_ change: (inout [String: Any]) -> Void = { _ in }) throws -> WeightViewData {
    try decoded(WeightViewData.self, from: edited("weight", change))
}

private func day(_ text: String) throws -> CalendarDate {
    try #require(CalendarDate(text))
}

@Suite struct CoachSwitchTests {
    @Test func textsAndValues() throws {
        #expect(CoachSwitchKind.weeklyReview.savedText(true) == "Weekly AI review is on.")
        #expect(CoachSwitchKind.weeklyReview.savedText(false) == "Weekly AI review is off.")
        #expect(CoachSwitchKind.nutrition.savedText(true) == "Sharing food and weight with the coach is on.")
        #expect(CoachSwitchKind.autoApply.savedText(false) == "Automatic changes are off.")
        #expect(CoachSwitchKind.allCases.filter(\.asksBeforeTurningOn) == [.autoApply])
        let profile = try settingsView(["coach_nutrition_enabled": true]).profile
        #expect(CoachSwitchKind.nutrition.value(in: profile))
        #expect(!CoachSwitchKind.autoApply.value(in: profile))
        #expect(!CoachSwitchKind.weeklyReview.value(in: profile))
    }

    @Test func lostAnswers() throws {
        let off = try settingsView().profile
        let on = try settingsView(["coach_weekly_review_enabled": true]).profile
        let lost = WriteFailure.uncertain(nil)
        #expect(
            CoachSwitchNote.failure(.weeklyReview, wanted: true, lost, read: on)
                == .saved(.weeklyReview, on: true))
        let failed = CoachSwitchNote.failure(.weeklyReview, wanted: true, lost, read: off)
        #expect(failed.text == "Could not save the setting. Try again." && failed.isError)
        let unsure = CoachSwitchNote.failure(.weeklyReview, wanted: true, lost, read: nil)
        #expect(unsure.text == CoachSwitchNote.unsureText && unsure.isError)
    }

    @Test func refusals() {
        let unsent = CoachSwitchNote.failure(.nutrition, wanted: true, .notSent(nil), read: nil)
        #expect(unsent.text.hasPrefix("The setting was not saved because the server could not be reached."))
        let refused = WriteFailure.refused(message: "Invalid choice.", details: [], issues: [])
        #expect(CoachSwitchNote.failure(.nutrition, wanted: true, refused, read: nil).text == "Invalid choice.")
    }
}

@Suite struct CoachTokenTests {
    @Test func rows() throws {
        let tokens = try settingsView().tokens
        let active = CoachTokenRow(try #require(tokens.first))
        #expect(!active.isRevoked && active.scopes == "review:read, review:propose")
        #expect(active.dates == "Created 2026-12-02 16:22 UTC · Last used 2026-12-21 16:22 UTC")
        let revoked = CoachTokenRow(try #require(tokens.last))
        #expect(revoked.isRevoked)
        #expect(revoked.dates == "Created 2026-11-02 16:22 UTC · Never used · Revoked 2026-11-22 16:22 UTC")
    }

    @Test func datesAreUTC() throws {
        #expect(CoachTokenText.date(try #require(Instant("2027-01-01T01:30:59.9+02:00"))) == "2026-12-31 23:30 UTC")
    }

    @Test func unknownScopeIsShownButNotOffered() throws {
        let data = try edited("settings") { object in
            object["coachScopes"] = ["review:read", "later:scope"]
            editFirst(&object, "tokens") { $0["scopes"] = ["later:scope"] }
        }
        let view = try decoded(SettingsViewData.self, from: data)
        #expect(view.coachScopes.compactMap(\.value) == [.reviewRead])
        #expect(CoachTokenRow(try #require(view.tokens.first)).scopes == "later:scope")
    }

    @Test func formChecks() throws {
        let offered: [CoachScope] = [.plansRequests, .plansPropose, .reviewRead, .reviewPropose]
        var form = CoachTokenForm()
        #expect(offered.allSatisfy(form.isChecked))
        form.label = "  "
        #expect(form.problems(offered: offered).label == "Enter a label")
        #expect(form.body(offered: offered) == nil)
        form.label = String(repeating: "a", count: 61)
        #expect(form.problems(offered: offered).label == "At most 60 characters")
        form.label = " " + String(repeating: "a", count: 60) + " "
        #expect(form.problems(offered: offered).isEmpty)
        form.label = " Weekly "
        form.toggle(.plansRequests)
        let body = try #require(form.body(offered: offered))
        #expect(body.label == "Weekly" && body.scopes == [.plansPropose, .reviewRead, .reviewPropose])
        for scope in offered.dropFirst() { form.toggle(scope) }
        #expect(form.problems(offered: offered).scopes == "Pick at least one scope")
    }

    @Test func refusalGoesUnderItsFields() {
        let fields = CoachTokenForm.refusal(
            message: "Please fix the highlighted fields.", details: ["Enter a label", "Pick at least one scope"],
            issues: [APIIssue(path: [.key("label")]), APIIssue(path: [.key("scopes")])])
        #expect(fields.problems == .init(label: "Enter a label", scopes: "Pick at least one scope"))
        #expect(fields.message == "Please fix the highlighted fields.")
        let full = CoachTokenForm.refusal(message: nil, details: [], issues: [])
        #expect(full.problems.isEmpty && full.message == CoachTokenText.createFailed)
    }

    @Test func lostRevoke() throws {
        let tokens = try settingsView().tokens
        let active = try #require(tokens.first).id
        let revoked = try #require(tokens.last).id
        let lost = WriteFailure.uncertain(nil)
        #expect(CoachTokenText.revokeProblem(of: lost, id: revoked, tokens: tokens) == nil)
        #expect(CoachTokenText.revokeProblem(of: lost, id: active, tokens: tokens) == CoachTokenText.revokeFailed)
        #expect(CoachTokenText.revokeProblem(of: lost, id: active, tokens: nil) == CoachTokenText.revokeUnsure)
        #expect(
            CoachTokenText.revokeProblem(of: .notSent(nil), id: active, tokens: nil)
                == CoachTokenText.revokeUnsent)
    }

    @Test func sentences() {
        #expect(CoachTokenText.created("A") == "Token \"A\" created. Copy it now. It will not be shown again.")
        #expect(CoachTokenText.revokeQuestion("A") == "Revoke \"A\"? Anything using it stops working.")
        #expect(CoachTokenText.createUnsure("A", listWasRead: true).contains("labelled \"A\" may exist"))
    }
}

@Suite struct WeightPageTests {
    @Test func monthHasGaps() throws {
        let month = WeightMonth(try weight())
        #expect(month.chart.points.count == 30)
        #expect(month.chart.points.first?.date == (try day("2026-11-24")))
        #expect(month.chart.points.first?.value == nil)
        #expect(month.chart.points.last?.value == 77.3)
        #expect(month.chart.coverage.daysWithData == 22 && month.recent.count == 22)
        // The line breaks at a day without a weigh-in.
        #expect(month.chart.runs.count > 1)
        #expect(month.latest?.display == "77.3 kg" && month.latest?.longDate == "Wed, 23 Dec 2026")
        #expect(month.latest?.shortDate == "Wed 23 Dec")
        #expect(month.updated.hasPrefix("Updated weekly · last read Mon, Dec 21"))
    }

    @Test func windowEdgesDuplicatesAndPounds() throws {
        let month = WeightMonth(
            try weight { view in
                view["unit"] = "lb"
                view["entries"] = [
                    ["date": "2026-11-23", "kg": 90], ["date": "2026-11-24", "kg": 80],
                    ["date": "2026-12-23", "kg": 70], ["date": "2026-12-23", "kg": 77.3],
                    ["date": "2026-12-24", "kg": 90],
                ]
                view["lastSuccessAt"] = NSNull()
            })
        #expect(month.recent.map(\.display) == ["170.4 lb", "176.4 lb"])
        #expect(month.chart.points.first?.value == 176.4 && month.chart.points.last?.value == 170.4)
        #expect(month.chart.unit == "lb")
        #expect(month.updated == "Updated weekly · Not read yet")
    }

    @Test func noWeighIns() throws {
        let month = WeightMonth(try weight { $0["entries"] = [Any]() })
        #expect(month.latest == nil && !month.chart.hasData)
    }

    @Test func settingsRow() throws {
        let stored = try settingsView().weight
        #expect(WeightText.rowMeta(stored, unit: .kg) == "77.3 kg · 22 Dec 2026")
        #expect(WeightText.rowMeta(stored, unit: .lb) == "170.4 lb · 22 Dec 2026")
        for (state, text) in [("ok", "No weight yet"), ("unavailable", "Weight unavailable")] {
            let data = try edited("settings") { object in
                object["weight"] = ["state": state, "latest": NSNull()]
            }
            #expect(WeightText.rowMeta(try decodeSettings(data).weight, unit: .kg) == text)
        }
    }
}
