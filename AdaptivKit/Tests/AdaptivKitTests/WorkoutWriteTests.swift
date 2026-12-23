import Foundation
import Testing

@testable import AdaptivKit

/// Whether a write with a lost answer happened, judged by what is read afterwards.
struct WorkoutWriteTests {
    private static let sessionId = "00000000-0000-4000-8000-0000000000aa"
    private let lost = WriteFailure.uncertain(nil)
    private let refusals: [WriteFailure] = [
        .conflict(message: "No.", archivedExerciseId: nil), .gone, .signedOut, .notSent(nil),
        .refused(message: nil, details: [], issues: []),
    ]

    private func view(
        status: String = "planned", date: String = "2026-12-22", revision: Int = 1, running: Bool = false
    ) throws -> WorkoutReadBack {
        let data = try edited("workout-strength") { view in
            edit(&view, "workout") {
                $0["status"] = status
                $0["scheduled_date"] = date
                $0["revision"] = revision
            }
            if running { view["activeSession"] = ["id": Self.sessionId, "status": "in_progress"] }
        }
        return .found(try decoded(WorkoutViewData.self, from: data))
    }

    private func result(
        _ command: WorkoutCommand, _ readBack: WorkoutReadBack, failure: WriteFailure? = nil
    ) -> WorkoutWriteResult {
        WorkoutWrites.result(of: command, failure: failure ?? lost, readBack: readBack)
    }

    private func date(_ text: String) throws -> CalendarDate {
        try #require(CalendarDate(text))
    }

    @Test func start() throws {
        #expect(
            result(.start, try view(status: "in_progress", running: true))
                == .done(sessionId: UUID(uuidString: Self.sessionId)))
        #expect(result(.start, try view()) == .failed)
        #expect(result(.start, .gone) == .failed)
        #expect(result(.start, .failed) == .failed)
    }

    @Test func reschedule() throws {
        let command = WorkoutCommand.reschedule(date: try date("2026-12-24"), reason: nil, expectedRevision: 1)
        #expect(result(command, try view(date: "2026-12-24", revision: 2)) == .done(sessionId: nil))
        // A newer revision with another date is someone else's change.
        #expect(result(command, try view(date: "2026-12-25", revision: 2)) == .failed)
        #expect(result(command, try view(date: "2026-12-24", revision: 1)) == .failed)
        #expect(result(command, .gone) == .failed)
        #expect(result(command, .failed) == .failed)
    }

    @Test func skipAndUnskip() throws {
        #expect(result(.skip(reason: "Ill"), try view(status: "skipped")) == .done(sessionId: nil))
        #expect(result(.skip(reason: "Ill"), try view()) == .failed)
        #expect(result(.unskip, try view()) == .done(sessionId: nil))
        #expect(result(.unskip, try view(status: "skipped")) == .failed)
        #expect(result(.unskip, .failed) == .failed)
        #expect(result(.skip(reason: "Ill"), .gone) == .failed)
    }

    @Test func delete() throws {
        let command = WorkoutCommand.delete(expectedRevision: 1)
        #expect(result(command, .gone) == .done(sessionId: nil))
        #expect(result(command, try view()) == .failed)
        #expect(result(command, .failed) == .failed)
    }

    @Test func onlyALostAnswerCanHaveBeenSaved() throws {
        let cases: [(WorkoutCommand, WorkoutReadBack)] = [
            (.start, try view(status: "in_progress", running: true)),
            (
                .reschedule(date: try date("2026-12-24"), reason: nil, expectedRevision: 1),
                try view(date: "2026-12-24", revision: 2)
            ),
            (.skip(reason: "Ill"), try view(status: "skipped")),
            (.unskip, try view()),
            (.delete(expectedRevision: 1), .gone),
        ]
        for (command, readBack) in cases {
            for failure in refusals {
                #expect(result(command, readBack, failure: failure) == .failed)
            }
        }
    }

    @Test func discard() throws {
        let id = try #require(UUID(uuidString: Self.sessionId))
        let none = try decodeFixture(ActiveSessionViewData.self, "active-session")
        let running = { (session: String) throws -> ActiveSessionViewData in
            let json: [String: Any] = [
                "session": [
                    "id": session, "status": "in_progress", "kind": "strength", "title": NSNull(),
                    "sport": NSNull(), "events": [[String: Any]](),
                ]
            ]
            return try decoded(ActiveSessionViewData.self, from: JSONSerialization.data(withJSONObject: json))
        }
        #expect(WorkoutWrites.isDiscarded(id, failure: lost, readBack: none))
        let other = try running("00000000-0000-4000-8000-0000000000bb")
        #expect(WorkoutWrites.isDiscarded(id, failure: lost, readBack: other))
        #expect(!WorkoutWrites.isDiscarded(id, failure: lost, readBack: try running(Self.sessionId)))
        #expect(!WorkoutWrites.isDiscarded(id, failure: lost, readBack: nil))
        for failure in refusals {
            #expect(!WorkoutWrites.isDiscarded(id, failure: failure, readBack: none))
        }
        let session = try #require(try running(Self.sessionId).session)
        #expect(session.displayTitle == "Unplanned strength workout")
        #expect(session.workoutType == "strength")
        #expect(session.dockTime(now: Date()) == "0:00")
    }

    @Test func typedReasons() {
        #expect(WorkoutWrites.skipReason("  ") == nil)
        #expect(WorkoutWrites.skipReason(" Ill \n") == "Ill")
        #expect(WorkoutWrites.skipReason(String(repeating: "a", count: 1200))?.count == 1000)
        #expect(WorkoutWrites.rescheduleReason("") == nil)
        #expect(WorkoutWrites.rescheduleReason(String(repeating: "b", count: 600))?.count == 500)
        // An emoji is two units and is not cut in half.
        #expect(WorkoutWrites.limited("abc😀", to: 4) == "abc")
        #expect(WorkoutWrites.limited("abc😀", to: 5) == "abc😀")
    }

    @Test func aGoneViewIsDroppedUnlessANewerRequestRuns() {
        var state = RemoteState<Int>()
        state.succeed(1, request: state.begin())
        let stale = state.begin()
        let newer = state.begin()
        state.remove(nil, request: stale)
        #expect(state.value == 1)
        state.remove(UserFacingError(APIError.notFound), request: newer)
        #expect(state.value == nil)
        #expect(state.error?.title == "Not found")
    }
}
