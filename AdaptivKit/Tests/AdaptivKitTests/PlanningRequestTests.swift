import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private let base = "https://project.example.test/functions/v1/api/v1/"
private let upper = "AAAAAAAA-BBBB-4CCC-8DDD-EEEEEEEEEEEE"
private let lower = "aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee"
private let other = "11111111-2222-4333-8444-555555555555"

private func uuid(_ text: String) -> UUID { UUID(uuidString: text)! }
private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }

/// Both sides as parsed JSON, so that the key sets and every `null` must match exactly.
private func expectJSON(_ data: Data?, _ expected: String, sourceLocation: SourceLocation = #_sourceLocation) throws {
    let actual = try #require(data, sourceLocation: sourceLocation)
    let a = try #require(try JSONSerialization.jsonObject(with: actual) as? NSDictionary)
    let b = try #require(try JSONSerialization.jsonObject(with: Data(expected.utf8)) as? NSDictionary)
    #expect(a == b, "\(String(decoding: actual, as: UTF8.self))", sourceLocation: sourceLocation)
}

private let strength = WorkoutDraft(
    title: "Push",
    content: .strength([
        InputExercise(
            id: uuid(upper), exerciseId: uuid(other), restS: 90,
            sets: [InputSet(targetReps: 6, targetRepsMax: 8, targetWeightKg: 67.5)])
    ]))

private let strengthJSON = """
    "kind":"strength","title":"Push","instructions":null,"planned_duration_s":null,
    "exercises":[{"id":"\(lower)","exercise_id":"\(other)","rest_s":90,"instructions":null,
    "sets":[{"target_reps":6,"target_reps_max":8,"target_weight_kg":67.5,"target_rpe":null}]}]
    """

private let cardio = WorkoutDraft(
    title: "Intervals", instructions: "Go", plannedDurationS: 1800,
    content: .cardio(
        sport: .known(.run),
        steps: [
            InputStep(
                stepType: .known(.warmup), distanceM: 2000,
                targets: [CardioTarget(metric: .known(.hrZone), low: 1, high: 2)], notes: "Easy"),
            InputStep(
                id: uuid(upper), stepType: .known(.repeat), repeatCount: 6,
                children: [InputStep(stepType: .known(.active), durationS: 90)]),
        ]))

private let cardioJSON = """
    "kind":"cardio","title":"Intervals","sport":"run","instructions":"Go","planned_duration_s":1800,
    "steps":[
    {"step_type":"warmup","duration_s":null,"distance_m":2000,"exercise_id":null,"notes":"Easy",
     "targets":[{"metric":"hr_zone","low":1,"high":2}]},
    {"id":"\(lower)","step_type":"repeat","repeat_count":6,"targets":[],"notes":null,
     "children":[{"step_type":"active","duration_s":90,"distance_m":null,"exercise_id":null,"notes":null,"targets":[]}]}
    ]
    """

