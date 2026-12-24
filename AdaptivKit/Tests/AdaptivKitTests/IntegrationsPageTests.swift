import Foundation
import Testing

@testable import AdaptivKit

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }
private let now = Instant("2026-12-23T15:00:00Z")!.date

private func page(at time: Date = now, _ change: (inout [String: Any]) -> Void = { _ in }) throws
    -> IntegrationsPage
{
    let data = try edited("integrations", change)
    return IntegrationsPage(try decoded(IntegrationsViewData.self, from: data), now: time)
}

@Suite struct IntegrationsPageTests {
    @Test func recordedPage() throws {
        let page = try page()
        #expect(page.garmin.status.text == "Status: OK" && page.garmin.status.tone == .good)
        #expect(page.garmin.action == nil && page.garmin.canSync && !page.garmin.retry)
        #expect(page.garmin.blockedReason == nil)
        #expect(
            page.garmin.lines.map(\.value) == [
                "Dec 23, 8:06 AM (America/New_York)", "Dec 23, 8:06 AM (America/New_York)",
                "Next full sync after 07:00 (America/New_York)",
            ])
        #expect(page.garmin.keyNote?.text == "Add the key's expiry date so Adaptiv can remind you before it expires.")
        #expect(page.garmin.keyNote?.isDanger == false)
        #expect(page.myNetDiary.status.text == "Status: OK")
        #expect(page.myNetDiary.note == IntegrationsText.myNetDiaryNotConfigured)
        #expect(page.myNetDiary.lines.map(\.label) == ["Last read", "Last attempt"])
        #expect(page.runs.map(\.status) == ["Succeeded", "Failed"])
        #expect(page.runs.map(\.tone) == [.good, .bad])
        #expect(page.runs.map(\.kind) == ["cron · Fast", "manual"])
        #expect(page.runs[0].counts == "No changes" && page.runs[0].error == nil)
        #expect(page.unavailable.first == "Training readiness: Not provided by the Garmin Personal API")
    }

    @Test(arguments: [
        ("ok", "OK", IntegrationsPage.Tone.good, "OK", IntegrationsPage.Tone.good),
        ("error", "Error", .bad, "Error", .bad),
        ("auth_error", "Key problem", .bad, "Sign-in problem", .bad),
        ("never_synced", "Never synced", .neutral, "Never read", .neutral),
        ("something_new", "Never synced", .neutral, "Never read", .neutral),
        ("", "Never synced", .neutral, "Never read", .neutral),
    ])
    func statuses(
        raw: String, garmin: String, garminTone: IntegrationsPage.Tone, diary: String,
        diaryTone: IntegrationsPage.Tone
    ) throws {
        let value: Any = raw.isEmpty ? NSNull() : raw
        let page = try page {
            edit(&$0, "garmin") { $0["status"] = value }
            edit(&$0, "mynetdiary") { $0["status"] = value }
        }
        #expect(page.garmin.status == IntegrationsPage.Status(label: garmin, tone: garminTone))
        #expect(page.myNetDiary.status == IntegrationsPage.Status(label: diary, tone: diaryTone))
    }

    @Test func lastErrorIsHiddenWhenItIsTheAction() throws {
        let same = try page {
            edit(&$0, "garmin") {
                $0["status"] = "error"
                $0["action"] = "Boom."
                $0["last_error"] = "Boom."
            }
        }
        #expect(same.garmin.action == "Boom." && same.garmin.lines.count == 3)
        let other = try page {
            edit(&$0, "garmin") {
                $0["status"] = "auth_error"
                $0["action"] = "Renew the key."
                $0["last_error"] = "401"
                $0["last_success_at"] = NSNull()
            }
        }
        #expect(other.garmin.lines.map(\.value)[1] == "Never")
        #expect(other.garmin.lines.last == IntegrationsPage.Line(label: "Last error", value: "401", isDanger: true))
    }

    @Test func blocked() throws {
        for (reason, text) in [
            ("not_configured", IntegrationsText.garminNotConfigured), ("not_owner", IntegrationsText.notOwner),
            ("frozen", "Sync is not available (frozen)."),
        ] {
            let page = try page {
                edit(&$0, "garmin") { edit(&$0, "sync") { $0["allowed"] = false; $0["reason"] = reason } }
            }
            #expect(!page.garmin.canSync && page.garmin.blockedReason == text)
            #expect(page.garmin.keyNote == nil)
        }
    }

    @Test func retryFollowsTheLastRun() throws {
        let page = try page { edit(&$0, "garmin") { edit(&$0, "sync") { $0["retry"] = true } } }
        #expect(page.garmin.retry)
        #expect(SyncMessages.trigger(retry: true) == .manualRetry)
        #expect(SyncMessages.trigger(retry: false) == .manual)
    }

    @Test func keyMessages() {
        func message(_ state: String, _ days: Int?, _ date: String? = "2026-12-30") -> String? {
            IntegrationsText.keyMessage(ServerValue(state), daysLeft: days, expiresOn: date.map(day))
        }
        let rotate = "Create a new key in Garmin Connect, update GARMIN_API_KEY, then set the new date here."
        #expect(message("soon", 0) == "Your Garmin API key expires today (Dec 30). \(rotate)")
        #expect(message("soon", 1) == "Your Garmin API key expires in 1 day (Dec 30). \(rotate)")
        #expect(message("soon", 7) == "Your Garmin API key expires in 7 days (Dec 30). \(rotate)")
        #expect(message("expired", -2) == "Your Garmin API key expired on Dec 30. \(rotate)")
        #expect(message("unknown", nil, nil)?.hasPrefix("Add the key's expiry date") == true)
        #expect(message("ok", 40) == nil)
        #expect(message("auth_error", 3) == nil)
        #expect(message("rotating", 3) == "Key status: rotating")
    }

    @Test func soonAndExpiredAreDanger() throws {
        for state in ["soon", "expired"] {
            let page = try page {
                edit(&$0, "garmin") {
                    $0["key_expires_on"] = "2026-12-24"
                    edit(&$0, "keyExpiry") { $0["state"] = state; $0["daysLeft"] = 1 }
                }
            }
            #expect(page.garmin.keyNote?.isDanger == true)
        }
    }

    @Test func timesInTwoTimezones() {
        let at = Instant("2026-12-22T02:05:00Z")
        #expect(IntegrationsText.time(at, timeZone: "America/New_York") == "Dec 21, 9:05 PM (America/New_York)")
        #expect(IntegrationsText.time(at, timeZone: "Europe/Berlin") == "Dec 22, 3:05 AM (Europe/Berlin)")
        #expect(IntegrationsText.time(at, timeZone: "Mars/Base") == "Dec 22, 2:05 AM (UTC)")
        #expect(IntegrationsText.time(nil, timeZone: "Europe/Berlin") == "Never")
    }

    @Test func backingOffEnds() throws {
        let until = "2026-12-23T16:00:00+00:00"
        let change: (inout [String: Any]) -> Void = { edit(&$0, "garmin") { $0["backoff_until"] = until } }
        let before = try page(change)
        #expect(before.garmin.lines[2].value == "Backing off until Dec 23, 11:00 AM (America/New_York)")
        // The web app keeps the button while the schedule backs off.
        #expect(before.garmin.canSync)
        for late in ["2026-12-23T16:00:00Z", "2026-12-23T17:00:00Z"] {
            let after = try page(at: Instant(late)!.date, change)
            #expect(after.garmin.lines[2].value == "Next full sync after 07:00 (America/New_York)")
        }
    }

    @Test func counts() {
        func area(_ label: String, read: Int, inserted: Int = 0, updated: Int = 0, unchanged: Int = 0,
            empty: Int = 0, rejected: Int = 0
        ) -> [String: Any] {
            [
                "label": label, "read": read, "inserted": inserted, "updated": updated, "unchanged": unchanged,
                "empty": empty, "rejected": rejected,
            ]
        }
        let areas = [
            area("Activities", read: 3, inserted: 1, unchanged: 2),
            area("Sleep", read: 0),
            area("HRV", read: 6, inserted: 1, updated: 2, unchanged: 1, empty: 1, rejected: 1),
        ]
        let decodedAreas = try? JSONDecoder().decode(
            [IntegrationsViewData.Run.AreaCounts].self, from: JSONSerialization.data(withJSONObject: areas))
        #expect(
            IntegrationsText.counts(decodedAreas ?? [])
                == "Activities: Read 3 · new 1 · unchanged 2 | "
                + "HRV: Read 6 · new 1 · updated 2 · unchanged 1 · no data 1 · rejected 1")
        #expect(IntegrationsText.counts([]) == "No changes")
    }

    @Test func unknownRunValuesShowAsSent() throws {
        let page = try page {
            editFirst(&$0, "runs") {
                $0["status"] = "queued"
                $0["trigger"] = "webhook"
                $0["tier"] = "yearly"
                $0["error"] = "Rate limited"
            }
        }
        #expect(page.runs[0].status == "Queued" && page.runs[0].tone == .neutral)
        #expect(page.runs[0].kind == "webhook")
        #expect(page.runs[0].error == "Rate limited")
    }
}

