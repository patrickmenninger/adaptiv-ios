import Foundation
import Testing

@testable import AdaptivKit

// Ports of `previous.test.ts` (client part), `rest.test.ts`, `weight-limit.test.ts`, `sessionStats` of
// `intervals.test.ts`, `deviations.test.ts` and `finish-problem.test.ts`.

struct PreviousSetsTests {
    private func plain(_ reps: Int, _ kg: Double?) -> PlainSet { PlainSet(reps: reps, weightKg: kg, rpe: nil) }

    @Test func formatsSets() {
        #expect(PreviousSets.line([plain(5, 100), plain(5, 102.5)], unit: .kg) == "5 × 100 kg, 5 × 102.5 kg")
        #expect(PreviousSets.line([plain(8, nil)], unit: .kg) == "8 reps")
        #expect(PreviousSets.cell(plain(8, 102.5), unit: .kg) == ("102.5 kg", "8 reps"))
        #expect(PreviousSets.cell(plain(20, 92.98636), unit: .lb) == ("205 lb", "20 reps"))
        #expect(PreviousSets.cell(plain(1, nil), unit: .lb) == ("BW", "1 rep"))
        #expect(PreviousSets.cell(plain(10, 0), unit: .kg) == ("0 kg", "10 reps"))
    }

    @Test func asksOnlyForWhatIsMissing() {
        let ids = [u(1), u(2), u(1), u(3), u(4)]
        #expect(PreviousSets.missingIds(ids, known: [u(1)], requested: [u(3)]) == [u(2), u(4)])
        #expect(PreviousSets.missingIds([u(1), u(2)], known: [u(1)], requested: [u(2)]) == [])
        #expect(PreviousSets.missingIds([], known: [], requested: []) == [])
    }
}

struct RestTests {
    @Test func resolvesOverrideThenPlanThenLibraryThen90() {
        let planned = logBlock(1, rest: 120)
        #expect(Rest.seconds(planned, overrides: [u(1): 45], libraryDefault: 75) == 45)
        #expect(Rest.seconds(planned, overrides: [:], libraryDefault: 75) == 120)
        #expect(Rest.seconds(logBlock(1), overrides: [:], libraryDefault: 75) == 75)
        #expect(Rest.seconds(logBlock(1), overrides: [:], libraryDefault: nil) == 90)
        #expect(Rest.seconds(logBlock(1, rest: 60), overrides: [u(1): 0], libraryDefault: nil) == 0)
        #expect(Rest.seconds(logBlock(1, rest: 0), overrides: [:], libraryDefault: 75) == 0)
        #expect(Rest.seconds(logBlock(1), overrides: [u(1): 99999], libraryDefault: nil) == 3600)
        #expect(Rest.seconds(logBlock(1), overrides: [u(1): -5], libraryDefault: nil) == 0)
        #expect(Rest.clamp(12.4) == 12)
        #expect(Rest.seconds(logBlock(2), overrides: [u(1): 30], libraryDefault: nil) == 90)
    }

    @Test func formats() {
        #expect([90, 30, 3600, 0].map(Rest.text) == ["1:30", "0:30", "60:00", "Off"])
    }

    @Test func sanitizesOverrides() {
        let value = JSONValue.object(["a": .number(60), "b": .string("x"), "c": .null, "d": .number(5000)])
        #expect(Rest.sanitizeOverrides(value) == ["a": 60, "d": 3600])
        for bad: JSONValue in [.object(["a": .string("x")]), .array([.number(1)]), .null, .string("x")] {
            #expect(Rest.sanitizeOverrides(bad) == nil)
        }
    }

    @Test func readsATimer() {
        #expect(RestTimer.parse(#"{"endsAt":10,"total":5}"#) == RestTimer(endsAtMs: 10, total: 5))
        #expect(
            RestTimer.parse(#"{"endsAt":10,"total":5,"blockKey":3,"name":null,"next":4}"#)
                == RestTimer(endsAtMs: 10, total: 5))
        #expect(RestTimer.parse(#"{"endsAt":10,"total":5,"next":"Squat · Set 2 of 3"}"#)?.next == "Squat · Set 2 of 3")
        let long = String(repeating: "x", count: 201)
        #expect(RestTimer.parse(#"{"endsAt":10,"total":5,"next":""# + long + #""}"#)?.next == nil)
        for bad in [#"{"endsAt":"x","total":5}"#, "{nope", "7", nil] {
            #expect(RestTimer.parse(bad) == nil)
        }
    }