@Suite struct WriteEncodingTests {
    /// Sends one write and returns the request.
    private func sent(
        _ answer: String = #"{"id":"11111111-2222-4333-8444-555555555555"}"#,
        _ call: (APIClient) async throws -> Void
    ) async throws -> URLRequest {
        let h = Harness { _ in reply(200, answer) }
        try await call(h.api)
        let requests = await h.transport.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.value(forHTTPHeaderField: "Content-Type") == "application/json")
        return request
    }

    @Test func create() async throws {
        let answer = #"{"ids":["\#(other)"],"dates":["2026-12-24"]}"#
        let request = try await sent(answer) {
            let result = try await $0.createWorkout(
                CreateWorkoutBody(
                    workout: ScheduledWorkout(
                        workout: strength, scheduledDate: day("2026-12-24"),
                        scheduledTime: InputTime("06:30:00"), goalId: uuid(upper)),
                    dates: [day("2026-12-24"), day("2026-12-25")]))
            #expect(result.ids == [uuid(other)])
            #expect(result.dates == [day("2026-12-24")])
        }
        #expect(request.url?.absoluteString == base + "workouts/create")
        try expectJSON(
            request.httpBody,
            """
            {"dates":["2026-12-24","2026-12-25"],"workout":{\(strengthJSON),
            "scheduled_date":"2026-12-24","scheduled_time":"06:30","goal_id":"\(lower)","phase_id":null}}
            """)
    }

    @Test func createOnOneDayLeavesDatesOut() async throws {
        let request = try await sent(#"{"ids":[],"dates":[]}"#) {
            _ = try await $0.createWorkout(
                CreateWorkoutBody(workout: ScheduledWorkout(workout: cardio, scheduledDate: day("2026-12-24"))))
        }
        try expectJSON(
            request.httpBody,
            """
            {"workout":{\(cardioJSON),
            "scheduled_date":"2026-12-24","scheduled_time":null,"goal_id":null,"phase_id":null}}
            """)
    }

    @Test func startAdhoc() async throws {
        let answer = #"{"session_id":"\#(upper)","planned_workout_id":"\#(other)"}"#
        let workout = ScheduledWorkout(workout: strength, scheduledDate: day("2026-12-22"))
        let replacing = try await sent(answer) {
            let result = try await $0.startAdhoc(StartAdhocBody(workout: workout, replaces: uuid(upper)))
            #expect(result.sessionId == uuid(upper))
            #expect(result.plannedWorkoutId == uuid(other))
        }
        #expect(replacing.url?.absoluteString == base + "workouts/start-adhoc")
        let day = #""scheduled_date":"2026-12-22","scheduled_time":null,"goal_id":null,"phase_id":null"#
        try expectJSON(replacing.httpBody, #"{"replaces":"\#(lower)","workout":{\#(strengthJSON),\#(day)}}"#)

        let plain = try await sent(answer) { _ = try await $0.startAdhoc(StartAdhocBody(workout: workout)) }
        try expectJSON(plain.httpBody, #"{"workout":{\#(strengthJSON),\#(day)}}"#)
    }

    @Test func revise() async throws {
        let request = try await sent(#"{"id":"\#(upper)","revision":4}"#) {
            let result = try await $0.reviseWorkout(
                uuid(upper),
                ReviseBody(
                    expectedRevision: 3,
                    workout: ScheduledWorkout(workout: strength, scheduledDate: day("2026-12-24"))))
            #expect(result.revision == 4)
        }
        #expect(request.url?.absoluteString == base + "workouts/\(lower)/revise")
        try expectJSON(
            request.httpBody,
            """
            {"expected_revision":3,"workout":{\(strengthJSON),
            "scheduled_date":"2026-12-24","scheduled_time":null,"goal_id":null,"phase_id":null}}
            """)
    }

    @Test func rescheduleAndDelete() async throws {
        let moved = try await sent(#"{"id":"\#(upper)","revision":2}"#) {
            _ = try await $0.rescheduleWorkout(
                uuid(upper), RescheduleBody(expectedRevision: 1, date: day("2027-01-02"), reason: "Travel"))
        }
        #expect(moved.url?.absoluteString == base + "workouts/\(lower)/reschedule")
        try expectJSON(moved.httpBody, #"{"expected_revision":1,"date":"2027-01-02","reason":"Travel"}"#)

        let deleted = try await sent { _ = try await $0.deleteWorkout(uuid(upper), DeleteBody(expectedRevision: 2)) }
        #expect(deleted.url?.absoluteString == base + "workouts/\(lower)/delete")
        try expectJSON(deleted.httpBody, #"{"expected_revision":2}"#)
    }

    @Test func skipAndUnskip() async throws {
        let answer = #"{"id":"\#(upper)","status":"skipped"}"#
        let skipped = try await sent(answer) {
            let result = try await $0.skipWorkout(uuid(upper), SkipBody(reason: "Sick"))
            #expect(result.status == .known(.skipped))
        }
        #expect(skipped.url?.absoluteString == base + "workouts/\(lower)/skip")
        try expectJSON(skipped.httpBody, #"{"reason":"Sick"}"#)

        let unskipped = try await sent(answer) { _ = try await $0.unskipWorkout(uuid(upper)) }
        #expect(unskipped.url?.absoluteString == base + "workouts/\(lower)/unskip")
        try expectJSON(unskipped.httpBody, "{}")
    }

    @Test func sessions() async throws {
        let started = try await sent(#"{"session_id":"\#(other)"}"#) {
            let result = try await $0.startSession(plannedWorkoutId: uuid(upper))
            #expect(result.sessionId == uuid(other))
        }
        #expect(started.url?.absoluteString == base + "sessions/start")
        try expectJSON(started.httpBody, #"{"planned_workout_id":"\#(lower)"}"#)

        let discarded = try await sent { _ = try await $0.discardSession(uuid(upper)) }
        #expect(discarded.url?.absoluteString == base + "sessions/\(lower)/discard")
        try expectJSON(discarded.httpBody, "{}")
    }

    @Test func templates() async throws {
        let created = try await sent { _ = try await $0.createTemplate(TemplateBody(workout: cardio)) }
        #expect(created.url?.absoluteString == base + "templates/create")
        try expectJSON(created.httpBody, "{\"workout\":{\(cardioJSON)}}")

        let updated = try await sent {
            _ = try await $0.updateTemplate(uuid(upper), TemplateBody(workout: strength))
        }
        #expect(updated.url?.absoluteString == base + "templates/\(lower)/update")
        try expectJSON(updated.httpBody, "{\"workout\":{\(strengthJSON)}}")

        let archived = try await sent { _ = try await $0.archiveTemplate(uuid(upper)) }
        #expect(archived.url?.absoluteString == base + "templates/\(lower)/archive")
        try expectJSON(archived.httpBody, "{}")

        let restored = try await sent { _ = try await $0.restoreTemplate(uuid(upper)) }
        #expect(restored.url?.absoluteString == base + "templates/\(lower)/restore")
        try expectJSON(restored.httpBody, "{}")

        let answer = #"{"session_id":"\#(upper)","planned_workout_id":"\#(other)"}"#
        let started = try await sent(answer) { _ = try await $0.startTemplate(uuid(upper)) }
        #expect(started.url?.absoluteString == base + "templates/\(lower)/start")
        try expectJSON(started.httpBody, "{}")
    }

    @Test func assign() async throws {
        let answer = #"{"ids":["\#(other)"],"dates":["2026-12-24"],"replaced":1}"#
        let full = try await sent(answer) {
            let result = try await $0.assignTemplate(
                uuid(upper),
                AssignBody(
                    dates: [day("2026-12-24")], time: InputTime("18:00"), goalId: uuid(upper),
                    replaceIds: [uuid(upper)]))
            #expect(result.replaced == 1)
        }
        #expect(full.url?.absoluteString == base + "templates/\(lower)/assign")
        try expectJSON(
            full.httpBody,
            #"{"dates":["2026-12-24"],"time":"18:00","goal_id":"\#(lower)","replace_ids":["\#(lower)"]}"#)

        let plain = try await sent(answer) {
            _ = try await $0.assignTemplate(uuid(upper), AssignBody(dates: [day("2026-12-24")]))
        }
        try expectJSON(plain.httpBody, #"{"dates":["2026-12-24"]}"#)
    }

    @Test func addFromCatalog() async throws {
        let answer = """
            {"rows":[{"id":"\(other)","name":"Ab Roller","category":"core","equipment":null,"default_rest_s":null,
            "primary_muscles":["abdominals"],"secondary_muscles":null,"catalog_id":"\(lower)"}]}
            """
        let request = try await sent(answer) {
            let result = try await $0.addFromCatalog(AddFromCatalogBody(catalogIds: [uuid(upper)]))
            #expect(result.rows.map(\.name) == ["Ab Roller"])
            #expect(result.rows[0].archivedAt == nil)
        }
        #expect(request.url?.absoluteString == base + "exercises/add-from-catalog")
        try expectJSON(request.httpBody, #"{"catalog_ids":["\#(lower)"]}"#)
    }

    @Test func activities() async throws {
        let completed = try await sent(#"{"id":"\#(upper)"}"#) {
            let result = try await $0.completeFromActivity(uuid(upper), plannedWorkoutId: uuid(upper))
            #expect(result.sessionId == nil)
        }
        #expect(completed.url?.absoluteString == base + "activities/\(lower)/complete")
        try expectJSON(completed.httpBody, #"{"planned_workout_id":"\#(lower)"}"#)

        let added = #"{"id":"\#(upper)","planned_workout_id":"\#(other)","session_id":"\#(other)"}"#
        let add = try await sent(added) {
            let result = try await $0.addWorkoutFromActivity(uuid(upper))
            #expect(result.plannedWorkoutId == uuid(other))
        }
        #expect(add.url?.absoluteString == base + "activities/\(lower)/add-workout")
        try expectJSON(add.httpBody, "{}")

        let replaced = try await sent(added) {
            _ = try await $0.replaceWithActivity(uuid(upper), plannedWorkoutId: uuid(other))
        }
        #expect(replaced.url?.absoluteString == base + "activities/\(lower)/replace")
        try expectJSON(replaced.httpBody, #"{"planned_workout_id":"\#(other)"}"#)

        let dismissed = try await sent { _ = try await $0.dismissActivity(uuid(upper)) }
        #expect(dismissed.url?.absoluteString == base + "activities/\(lower)/dismiss")
        try expectJSON(dismissed.httpBody, "{}")
    }

    @Test func scheduledTimes() {
        #expect(InputTime("06:30:00")?.description == "06:30")
        #expect(InputTime("23:59")?.description == "23:59")
        for bad in ["6:30", "24:00", "12:60", "12:30:61", "12:30:00.5", "noon", ""] {
            #expect(InputTime(bad) == nil, "\(bad)")
        }
        #expect(InputTime(hour: 7, minute: 5)?.description == "07:05")
        #expect(InputTime(hour: 24, minute: 0) == nil)
    }

    /// What was read can be sent back: the key sets of the stored payload survive, with nulls added.
    @Test func templatePayloadRoundTrips() throws {
        for name in ["template-strength", "template-cardio"] {
            let draft = try decodeFixture(TemplateDetailViewData.self, name).template.payload
            let again = try decoded(WorkoutDraft.self, from: JSONEncoder().encode(draft))
            #expect(again == draft)
        }
    }
}

@Suite struct ViewRequestTests {
    private func url(_ call: (APIClient) async throws -> Void) async throws -> String {
        let h = Harness { _ in reply(404) }
        await #expect(throws: APIError.notFound) { try await call(h.api) }
        let request = try #require(await h.transport.requests.first)
        #expect((request.httpMethod ?? "GET") == "GET")
        return try #require(request.url?.absoluteString)
    }

    @Test func fixedPaths() async throws {
        #expect(try await url { _ = try await $0.garminReview() } == base + "views/home/garmin-review")
        #expect(try await url { _ = try await $0.planning() } == base + "views/planning")
        #expect(try await url { _ = try await $0.catalog() } == base + "views/catalog")
        #expect(try await url { _ = try await $0.activeSession() } == base + "views/active-session")
    }

    @Test func idsAndQueries() async throws {
        #expect(try await url { _ = try await $0.read(.calendar()) } == base + "views/calendar?view=week")
        #expect(
            try await url { _ = try await $0.read(.calendar(.month, date: day("2026-12-01"))) }
                == base + "views/calendar?view=month&date=2026-12-01")
        #expect(try await url { _ = try await $0.read(.workout(uuid(upper))) } == base + "views/workouts/\(lower)")
        #expect(try await url { _ = try await $0.read(.templates()) } == base + "views/templates")
        #expect(
            try await url { _ = try await $0.read(.templates(includeArchived: true)) }
                == base + "views/templates?archived=1")
        #expect(try await url { _ = try await $0.read(.template(uuid(upper))) } == base + "views/templates/\(lower)")
        #expect(
            try await url { _ = try await $0.read(.template(uuid(upper), before: "a+b=")) }
                == base + "views/templates/\(lower)?before=a%2Bb%3D")
        #expect(
            try await url { _ = try await $0.read(.assignConflicts(dates: [day("2026-12-22"), day("2026-12-23")])) }
                == base + "views/assign-conflicts?dates=2026-12-22%2C2026-12-23")
    }
}

@Suite struct WriteOutcomeTests {
    /// The failure of one write, and how many requests it took.
    private func failure(
        _ handler: @escaping StubTransport.Handler
    ) async -> (WriteFailure?, Int) {
        let h = Harness(handler: handler)
        var caught: WriteFailure?
        do {
            _ = try await h.api.discardSession(uuid(upper))
        } catch {
            caught = error
        }
        return (caught, await h.transport.apiRequests.count)
    }

    @Test func refused() async {
        let body = #"{"error":"bad_request","message":"Please fix:","details":["a"],"issues":[{"path":["reason"]}]}"#
        let (failure, count) = await failure { _ in reply(400, body) }
        #expect(failure == .refused(message: "Please fix:", details: ["a"], issues: [APIIssue(path: [.key("reason")])]))
        #expect(failure?.requiresReload == false)
        #expect(failure?.userFacingError.message == "Please fix:")
        #expect(count == 1)
    }

    @Test func conflictAsksForAReload() async {
        let (failure, count) = await failure { _ in reply(409, #"{"error":"conflict","message":"Not running."}"#) }
        #expect(failure == .conflict(message: "Not running.", archivedExerciseId: nil))
        #expect(failure?.requiresReload == true)
        #expect(failure?.userFacingError.message == "Not running.")
        #expect(count == 1)
    }

    @Test func gone() async {
        let (failure, count) = await failure { _ in reply(404) }
        #expect(failure == .gone)
        #expect(count == 1)
    }

    @Test(arguments: [413, 429])
    func otherRefusals(status: Int) async {
        let (failure, _) = await failure { _ in reply(status) }
        #expect(failure == .refused(message: nil, details: [], issues: []))
    }

    @Test(arguments: [408, 500, 502, 503, 504])
    func serverErrorsAreUncertain(status: Int) async {
        let (failure, count) = await failure { _ in reply(status) }
        #expect(failure == .uncertain(.server(status: status)))
        #expect(failure?.requiresReload == true)
        #expect(count == 1)
    }

    @Test(arguments: [URLError.Code.timedOut, .networkConnectionLost, .badServerResponse])
    func noAnswerIsUncertain(code: URLError.Code) async {
        let (failure, count) = await failure { _ in throw URLError(code) }
        #expect(failure == .uncertain(.network(code: code.rawValue)))
        #expect(count == 1)
    }

    @Test(arguments: [URLError.Code.notConnectedToInternet, .cannotFindHost, .cannotConnectToHost])
    func noConnectionIsNotSent(code: URLError.Code) async {
        let (failure, count) = await failure { _ in throw URLError(code) }
        #expect(failure == .notSent(.network(code: code.rawValue)))
        #expect(failure?.requiresReload == false)
        #expect(count == 1)
    }

    @Test func unreadableSuccessIsUncertain() async {
        for body in ["", "{}", "<html>", #"{"id":5}"#] {
            let (failure, count) = await failure { _ in reply(200, body) }
            guard case .uncertain(.decoding) = failure else {
                Issue.record("\(body): \(String(describing: failure))")
                continue
            }
            #expect(count == 1)
        }
    }

    @Test func cancelledInFlightIsUncertain() async {
        let (failure, _) = await failure { _ in throw CancellationError() }
        #expect(failure == .uncertain(nil))
    }

    @Test func unauthorizedRepeatsExactlyOnce() async throws {
        let h = Harness { request in
            if request.isRefresh { return tokenReply(2) }
            return request.bearer == "Bearer access-1" ? reply(401) : reply(200, #"{"id":"\#(other)"}"#)
        }
        let result = try await h.api.discardSession(uuid(upper))
        #expect(result.id == uuid(other))
        let requests = await h.transport.apiRequests
        #expect(requests.map(\.bearer) == ["Bearer access-1", "Bearer access-2"])
        #expect(requests[0].httpBody == requests[1].httpBody)
        #expect(await h.transport.refreshCount == 1)
    }

    @Test func twiceUnauthorizedIsSignedOut() async {
        let (failure, count) = await failure { $0.isRefresh ? tokenReply(2) : reply(401) }
        #expect(failure == .signedOut)
        #expect(count == 2)
    }

    @Test func refusedRefreshIsSignedOut() async {
        let (failure, count) = await failure { $0.isRefresh ? reply(400) : reply(401) }
        #expect(failure == .signedOut)
        #expect(count == 1)
    }

    /// The first try was refused with 401, so nothing was written.
    @Test func failedRefreshAfterARejectionIsNotSent() async {
        let (failure, count) = await failure { request in
            if request.isRefresh { throw URLError(.timedOut) }
            return reply(401)
        }
        #expect(failure == .notSent(.network(code: URLError.Code.timedOut.rawValue)))
        #expect(count == 1)
    }

    @Test func failedRefreshBeforeSendingIsNotSent() async {
        let h = Harness(stored: session(expiresIn: 0)) { _ in reply(503) }
        await #expect(throws: WriteFailure.notSent(.server(status: 503))) {
            _ = try await h.api.discardSession(uuid(upper))
        }
        #expect(await h.transport.apiRequests.isEmpty)
    }

    @Test func signedOutSendsNothing() async {
        let h = Harness(stored: nil) { _ in okReply }
        await #expect(throws: WriteFailure.signedOut) { _ = try await h.api.discardSession(uuid(upper)) }
        #expect(await h.transport.requests.isEmpty)
    }

    @Test func unencodableBodySendsNothing() async {
        let h = Harness { _ in okReply }
        let body = TemplateBody(
            workout: WorkoutDraft(
                title: "x",
                content: .strength([
                    InputExercise(exerciseId: uuid(other), sets: [InputSet(targetWeightKg: .nan)])
                ])))
        await #expect(throws: WriteFailure.notSent(.encoding)) { _ = try await h.api.createTemplate(body) }
        #expect(await h.transport.requests.isEmpty)
    }

    @Test func textsStayOutOfDescriptions() {
        let failure = WriteFailure.refused(message: "secret-title", details: ["secret-line"], issues: [])
        #expect(!"\(failure)".contains("secret"))
        #expect(!String(reflecting: failure).contains("secret"))
        #expect(UserFacingError(failure as any Error) == failure.userFacingError)
    }
}
