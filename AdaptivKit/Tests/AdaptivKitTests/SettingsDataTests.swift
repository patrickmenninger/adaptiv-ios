import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Settings, weight, integrations, export and the week summary: the recorded answers, and their calls.

private let base = "https://project.example.test/functions/v1/api/v1/"
private let upper = "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE"
private let lower = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
private let id = UUID(uuidString: upper)!
private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

@Suite struct SettingsFixtureTests {
    @Test func weight() throws {
        let view = try decodeFixture(WeightViewData.self, "weight")
        #expect(view.unit == .kg && view.timezone == "America/New_York")
        #expect(view.from == day("2026-11-24") && view.to == view.today)
        #expect(view.entries.count == 22)
        #expect(view.latest == view.entries.first)
        #expect(view.latest?.kg == 77.3)
        #expect(view.lastSuccessAt == Instant("2026-12-21T13:20:36.904003+00:00"))
    }

    @Test func noWeight() throws {
        let data = try edited("weight") {
            $0["entries"] = [Any]()
            $0["latest"] = NSNull()
            $0["lastSuccessAt"] = NSNull()
        }
        let view = try decoded(WeightViewData.self, from: data)
        #expect(view.entries.isEmpty && view.latest == nil && view.lastSuccessAt == nil)
    }

    @Test func unknownUnitFails() throws {
        let data = try edited("weight") { $0["unit"] = "stone" }
        #expect(throws: DecodingError.self) { try decoded(WeightViewData.self, from: data) }
    }

    @Test func integrations() throws {
        let view = try decodeFixture(IntegrationsViewData.self, "integrations")
        #expect(view.today == day("2026-12-23"))
        #expect(view.garmin.status == .known(.ok))
        #expect(view.garmin.lastSuccessAt == Instant("2026-12-23T13:06:35.58981+00:00"))
        #expect(view.garmin.dailySyncHour == 7)
        #expect(view.garmin.sync.allowed && view.garmin.sync.reason == nil && !view.garmin.sync.retry)
        #expect(view.garmin.keyExpiresOn == nil)
        #expect(view.garmin.keyExpiry.state == .known(.unknown) && view.garmin.keyExpiry.daysLeft == nil)
        #expect(!view.mynetdiary.configured && view.mynetdiary.connected)
        #expect(view.runs.count == 2)
        #expect(view.runs[0].trigger == .known(.cron) && view.runs[0].tier == .known(.fast))
        #expect(view.runs[1].tier == nil && view.runs[1].status == .known(.failed))
        #expect(view.runs[0].areas.count == 5 && view.runs[0].areas[0].label == "Activities")
        #expect(view.metrics.available.count == 7 && view.metrics.unavailable.count == 3)
    }

    @Test func neverSynced() throws {
        let data = try edited("integrations") { object in
            edit(&object, "garmin") {
                for key in ["status", "last_attempt_at", "last_success_at"] { $0[key] = NSNull() }
            }
            edit(&object, "mynetdiary") {
                $0["status"] = "never_synced"
                $0["last_attempt_at"] = NSNull()
                $0["last_success_at"] = NSNull()
            }
            editFirst(&object, "runs") { $0["finished_at"] = NSNull() }
        }
        let view = try decoded(IntegrationsViewData.self, from: data)
        #expect(view.garmin.status == nil && view.garmin.lastAttemptAt == nil)
        #expect(view.garmin.lastSuccessAt == nil)
        #expect(view.mynetdiary.status == .known(.neverSynced) && view.mynetdiary.lastSuccessAt == nil)
        #expect(view.runs[0].finishedAt == nil)
    }

