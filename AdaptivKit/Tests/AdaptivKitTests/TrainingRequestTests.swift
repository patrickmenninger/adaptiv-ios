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
private let id = UUID(uuidString: upper)!

@Suite struct TrainingReadRequestTests {
    private func url<Response>(_ request: ViewRequest<Response>) throws -> String {
        try makeURL(base: configuration.apiBaseURL, path: request.path, query: request.query).absoluteString
    }

    @Test func paths() throws {
        #expect(try url(ViewRequest.history()) == base + "views/history")
        #expect(try url(ViewRequest.history(before: "a+b/c=")) == base + "views/history?before=a%2Bb%2Fc%3D")
        #expect(
            try url(ViewRequest.historyGarmin(sessionIDs: [id, UUID(uuidString: other)!]))
                == base + "views/history/garmin?ids=\(lower)%2C\(other)")
        #expect(try url(ViewRequest.activities()) == base + "views/activities")
        #expect(try url(ViewRequest.activities(before: "n")) == base + "views/activities?before=n")
        #expect(try url(ViewRequest.activity(id)) == base + "views/activities/\(lower)")
        #expect(try url(ViewRequest.exercises()) == base + "views/exercises")
        #expect(try url(ViewRequest.exercises(includeArchived: true)) == base + "views/exercises?archived=1")
        #expect(try url(ViewRequest.exercise(id)) == base + "views/exercises/\(lower)")
        #expect(try url(ViewRequest.exercise(id, before: "n")) == base + "views/exercises/\(lower)?before=n")
        #expect(try url(ViewRequest.records) == base + "views/records")
        #expect(try url(ViewRequest.session(id)) == base + "views/sessions/\(lower)")
    }
}

@Suite struct TrainingWriteRequestTests {
    private func check(
        _ path: String, _ body: String, _ call: (APIClient) async throws -> Void
    ) async throws {
        let h = Harness { _ in reply(200, #"{"id":"\#(other)"}"#) }
        try await call(h.api)
        let requests = await h.transport.requests
        #expect(requests.count == 1)
        let request = try #require(requests.first)
        #expect(request.httpMethod == "POST")
        #expect(request.url?.absoluteString == base + path)
        let sent = try #require(request.httpBody)
        let actual = try #require(try JSONSerialization.jsonObject(with: sent) as? NSDictionary)
        let expected = try #require(try JSONSerialization.jsonObject(with: Data(body.utf8)) as? NSDictionary)
        #expect(actual == expected, "\(String(decoding: sent, as: UTF8.self))")
    }

    @Test func activityLinks() async throws {
        try await check("activities/\(lower)/confirm-link", "{}") { _ = try await $0.confirmActivityLink(id) }
        try await check("activities/\(lower)/reject-link", "{}") { _ = try await $0.rejectActivityLink(id) }
        try await check("activities/\(lower)/unlink", "{}") { _ = try await $0.unlinkActivity(id) }
        try await check("activities/\(lower)/link", #"{"target":{"type":"session","id":"\#(lower)"}}"#) {
            _ = try await $0.linkActivity(id, to: .session(id))
        }
        try await check("activities/\(lower)/link", #"{"target":{"type":"plan","id":"\#(lower)"}}"#) {
            _ = try await $0.linkActivity(id, to: .plan(id))
        }
    }

    @Test func exercises() async throws {
        let full = ExerciseBody(
            name: "Made-up", category: .known(.upperPull), equipment: "cable", defaultRestS: 0,
            instructions: "Pull", primaryMuscles: [.known(.lats)], secondaryMuscles: [.known(.biceps)])
        let fullJSON = """
            {"name":"Made-up","category":"upper_pull","equipment":"cable","default_rest_s":0,
            "instructions":"Pull","primary_muscles":["lats"],"secondary_muscles":["biceps"]}
            """
        let bare = ExerciseBody(name: "Made-up", category: .known(.other))
        let bareJSON = """
            {"name":"Made-up","category":"other","equipment":null,"default_rest_s":null,"instructions":null,
            "primary_muscles":null,"secondary_muscles":null}
            """
        try await check("exercises/create", fullJSON) { _ = try await $0.createExercise(full) }
        try await check("exercises/create", bareJSON) { _ = try await $0.createExercise(bare) }
        try await check("exercises/\(lower)/update", fullJSON) { _ = try await $0.updateExercise(id, full) }
        try await check("exercises/\(lower)/archive", "{}") { _ = try await $0.archiveExercise(id) }
        try await check("exercises/\(lower)/restore", "{}") { _ = try await $0.restoreExercise(id) }
    }
}

/// Decision A4-4: no history, activity, exercise, record or session view reaches the device.
@Suite struct UncacheableTrainingViewTests {
    @Test func cannotBeStored() {
        let types: [Any.Type] = [
            HistoryViewData.self, HistoryGarminViewData.self, ActivitiesViewData.self, ActivityViewData.self,
            ExercisesViewData.self, ExerciseDetailViewData.self, RecordsViewData.self, SessionViewData.self,
        ]
        for type in types {
            #expect(!(type is any CacheableView.Type), "\(type) must not be cacheable")
        }
    }
}