    @Test func adjustsATimer() {
        let timer = RestTimer(endsAtMs: 100_000, total: 90, blockId: u(1), name: "Squat", next: "n")
        let now = Date(timeIntervalSince1970: 50)
        var more = timer
        more.endsAtMs = 115_000
        more.total = 105
        #expect(timer.adjusted(by: 15, now: now) == more)
        #expect(timer.adjusted(by: -15, now: now).endsAtMs == 85_000)
        let short = RestTimer(endsAtMs: 60_000, total: 10).adjusted(by: -15, now: Date(timeIntervalSince1970: 55))
        #expect(short.endsAtMs == 55_000 && short.total == 1)
    }
}

struct WeightLimitTests {
    @Test func checksTheCap() {
        #expect(WeightLimit.check(2204.6, unit: .lb) == nil)
        #expect(WeightLimit.check(2204.7, unit: .lb) == "Weight must be 0 to 2,204.6 lb")
        #expect(WeightLimit.check(1000, unit: .kg) == nil)
        #expect(WeightLimit.check(1000.1, unit: .kg) == "Weight must be 0 to 1,000 kg")
        #expect(WeightLimit.check(-1, unit: .kg) == "Weight must be 0 to 1,000 kg")
        #expect(WeightLimit.check(.nan, unit: .lb) == "Weight must be 0 to 2,204.6 lb")
        #expect(WeightLimit.check(nil, unit: .kg) == nil)
        #expect(WeightLimit.check(0, unit: .lb) == nil)
        #expect(WeightLimit.check(2204.7, unit: .lb, exactKg: 1000) == nil)
        #expect(WeightLimit.check(10, unit: .lb, exactKg: 1000.5) != nil)
        #expect(WeightLimit.message(.lb) == "Weight must be 0 to 2,204.6 lb")
    }
}

struct SessionStatsTests {
    private func set(_ key: Int, _ reps: String, _ weight: String, logged: Bool = true, planned: Int? = nil) -> LogRow {
        logRow(key, logged: logged, planned: planned, reps: reps, weight: weight)
    }

    @Test func countsDoneExercisesAndVolume() {
        let stats = SessionStats(
            [
                logBlock(1, [set(11, "8", "100"), set(12, "8", "100", logged: false, planned: 62)], planned: 71),
                logBlock(2, [set(21, "5", ""), set(22, "5", "", logged: false, planned: 63)], planned: 72),
                logBlock(3, [set(31, "", "", logged: false, planned: 64)], planned: 73),
                logBlock(4, [set(41, "10", "22,5")]),
            ],
            removed: Removals(sets: [u(62)], exercises: [u(73)]), unit: .kg)
        #expect(stats == SessionStats(done: 2, total: 3, logged: 3, volumeKg: 1025))
    }

    @Test func hasNoVolumeRatherThanZero() {
        func stats(_ row: LogRow) -> SessionStats {
            SessionStats([logBlock(1, [row])], removed: Removals(), unit: .kg)
        }
        #expect(stats(set(1, "8", "")).logged == 1)
        #expect(stats(set(1, "8", "")).volumeKg == nil)
        #expect(stats(set(1, "8", "", logged: false)).logged == 0)
        #expect(stats(set(1, "8", "0")).volumeKg == 0)
    }

    @Test func sumsKgAsFinishSendsIt() throws {
        var loaded = set(1, "5", "220.5")
        loaded.loadedWeight = LoadedValue(display: "220.5", stored: 100)
        let stats = SessionStats([logBlock(1, [loaded, set(2, "8", "135.8")])], removed: Removals(), unit: .lb)
        #expect(abs(try #require(stats.volumeKg) - 992.8) < 0.000001)
        loaded.reps = "2"
        loaded.weight = "225"
        let edited = SessionStats([logBlock(1, [loaded])], removed: Removals(), unit: .lb)
        #expect(abs(try #require(edited.volumeKg) - 2 * 102.06) < 0.000001)
    }
}