    @Test func unknownValuesKeepTheirText() throws {
        let data = try edited("integrations") { object in
            edit(&object, "garmin") {
                $0["status"] = "paused"
                edit(&$0, "sync") { $0["reason"] = "holiday" }
                edit(&$0, "keyExpiry") { $0["state"] = "later" }
            }
            editFirst(&object, "runs") {
                $0["trigger"] = "webhook"
                $0["tier"] = "weekly"
                $0["status"] = "queued"
            }
        }
        let view = try decoded(IntegrationsViewData.self, from: data)
        #expect(view.garmin.status == .unknown("paused"))
        #expect(view.garmin.sync.reason == .unknown("holiday"))
        #expect(view.garmin.keyExpiry.state == .unknown("later"))
        #expect(view.runs[0].trigger == .unknown("webhook"))
        #expect(view.runs[0].tier == .unknown("weekly") && view.runs[0].status == .unknown("queued"))
    }

    @Test func export() throws {
        let view = try decodeFixture(ExportViewData.self, "export")
        #expect(view.datasets.count == 11)
        #expect(view.datasets.first?.key == "goals" && view.datasets.first?.title == "Goals")
        #expect(view.datasets.allSatisfy { CSVFile.isDatasetKey($0.key) })
    }

    @Test func weekSummary() throws {
        let view = try decodeFixture(WeekSummaryViewData.self, "week-summary")
        #expect(view.weekStart == day("2026-12-21") && view.weekEnd == day("2026-12-27"))
        #expect(view.plannedS == 46500 && view.completedS == 12600 && view.leftS == 32700)
        #expect(view.percent == 27 && view.untimedPlans == 0)
        #expect(view.sports.map(\.sport.value) == [.run, .lift, .swim, .bike, .other])
    }

    @Test func weekSummaryEdges() throws {
        let data = try edited("week-summary") {
            $0["plannedS"] = 0
            $0["completedS"] = 1234.567
            $0["percent"] = NSNull()
            editFirst(&$0, "sports") {
                $0["sport"] = "row"
                $0["completedS"] = 0.25
            }
        }
        let view = try decoded(WeekSummaryViewData.self, from: data)
        #expect(view.percent == nil && view.completedS == 1234.567)
        #expect(view.sports[0].sport == .unknown("row") && view.sports[0].completedS == 0.25)

        let again = try decoded(WeekSummaryViewData.self, from: JSONEncoder().encode(view))
        #expect(again == view)
    }

    @Test func weekSummaryRoundTrip() throws {
        let view = try decodeFixture(WeekSummaryViewData.self, "week-summary")
        #expect(try decoded(WeekSummaryViewData.self, from: JSONEncoder().encode(view)) == view)
    }
}

@Suite struct SettingsReadTests {
    @Test func paths() async throws {
        let h = Harness { request in
            let path = request.url?.path ?? ""
            let name =
                path.hasSuffix("weight")
                ? "weight"
                : path.hasSuffix("integrations")
                    ? "integrations" : path.hasSuffix("week-summary") ? "week-summary" : "export"
            return HTTPResponse(status: 200, data: try fixture(name))
        }
        _ = try await h.api.weight()
        _ = try await h.api.integrations()
        _ = try await h.api.exportDatasets()
        _ = try await h.api.weekSummary()
        let urls = await h.transport.requests.compactMap { $0.url?.absoluteString }
        #expect(
            urls == [
                base + "views/settings/weight", base + "views/integrations", base + "views/export",
                base + "views/week-summary",
            ])
    }
}

@Suite struct ExportCSVTests {
    /// CRLF, a non-ASCII name and two bytes that are not UTF-8.
    private static let bytes = Data("id,name\r\n1,Zoë\r\n".utf8) + Data([0xFF, 0xFE, 0x0D, 0x0A])

    private static func csv(_ disposition: String?) -> HTTPResponse {
        var headers = ["Content-Type": "text/csv; charset=utf-8"]
        headers["content-disposition"] = disposition
        return HTTPResponse(status: 200, data: bytes, headers: headers)
    }