@Suite struct IntegrationsActionTests {
    @Test func syncOutcomes() throws {
        let result = try decoded(
            SyncNowResult.self,
            from: Data(
                #"{"activities":"failed","wellness":"skipped","files":"partial","summary":"Activities failed."}"#.utf8))
        #expect(SyncMessages.success(result) == IntegrationsMessage("Activities failed.", isError: false))
        let cases: [(WriteFailure, String)] = [
            (.refused(message: "Bad trigger.", details: [], issues: []), "Bad trigger."),
            (.refused(message: nil, details: [], issues: []), "Sync failed unexpectedly. Try again."),
            (.conflict(message: "A sync is already running.", archivedExerciseId: nil), "A sync is already running."),
            (.conflict(message: nil, archivedExerciseId: nil), "Sync failed unexpectedly. Try again."),
            (.notSent(nil), SyncMessages.notStarted),
            (.uncertain(nil), SyncMessages.unsure),
            (.signedOut, "Sign in again."),
            (.gone, "This no longer exists. It may have been deleted."),
        ]
        for (failure, text) in cases {
            #expect(SyncMessages.failure(failure) == IntegrationsMessage(text, isError: true))
        }
    }

    @Test func keyDateOutcomes() {
        #expect(KeyDateMessages.saved.text == "Saved.")
        let refused = WriteFailure.refused(message: "The expiry date can't be in the past.", details: [], issues: [])
        #expect(KeyDateMessages.failure(refused).text == "The expiry date can't be in the past.")
        #expect(KeyDateMessages.failure(.conflict(message: "Run a first sync.", archivedExerciseId: nil)).text
            == "Run a first sync.")
        #expect(
            KeyDateMessages.failure(.notSent(nil)).text
                == "The key expiry was not saved because the server could not be reached. "
                + "Check your connection and try again.")
    }