struct DeviationRuleTests {
    @Test func requiresAReason() throws {
        #expect(try DeviationRules.requiredReason("  ill ") == "ill")
        #expect(throws: DeviationRules.ReasonProblem.self) { try DeviationRules.requiredReason("  ") }
        #expect(throws: DeviationRules.ReasonProblem.self) {
            try DeviationRules.requiredReason(String(repeating: "x", count: 1001))
        }
    }

    @Test func offersNoRemovalAsANote() {
        #expect(!DeviationKind.noteKinds.contains(.removedSet))
        #expect(!DeviationKind.noteKinds.contains(.removedExercise))
        #expect(DeviationKind.noteKinds.count == DeviationKind.allCases.count - 2)
        #expect(SessionText.deviationLabel(.known(.removedSet)) == "Removed set")
    }

    @Test func readsReplacementIds() {
        let good: [String: JSONValue] = [
            "replaced_by_exercise_id": .string("ex-1"), "replacement_block_id": .string("blk-1"),
        ]
        #expect(DeviationRules.replacedBy(good) == "ex-1")
        #expect(DeviationRules.replacementBlockId(good) == "blk-1")
        for bad: [String: JSONValue] in [
            [:], ["replaced_by_exercise_id": .number(3), "replacement_block_id": .number(3)],
            ["replaced_by_exercise_id": .string(""), "replacement_block_id": .string("")],
        ] {
            #expect(DeviationRules.replacedBy(bad) == nil)
            #expect(DeviationRules.replacementBlockId(bad) == nil)
        }
    }
}

private func finishSet(
    _ n: Int, reps: Double = 5, kg: Double? = 100, rpe: Double? = nil, position: Int = 0
) -> FinishSet {
    FinishSet(
        id: u(n), position: position, reps: reps, weightKg: kg, rpe: rpe,
        completedAt: Instant(Date(timeIntervalSince1970: 0)))
}

private func finishBlock(_ n: Int, sets: [FinishSet] = [], superset: Int? = nil, notes: String? = nil) -> FinishBlock {
    FinishBlock(id: u(n), exerciseId: u(900), position: n, supersetId: superset.map(u), notes: notes, sets: sets)
}

private func finishStep(
    _ id: String, type: StepType = .active, parent: String? = nil, repeats: Int? = nil, duration: Int? = 300,
    distance: Double? = nil, targets: [CardioTarget] = [], notes: String? = nil
) -> FinishStep {
    FinishStep(
        id: id, parentStepId: parent, position: 0, stepType: type, repeatCount: repeats, durationS: duration,
        distanceM: distance, targets: targets, notes: notes)
}

struct FinishCheckTests {
    private func ok(_ log: FinishLog) -> Bool { FinishCheck.problems(log).isEmpty }
    private func text(_ count: Int) -> String { String(repeating: "x", count: count) }

    @Test func holdsSetValuesToTheLoggerRanges() {
        func valid(_ set: FinishSet) -> Bool { ok(FinishLog(blocks: [finishBlock(0, sets: [set])])) }
        #expect(!valid(finishSet(1, reps: 1.5)))
        #expect(!valid(finishSet(1, reps: 1001)))
        #expect(!valid(finishSet(1, reps: -1)))
        #expect(!valid(finishSet(1, reps: .nan)))
        #expect(!valid(finishSet(1, kg: -1)))
        #expect(!valid(finishSet(1, kg: 1000.5)))
        #expect(!valid(finishSet(1, rpe: 0.5)))
        #expect(!valid(finishSet(1, rpe: 7.3)))
        #expect(!valid(finishSet(1, rpe: 11)))
        #expect(valid(finishSet(1, reps: 1000, kg: 1000, rpe: 10)))
    }

    @Test func holdsNotesAndSizesToTheLimits() {
        #expect(ok(FinishLog(notes: SessionNotesInput(notes: text(4000)))))
        #expect(!ok(FinishLog(notes: SessionNotesInput(notes: text(4001)))))
        #expect(!ok(FinishLog(notes: SessionNotesInput(feeling: 6))))
        #expect(ok(FinishLog(notes: SessionNotesInput(painLevel: 0))))
        #expect(!ok(FinishLog(notes: SessionNotesInput(perceivedEffortRpe: 7.3))))
        #expect(ok(FinishLog(blocks: [finishBlock(0, notes: text(1000))])))
        #expect(!ok(FinishLog(blocks: [finishBlock(0, notes: text(1001))])))
        #expect(ok(FinishLog(blocks: (0..<60).map { finishBlock($0) })))
        #expect(!ok(FinishLog(blocks: (0..<61).map { finishBlock($0) })))
        func sets(_ n: Int) -> FinishLog {
            FinishLog(blocks: [finishBlock(0, sets: (0..<n).map { finishSet(1000 + $0, position: $0) })])
        }
        #expect(ok(sets(60)) && !ok(sets(61)))
        func changes(_ n: Int) -> FinishLog {
            FinishLog(deviations: (0..<n).map { FinishDeviation(id: u(2000 + $0), kind: .other) })
        }
        #expect(ok(changes(200)) && !ok(changes(201)))
        func events(_ n: Int) -> FinishLog {
            FinishLog(events: (0..<n).map { LogEvent(event: $0 % 2 == 0 ? .pause : .resume, at: Instant(Date())) })
        }
        #expect(ok(events(500)) && !ok(events(501)))
    }