    @Test func bytesAreUnchanged() async throws {
        let h = Harness { _ in Self.csv(#"attachment; filename="adaptiv-goals-2026-12-23.csv""#) }
        let file = try await h.api.exportCSV("goals")
        #expect(file.data == Self.bytes)
        #expect(file.name == "adaptiv-goals-2026-12-23.csv")
        let request = try #require(await h.transport.requests.first)
        #expect(request.url?.absoluteString == base + "export/goals")
        #expect((request.httpMethod ?? "GET") == "GET")
        #expect(request.timeoutInterval == URLSessionTransport.longTimeout)
    }

    @Test(arguments: [
        #"attachment; filename="../x.csv""#,
        #"attachment; filename="..\x.csv""#,
        #"attachment; filename="/etc/x.csv""#,
        #"attachment; filename="a"b.csv""#,
        #"attachment; filename="a;b.csv""#,
        #"attachment; filename="x.csv"#,
        #"attachment; filename="x.sh""#,
        #"attachment; filename=".csv""#,
        #"attachment; filename="..csv""#,
        #"attachment; filename="a b.csv""#,
        #"attachment; filename="é.csv""#,
        #"attachment; filename="""#,
        #"attachment; filename*=UTF-8''x.csv"#,
        "attachment",
    ])
    func hostileNamesFallBack(disposition: String) async throws {
        let h = Harness { _ in Self.csv(disposition) }
        let file = try await h.api.exportCSV("session_sets")
        #expect(file.name == "adaptiv-session_sets.csv")
    }

    @Test func missingHeaderAndUnquotedName() async throws {
        let h = Harness { _ in Self.csv(nil) }
        let unnamed = try await h.api.exportCSV("goals")
        #expect(unnamed.name == "adaptiv-goals.csv")
        await h.transport.setHandler { _ in Self.csv("attachment; filename=plain_1.csv") }
        let named = try await h.api.exportCSV("goals")
        #expect(named.name == "plain_1.csv")
    }

    @Test(arguments: ["", "../goals", "a/b", "a?b", "a.b", "a-b", "a b", "é", "%2e"])
    func badKeyIsNotSent(key: String) async throws {
        let h = Harness { _ in Self.csv(nil) }
        await #expect(throws: APIError.notFound) { try await h.api.exportCSV(key) }
        #expect(await h.transport.requests.isEmpty)
    }

    @Test func refreshesAfter401() async throws {
        let h = Harness { request in
            if request.isRefresh { return tokenReply(2) }
            return request.bearer == "Bearer access-1" ? reply(401) : Self.csv(nil)
        }
        let file = try await h.api.exportCSV("goals")
        #expect(file.data == Self.bytes)
        #expect(await h.transport.refreshCount == 1)
        let sent = await h.transport.apiRequests
        #expect(sent.map(\.bearer) == ["Bearer access-1", "Bearer access-2"])
        #expect(sent.allSatisfy { $0.timeoutInterval == URLSessionTransport.longTimeout })
    }

    @Test(arguments: [(404, APIError.notFound), (500, APIError.server(status: 500))])
    func errorStatusThrows(status: Int, expected: APIError) async throws {
        let h = Harness { _ in reply(status, "not csv") }
        await #expect(throws: expected) { try await h.api.exportCSV("goals") }
        #expect(await h.transport.requests.count == 1)
    }
}

/// Both sides as parsed JSON, so that the key sets and every `null` must match exactly.
private func expectJSON(_ data: Data?, _ expected: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let actual = try #require(data, sourceLocation: sourceLocation)
    let a = try #require(try JSONSerialization.jsonObject(with: actual) as? NSDictionary)
    let b = try #require(try JSONSerialization.jsonObject(with: Data(expected.utf8)) as? NSDictionary)
    #expect(a == b, "\(String(decoding: actual, as: UTF8.self))", sourceLocation: sourceLocation)
}

private let createdToken =
    #"{"id":"\#(lower)","token":"made-up-token-value","label":"Desk","scopes":["review:read"]}"#

@Suite struct SettingsWriteTests {
    /// Sends one write and checks its path, body and timeout.
    private func expectWrite(
        _ path: String, _ body: String, answer: String, long: Bool = false,
        sourceLocation: SourceLocation = #_sourceLocation, _ call: (APIClient) async throws -> Void
    ) async throws {
        let h = Harness { _ in reply(200, answer) }
        try await call(h.api)
        let requests = await h.transport.requests
        #expect(requests.count == 1, sourceLocation: sourceLocation)
        let request = try #require(requests.first, sourceLocation: sourceLocation)
        #expect(request.httpMethod == "POST", sourceLocation: sourceLocation)
        #expect(request.url?.absoluteString == base + path, sourceLocation: sourceLocation)
        #expect(
            (request.timeoutInterval >= URLSessionTransport.longTimeout) == long, sourceLocation: sourceLocation)
        try expectJSON(request.httpBody, body, sourceLocation: sourceLocation)
    }

    /// The stamp goes back exactly as it came, with all its digits.
    @Test func updateSettingsWithNulls() async throws {
        let profile = try decodeFixture(SettingsViewData.self, "settings").profile
        let stamp = "2026-12-22T16:22:44.446206+00:00"
        #expect(profile.updatedAt == stamp)
        try await expectWrite(
            "settings/update",
            #"""
            {"display_name":null,"timezone":"America/New_York","weight_unit":"kg","distance_unit":"km",
            "pace_unit":"km","week_start":1,"max_hr_bpm":null,"ftp_w":null,"css_s_per_100m":null,
            "run_threshold_pace_s_per_km":null,"expected_updated_at":"\#(stamp)"}
            """#,
            answer: #"{"updated_at":"2026-12-23T08:00:00.000001+00:00"}"#
        ) {
            let saved = try await $0.updateSettings(
                SettingsBody(
                    displayName: nil, timezone: profile.timezone, weightUnit: profile.weightUnit,
                    distanceUnit: profile.distanceUnit, paceUnit: profile.paceUnit, weekStart: profile.weekStart,
                    maxHrBpm: nil, ftpW: nil, cssSPer100m: nil, runThresholdPaceSPerKm: nil,
                    expectedUpdatedAt: profile.updatedAt))
            #expect(saved.updatedAt == "2026-12-23T08:00:00.000001+00:00")
        }
    }

    @Test func updateSettingsWithValues() async throws {
        try await expectWrite(
            "settings/update",
            #"""
            {"display_name":"Alex","timezone":"Europe/Paris","weight_unit":"lb","distance_unit":"mi",
            "pace_unit":"mi","week_start":0,"max_hr_bpm":190,"ftp_w":250,"css_s_per_100m":95.5,
            "run_threshold_pace_s_per_km":270.5,"expected_updated_at":"2026-01-01T00:00:00Z"}
            """#,
            answer: #"{"updated_at":"x"}"#
        ) {
            _ = try await $0.updateSettings(
                SettingsBody(
                    displayName: "Alex", timezone: "Europe/Paris", weightUnit: .lb, distanceUnit: .mi,
                    paceUnit: .mi, weekStart: .sunday, maxHrBpm: 190, ftpW: 250, cssSPer100m: 95.5,
                    runThresholdPaceSPerKm: 270.5, expectedUpdatedAt: "2026-01-01T00:00:00Z"))
        }
    }

    @Test func coachSwitches() async throws {
        let on = #"{"enabled":true}"#
        let off = #"{"enabled":false}"#
        try await expectWrite("settings/coach-auto-apply", on, answer: on) {
            let answer = try await $0.setCoachAutoApply(true)
            #expect(answer.enabled)
        }
        try await expectWrite("settings/coach-weekly-review", off, answer: off) {
            let answer = try await $0.setCoachWeeklyReview(false)
            #expect(!answer.enabled)
        }
        try await expectWrite("settings/coach-nutrition", on, answer: on) {
            _ = try await $0.setCoachNutrition(true)
        }
    }

    @Test func coachTokens() async throws {
        try await expectWrite(
            "coach-tokens/create", #"{"label":"Desk","scopes":["plans:requests","review:read"]}"#,
            answer: createdToken
        ) {
            let created = try await $0.createCoachToken(
                CoachTokenBody(label: "Desk", scopes: [.plansRequests, .reviewRead]))
            #expect(created.token == "made-up-token-value" && created.id == id)
            #expect(created.scopes == [.known(.reviewRead)])
        }
        try await expectWrite("coach-tokens/\(lower)/revoke", "{}", answer: #"{"id":"\#(lower)"}"#) {
            _ = try await $0.revokeCoachToken(id)
        }
    }

    @Test func keyExpiry() async throws {
        let date = #"{"key_expires_on":"2027-03-01"}"#
        try await expectWrite("integrations/garmin/key-expiry", date, answer: date) {
            let answer = try await $0.setGarminKeyExpiry(day("2027-03-01"))
            #expect(answer.keyExpiresOn == day("2027-03-01"))
        }
        let cleared = #"{"key_expires_on":null}"#
        try await expectWrite("integrations/garmin/key-expiry", cleared, answer: cleared) {
            let answer = try await $0.setGarminKeyExpiry(nil)
            #expect(answer.keyExpiresOn == nil)
        }
    }

    @Test(arguments: [
        (GarminSyncBody.Trigger.manual, "manual"), (.manualRetry, "manual_retry"),
    ])
    func sync(trigger: GarminSyncBody.Trigger, wire: String) async throws {
        try await expectWrite(
            "integrations/garmin/sync", #"{"trigger":"\#(wire)"}"#,
            answer: #"{"activities":"succeeded","wellness":"skipped","files":"later","summary":"Done."}"#,
            long: true
        ) {
            let result = try await $0.syncGarmin(trigger)
            #expect(result.activities == .known(.succeeded) && result.wellness == .known(.skipped))
            #expect(result.files == .unknown("later") && result.summary == "Done.")
        }
    }

    @Test(arguments: [URLError.Code.networkConnectionLost, .timedOut])
    func lostSyncAnswerIsNotResent(code: URLError.Code) async throws {
        let h = Harness { _ in throw URLError(code) }
        await #expect(throws: WriteFailure.uncertain(.network(code: code.rawValue))) {
            try await h.api.syncGarmin(.manual)
        }
        #expect(await h.transport.requests.count == 1)
    }
}

@Suite struct CoachTokenRedactionTests {
    @Test func tokenIsNotDescribed() throws {
        let created = try decoded(CoachTokenCreated.self, from: Data(createdToken.utf8))
        var dumped = ""
        dump(created, to: &dumped)
        var wrapped = ""
        dump([Optional(created)], to: &wrapped)
        let texts = [
            String(describing: created), String(reflecting: created), "\(created)",
            "\(Optional(created) as Any)", "\([created])", dumped, wrapped,
        ]
        for text in texts {
            #expect(!text.contains("made-up-token-value"), "\(text)")
        }
        #expect(Mirror(reflecting: created).children.allSatisfy { $0.label != "token" })
        #expect(!((created as Any) is any Encodable))
    }
}

@Suite struct LongRequestTests {
    @Test func onlyLongRequestsGetTheLongSession() throws {
        let url = try #require(URL(string: "https://api.example.test/x"))
        let transport = URLSessionTransport()
        let usual = transport.session(for: URLRequest(url: url))
        #expect(usual.configuration.timeoutIntervalForRequest == 30)
        #expect(usual.configuration.timeoutIntervalForResource == 60)

        var slow = URLRequest(url: url)
        slow.timeoutInterval = URLSessionTransport.longTimeout
        let long = transport.session(for: slow)
        #expect(long.configuration.timeoutIntervalForRequest == 180)
        #expect(long.configuration.timeoutIntervalForResource >= 180)
    }
}