    @Test func lostKeyAnswerIsDecidedByTheStoredDate() {
        let wanted = day("2027-03-01")
        #expect(KeyDateMessages.lost(wanted: wanted, read: .some(wanted)) == KeyDateMessages.saved)
        // A cleared date that reads as none was saved.
        #expect(KeyDateMessages.lost(wanted: nil, read: .some(nil)) == KeyDateMessages.saved)
        #expect(KeyDateMessages.lost(wanted: wanted, read: .some(nil)).isError)
        #expect(KeyDateMessages.lost(wanted: nil, read: .some(wanted)).text == KeyDateMessages.failedText)
        #expect(KeyDateMessages.lost(wanted: wanted, read: .none).text == KeyDateMessages.unsureText)
    }

    @Test func draftFollowsTheStoredDateUntilChanged() {
        let today = day("2026-12-23")
        var draft = KeyDateDraft()
        draft.receive(day("2026-11-01"))
        // A past date is shown as it is, and the picker reaches back to it.
        #expect(draft.value == day("2026-11-01") && !draft.isDirty)
        #expect(draft.earliest(today: today) == day("2026-11-01"))
        draft.set(day("2027-01-05"))
        #expect(draft.earliest(today: today) == today)
        draft.receive(day("2026-12-31"))
        #expect(draft.value == day("2027-01-05") && draft.isDirty)
        draft.receive(day("2027-01-05"))
        #expect(!draft.isDirty)
        draft.set(nil)
        #expect(draft.isDirty && draft.earliest(today: today) == today)
    }
}

@Suite struct IntegrationsBriefTests {
    @Test func momentInAFewWords() throws {
        // Wed 23 Dec 2026, 13:00 UTC.
        let now = Date(timeIntervalSince1970: 1_798_030_800)
        func brief(_ secondsAgo: Double) -> String {
            IntegrationsText.brief(Instant(now.addingTimeInterval(-secondsAgo)), timeZone: "UTC", now: now)
        }
        #expect(brief(3600) == "12:00 PM")
        #expect(brief(3 * 86_400) == "Sun")
        #expect(brief(10 * 86_400) == "Dec 13")
    }
}
