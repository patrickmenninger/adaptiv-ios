import Foundation
import Testing

@testable import AdaptivKit

struct LiveSessionDecodingTests {
    private let squat = UUID(uuidString: "b84cc078-dd99-408e-a808-1f1d65afa4cb") ?? UUID()

    private func strength(_ data: Data? = nil) throws -> LiveStrengthView {
        let view = try decoded(SessionViewData.self, from: data ?? fixture("session-live-strength"))
        guard case .live(.strength(let value)) = view else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not live strength"))
        }
        return value
    }

    private func cardio(_ data: Data? = nil) throws -> LiveCardioView {
        let view = try decoded(SessionViewData.self, from: data ?? fixture("session-live-cardio"))
        guard case .live(.cardio(let value)) = view else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not live cardio"))
        }
        return value
    }

    @Test func readsTheLiveStrengthView() throws {
        let view = try strength()
        #expect(view.plan?.title == "Full Body Strength")
        #expect(view.plan?.sport == nil)
        #expect(view.events.map(\.event.value) == [.start])
        #expect(view.planBlocks.count == 3)
        #expect(view.planBlocks[1].restS == nil)
        #expect(view.planBlocks[1].sets[0].weightKg == nil)
        #expect(view.planBlocks[1].sets[1].reps == nil)
        #expect(view.performance[squat]?.sessions.count == 2)
        #expect(view.performance[squat]?.best?.e1rm == 119.6)
        #expect(view.performance.count == 2)
        #expect(view.exerciseNotes[squat] == "Belt on the last set")
        #expect(view.library.count == 3)
    }

    @Test func startsALogFromTheView() throws {
        let view = try strength()
        let log = SessionLog.initial(ServerLogState(view), now: moment("2026-12-22T17:06:00Z"))
        #expect(log.sessionId == view.session.id)
        #expect(log.blocks.map { $0.rows.count } == [3, 2, 2])
        #expect(log.blocks[0].notes == "Belt on the last set")
        #expect(log.blocks[1].notes == "Pause at the top")
        #expect(log.blocks[0].rows.map(\.isLogged) == [true, false, false])
        let open = log.blocks[1].rows[0]
        #expect(open.weight == "" && open.rpe == "" && open.loadedWeight == nil)
        #expect(log.blocks[1].rows[1].reps == "")
    }

    @Test func readsMissingValuesAsMissing() throws {
        let data = try edited("session-live-strength") { view in
            view["plan"] = NSNull()
            view["planBlocks"] = [Any]()
            view["sets"] = [Any]()
            view["performance"] = [String: Any]()
            view["exerciseNotes"] = [String: Any]()
        }
        let view = try strength(data)
        #expect(view.plan == nil && view.performance.isEmpty && view.session.endedAt == nil)
        #expect(LiveSessionView.strength(view).planTitle == nil)
    }

    @Test func refusesAKeyThatIsNotAnId() throws {
        let data = try edited("session-live-strength") { $0["exerciseNotes"] = ["squat": "x"] }
        #expect(throws: DecodingError.self) { try decoded(SessionViewData.self, from: data) }
    }

    @Test func readsTheLiveCardioView() throws {
        let view = try cardio()
        #expect(view.session.status.value == .paused)
        #expect(view.plan?.plannedDurationS == nil)
        #expect(view.plan?.sport?.value == .run)
        #expect(view.steps.count == 5)
        #expect(view.steps[4].durationS == nil && view.steps[4].distanceM == nil)
        #expect(view.results == nil && view.movementNames.isEmpty && view.library.isEmpty)
        let log = SessionLog.initial(ServerLogState(view), now: moment("2026-12-22T18:20:00Z"))
        #expect(log.blocks.isEmpty && log.steps == nil)
        #expect(log.activeSeconds(view.events, now: moment("2026-12-22T18:20:00Z")) == 12 * 60)
    }

    @Test func readsResultsWithGaps() throws {
        let data = try edited("session-live-cardio") { view in
            view["results"] = [
                "duration_s": 600, "distance_m": NSNull(), "avg_hr_bpm": NSNull(), "max_hr_bpm": NSNull(),
                "avg_power_w": NSNull(), "avg_cadence": NSNull(), "elevation_gain_m": 0, "notes": NSNull(),
            ]
            view["plan"] = NSNull()
        }
        let view = try cardio(data)
        #expect(view.results == CardioResults(durationS: 600, elevationGainM: 0))
        #expect(view.plan == nil)
    }

    /// Holds for a recorded answer too, so it compares no values of the seed.
    @Test func readsThePerformanceView() throws {
        let data = try decodeFixture(PerformanceViewData.self, "performance")
        #expect(!data.performance.isEmpty)
        #expect(data.performance.values.allSatisfy { !$0.sessions.isEmpty && $0.sessions.count <= 3 })
        let gaps = """
            {"performance":{"\(squat.wire)":{"sessions":[{"sessionId":"\(u(1).wire)","date":"2026-11-24",
            "sets":[{"reps":10,"weight_kg":null,"rpe":null}]}],"best":null}}}
            """
        let view = try decoded(PerformanceViewData.self, from: Data(gaps.utf8))
        #expect(view.performance[squat]?.best == nil)
        #expect(view.performance[squat]?.sessions.first?.sets == [PlainSet(reps: 10, weightKg: nil, rpe: nil)])
    }
}