    @Test func rejectsDuplicateIdsAndBadSupersets() {
        #expect(!ok(FinishLog(blocks: [finishBlock(0), finishBlock(0)])))
        #expect(!ok(FinishLog(blocks: [finishBlock(0, sets: [finishSet(5), finishSet(5, position: 1)])])))
        #expect(ok(FinishLog(blocks: [finishBlock(0, superset: 77), finishBlock(1, superset: 77), finishBlock(2)])))
        #expect(!ok(FinishLog(blocks: [finishBlock(0, superset: 77)])))
        #expect(!ok(FinishLog(blocks: [finishBlock(0, superset: 77), finishBlock(1), finishBlock(2, superset: 77)])))
    }

    @Test func checksSteps() {
        func valid(_ steps: [FinishStep]) -> Bool { ok(FinishLog(steps: steps)) }
        let repeating = finishStep("r1", type: .repeat, repeats: 3, duration: nil)
        let zone = CardioTarget(metric: .known(.hrZone), low: 2, high: 3)
        #expect(valid([repeating, finishStep("c1", parent: "r1"), finishStep("s2", targets: [zone], notes: "x")]))
        #expect(valid([]))
        for bad in [
            finishStep("a", duration: 0), finishStep("a", duration: 86401), finishStep("a", distance: 0),
            finishStep("a", notes: text(1001)), finishStep(""), finishStep(text(65)),
            finishStep("r", type: .repeat, repeats: 3, duration: 60),
            finishStep("r", type: .repeat, duration: nil), finishStep("r", type: .repeat, repeats: 101, duration: nil),
            finishStep("a", repeats: 2), finishStep("a", parent: "missing"),
        ] {
            #expect(!valid([bad]))
        }
        #expect(!valid([repeating, finishStep("r2", type: .repeat, parent: "r1", repeats: 2, duration: nil)]))
        #expect(!valid([finishStep("p"), finishStep("a", parent: "p")]))
        #expect(!valid([finishStep("a"), finishStep("a")]))
        #expect(valid((0..<1050).map { finishStep("s\($0)") }))
        #expect(!valid((0..<1051).map { finishStep("s\($0)") }))
    }

    private func message(
        _ set: FinishSet, unit: WeightUnit = .kg, blocks: Int = 1, names: (Int) -> String? = { _ in nil }
    ) -> String? {
        let log = FinishLog(blocks: (0..<blocks).map { finishBlock($0, sets: $0 == blocks - 1 ? [set] : []) })
        return FinishCheck.message(log, unit: unit, names: names)
    }

    @Test func namesTheExerciseAndSet() {
        #expect(
            message(finishSet(1, kg: 5000), unit: .lb) { _ in "Back Squat" }
                == "Back Squat, set 1: weight must be 0 to 2,204.6 lb")
        #expect(
            message(finishSet(1, kg: 5000)) { _ in "Back Squat" }
                == "Back Squat, set 1: weight must be 0 to 1,000 kg")
        #expect(message(finishSet(1, reps: 1.5)) { _ in "Row" } == "Row, set 1: reps must be a whole number from 0 to 1000")
        #expect(message(finishSet(1, rpe: 11)) { _ in "Row" } == "Row, set 1: RPE must be 1 to 10 in steps of 0.5")
        #expect(message(finishSet(1, kg: 5000), blocks: 2) == "Exercise 2, set 1: weight must be 0 to 1,000 kg")
    }

    @Test func isGenericForAnythingElse() {
        let generic = "Something in this workout can't be saved. Check the sets and try again."
        #expect(FinishCheck.message(FinishLog(notes: SessionNotesInput(feeling: 6)), unit: .kg) == generic)
        #expect(FinishCheck.message(FinishLog(), unit: .kg) == nil)
    }
}
