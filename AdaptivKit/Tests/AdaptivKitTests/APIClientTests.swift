import Foundation
import Testing

@testable import AdaptivKit

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

@Suite struct APIClientTests {
    @Test func keepsBasePathAndEncodesQuery() async throws {
        let h = Harness { _ in okReply }
        let _: Answer = try await h.api.get(
            "/v1/views/home",
            query: [
                URLQueryItem(name: "before", value: "a+b c&d=e/é"),
                URLQueryItem(name: "ids", value: "1"), URLQueryItem(name: "ids", value: "2"),
            ])
        let request = try #require(await h.transport.requests.first)
        #expect(
            request.url?.absoluteString
                == "https://project.example.test/functions/v1/api/v1/views/home?before=a%2Bb%20c%26d%3De%2F%C3%A9&ids=1&ids=2")
        #expect(request.bearer == "Bearer access-1")
        #expect((request.httpMethod ?? "GET") == "GET")
    }

    @Test func joinsSlashes() throws {
        let base = URL(string: "http://127.0.0.1:54321/functions/v1/api/")!
        #expect(
            try makeURL(base: base, path: "v1/health").absoluteString
                == "http://127.0.0.1:54321/functions/v1/api/v1/health")
    }

    @Test func postsJSON() async throws {
        let h = Harness { _ in okReply }
        let _: Answer = try await h.api.post("v1/x/do", body: Answer(ok: false))
        let _: Answer = try await h.api.post("v1/x/do", body: EmptyBody())
        let requests = await h.transport.requests
        #expect(requests[0].httpMethod == "POST")
        #expect(requests[0].value(forHTTPHeaderField: "Content-Type") == "application/json")
        #expect(requests[0].httpBody == Data(#"{"ok":false}"#.utf8))
        #expect(requests[1].httpBody == Data("{}".utf8))
    }

    static let errorCases: [(Int, String, APIError)] = [
        (
            400,
            #"{"error":"bad_request","message":"Please fix the following:","details":["a","b"],"issues":[{"path":["log","blocks",0,"sets",1,"reps"]},{"path":[]}]}"#,
            .badRequest(
                message: "Please fix the following:", details: ["a", "b"],
                issues: [
                    APIIssue(path: [.key("log"), .key("blocks"), .index(0), .key("sets"), .index(1), .key("reps")]),
                    APIIssue(path: []),
                ])
        ),
        (400, #"{"error":"bad_request"}"#, .badRequest(message: nil, details: [], issues: [])),
        (404, #"{"error":"not_found"}"#, .notFound),
        (409, #"{"error":"conflict","message":"No."}"#, .conflict(message: "No.", archivedExerciseId: nil)),
        (
            409,
            #"{"error":"conflict","message":"Archived.","archived_exercise_id":"0a1b2c3d-0000-4000-8000-000000000001"}"#,
            .conflict(
                message: "Archived.",
                archivedExerciseId: UUID(uuidString: "0a1b2c3d-0000-4000-8000-000000000001"))
        ),
        (500, #"{"error":"server_error"}"#, .server(status: 500)),
        (502, "", .server(status: 502)),
        (503, "<html>busy</html>", .server(status: 503)),
        (504, "", .server(status: 504)),
        (429, "", .server(status: 429)),
    ]

    @Test(arguments: errorCases)
    func mapsErrorsWithoutRetrying(status: Int, body: String, expected: APIError) async throws {
        let h = Harness { _ in reply(status, body) }
        await #expect(throws: expected) {
            let _: Answer = try await h.api.post("v1/x", body: EmptyBody())
        }
        #expect(await h.transport.requests.count == 1)
    }

    @Test func networkFailureIsNotRetried() async throws {
        let h = Harness { _ in throw URLError(.networkConnectionLost) }
        await #expect(throws: APIError.network(code: URLError.Code.networkConnectionLost.rawValue)) {
            let _: Answer = try await h.api.post("v1/x", body: EmptyBody())
        }
        #expect(await h.transport.requests.count == 1)
    }

    @Test func cancellationStaysCancellation() async throws {
        for failure in [URLError(.cancelled) as any Error, CancellationError()] {
            let h = Harness { _ in throw failure }
            await #expect(throws: CancellationError.self) {
                let _: Answer = try await h.api.get("v1/x")
            }
        }
    }

    @Test func decodingFailureNamesFieldsOnly() async throws {
        let h = Harness { _ in reply(200, #"{"ok":"private-value"}"#) }
        await #expect(throws: APIError.decoding(context: "Answer at ok")) {
            let _: Answer = try await h.api.get("v1/x")
        }
    }

    @Test func emptySuccessBodyIsADecodingFailure() async throws {
        let h = Harness { _ in reply(200) }
        await #expect(throws: APIError.decoding(context: "Answer")) {
            let _: Answer = try await h.api.get("v1/x")
        }
    }

    @Test func signedOutSendsNothing() async throws {
        let h = Harness(stored: nil) { _ in okReply }
        await #expect(throws: APIError.signedOut) {
            let _: Answer = try await h.api.get("v1/x")
        }
        #expect(await h.transport.requests.isEmpty)
    }

    @Test func descriptionsHideResponseText() {
        let errors: [APIError] = [
            .badRequest(message: "secret-message", details: ["secret-message"], issues: []),
            .conflict(message: "secret-message", archivedExerciseId: nil),
        ]
        for error in errors {
            var dumped = ""
            dump(error, to: &dumped)
            for text in [String(describing: error), String(reflecting: error), dumped] {
                #expect(!text.contains("secret-message"))
            }
        }
    }
}