struct SessionWriteTests {
    private func json(_ value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return try #require(String(data: try encoder.encode(value), encoding: .utf8))
    }

    /// The body of `sessions/:id/finish` as api.md writes it.
    @Test func writesTheFinishBody() throws {
        let start = moment("2026-12-22T17:00:00Z")
        var log = SessionLog.initial(
            ServerLogState(
                sessionId: u(1), blocks: [serverBlock(10, exercise: 100, planned: 20, position: 4)],
                plan: [planBlock(20, exercise: 100, rest: nil, sets: [(30, 5, 100, nil), (31, 5, 100, nil)])],
                unit: .lb),
            now: start)
        log.logRow(u(10), u(31), setId: UUID(uuidString: "ABCDEF00-0000-4000-8000-000000000071") ?? UUID(), now: start)
        log.pause(now: start, serverStatus: .inProgress)
        log.addDeviation(LogDeviation(id: u(50), kind: .other, details: ["b": .int(2), "a": .string("x")]))
        let body = FinishBody(outcome: .completed, log: log.finishLog(unit: .lb))
        let id = "00000000-0000-4000-8000-000000000"
        let at = "2026-12-22T17:00:00.000000Z"
        let expected = [
            #"{"log":{"blocks":[{"exercise_id":"\#(id)100","id":"\#(id)010","notes":null,"#,
            #""planned_exercise_id":"\#(id)020","position":0,"sets":[{"completed_at":"\#(at)","#,
            #""id":"abcdef00-0000-4000-8000-000000000071","planned_set_id":"\#(id)031","position":0,"reps":5,"#,
            #""rpe":null,"weight_kg":100}],"superset_id":null}],"deviations":[{"details":{"a":"x","b":2},"#,
            #""id":"\#(id)050","kind":"other","planned_cardio_step_id":null,"planned_exercise_id":null,"#,
            #""planned_set_id":null,"reason":null}],"events":[{"at":"\#(at)","event":"pause"}],"#,
            #""notes":{"fatigue":null,"feeling":null,"notes":null,"pain_level":null,"perceived_effort_rpe":null}},"#,
            #""outcome":"completed"}"#,
        ].joined()
        #expect(try json(body) == expected)
    }

    @Test func writesStepsOnlyWhenTheyAreGiven() throws {
        let step = FinishStep(id: "new-1", position: 0, stepType: .active, durationS: 60)
        #expect(try json(FinishLog()).contains("steps") == false)
        let text = try json(FinishBody(outcome: .incomplete, reason: "ill", log: FinishLog(steps: [step])))
        #expect(text.contains(#""reason":"ill""#))
        #expect(
            text.contains(
                #""steps":[{"distance_m":null,"duration_s":60,"exercise_id":null,"id":"new-1","notes":null,"parent_step_id":null,"position":0,"repeat_count":null,"step_type":"active","targets":[]}]"#
            ))
    }

    @Test func writesEveryRequiredKey() throws {
        #expect(
            try json(SessionNotesInput(painLevel: 0))
                == #"{"fatigue":null,"feeling":null,"notes":null,"pain_level":0,"perceived_effort_rpe":null}"#)
        #expect(
            try json(TimesBody(startedLocal: "2026-12-22T17:00", activeDurationS: nil))
                == #"{"active_duration_s":null,"started_local":"2026-12-22T17:00"}"#)
        #expect(
            try json(TimesBody(startedLocal: nil, activeDurationS: 60, reason: "r"))
                == #"{"active_duration_s":60,"reason":"r","started_local":null}"#)
        #expect(
            try json(CardioResults(distanceM: 0))
                == #"{"avg_cadence":null,"avg_hr_bpm":null,"avg_power_w":null,"distance_m":0,"duration_s":null,"elevation_gain_m":null,"max_hr_bpm":null,"notes":null}"#
        )
    }

    @Test func asksForPerformanceOfAtMostFiftyExercises() {
        let request = ViewRequest<PerformanceViewData>.performance(session: u(1), exercises: (0..<60).map(u))
        #expect(request.path == "v1/views/performance")
        #expect(request.query.first?.value == u(1).wire)
        #expect(request.query.last?.value?.split(separator: ",").count == 50)
    }
}
