import Foundation
import Testing

@testable import AdaptivKit

// What the change actions of the logger send with Finish, as the web app's `logger.tsx` records it.

private let now = moment("2026-11-03T10:30:00Z")

/// Squat (planned, set 301 logged, 302 open), Row and Press (planned, a superset).
private func planned() -> SessionLog {
    SessionLog(
        sessionId: u(1), savedAt: Instant(logging: now),
        exercises: [
            LogExercise(id: u(900), name: "Squat"), LogExercise(id: u(901), name: "Row"),
            LogExercise(id: u(902), name: "Press"),
        ],
        blocks: positioned(
            logBlock(10, [
                logRow(1, logged: true, planned: 301, reps: "5", weight: "100"),
                logRow(2, planned: 302, reps: "5", weight: "100"),
            ], exercise: 900, planned: 201),
            logBlock(11, [logRow(3, planned: 303, reps: "8")], superset: 50, exercise: 901, planned: 202),
            logBlock(12, [logRow(4, planned: 304, reps: "8")], superset: 50, exercise: 902, planned: 203)))
}

private let lunge = LogExercise(id: u(910), name: "Lunge", defaultRestS: 90)

/// The `log` of the finish body.
private func sent(_ log: SessionLog) throws -> FinishLog {
    try SessionFinish.body(log, outcome: .completed).log
}

private func applied(_ value: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(value, sourceLocation: sourceLocation)
}

private func refused(_ value: Bool, sourceLocation: SourceLocation = #_sourceLocation) {
    #expect(!value, sourceLocation: sourceLocation)
}

private func ids(_ first: Int) -> () -> UUID {
    var next = first
    return {
        defer { next += 1 }
        return u(next)
    }
}

struct SessionLogChangesTests {
    @Test func addsDuplicatesEachAsItsOwnBlockWithTheLatestNote() throws {
        var log = planned()
        log.addExercises([lunge, lunge], notes: [u(910): "Long steps"], id: ids(700))

        #expect(log.blocks.map(\.position) == [0, 1, 2, 3, 4])
        #expect(log.blocks[3...].map(\.id) == [u(700), u(702)])
        #expect(log.blocks[3...].flatMap(\.rows).map(\.reps) == ["", ""])
        #expect(log.blockName(u(700)) == "Lunge")
        #expect(log.blockName(u(702)) == "Lunge · 2")
        #expect(log.exercises.filter { $0.id == lunge.id }.count == 1)

        let finish = try sent(log)
        #expect(finish.blocks[3...].allSatisfy { $0.plannedExerciseId == nil && $0.notes == "Long steps" })
        #expect(finish.blocks[3...].allSatisfy { $0.sets.isEmpty })
        #expect(finish.deviations.isEmpty)
    }

    @Test func addedNamesSurviveSaveAndLoad() throws {
        var log = planned()
        log.addExercises([lunge])
        let read = try JSONDecoder().decode(SessionLog.self, from: JSONEncoder().encode(log))
        #expect(read.exercise(lunge.id) == lunge)
    }

    @Test func removingAPlannedExerciseKeepsItsLoggedSets() throws {
        var log = planned()
        applied(log.removePlannedExercise(u(10), reason: " Knee ", deviationId: u(800)))

        let finish = try sent(log)
        #expect(
            finish.deviations == [
                FinishDeviation(id: u(800), kind: .removedExercise, plannedExerciseId: u(201), reason: "Knee")
            ])
        #expect(finish.blocks.map(\.position) == [0, 1, 2])
        #expect(finish.blocks[0].sets.map(\.plannedSetId) == [u(301)])
        #expect(log.changes.map(\.headline) == ["Removed exercise · Squat"])

        // Once only.
        refused(log.removePlannedExercise(u(10), reason: "Again"))
        // Undo.
        log.removeDeviation(u(800))
        #expect(try sent(log) == sent(planned()))
    }

    @Test func removalsOfPlannedThingsNeedAReason() {
        var log = planned()
        let before = log
        refused(log.removePlannedExercise(u(10), reason: "  "))
        refused(log.removePlannedSet(u(10), u(2), reason: ""))
        refused(log.replaceExercise(u(10), with: lunge))
        #expect(log == before)
    }

    @Test func removingAnOpenPlannedSet() throws {
        var log = planned()
        applied(log.removePlannedSet(u(10), u(2), reason: "Tired", deviationId: u(800)))
        let finish = try sent(log)
        #expect(
            finish.deviations == [
                FinishDeviation(
                    id: u(800), kind: .removedSet, plannedExerciseId: u(201), plannedSetId: u(302), reason: "Tired")
            ])
        #expect(finish.blocks[0].sets.count == 1)
        #expect(log.targetText(log.deviations[0]) == "Squat · set 2")
        #expect(log.removal(ofSet: u(302))?.id == u(800))
        refused(log.removePlannedSet(u(10), u(2), reason: "Again"))

        log.removeDeviation(u(800))
        #expect(try sent(log) == sent(planned()))
    }

    @Test func removingALoggedPlannedSetUnticksIt() throws {
        var log = planned()
        log.restTimer = RestTimer(endsAtMs: 1, total: 60, blockId: u(10), rowKey: u(1), name: "Squat", next: "")
        applied(log.removePlannedSet(u(10), u(1), reason: "Miscounted", deviationId: u(800)))
        #expect(log.row(u(10), u(1))?.isLogged == false)
        #expect(log.restTimer == nil)
        let finish = try sent(log)
        #expect(finish.blocks[0].sets.isEmpty)
        #expect(finish.deviations.map(\.plannedSetId) == [u(301)])
    }

    @Test func anExtraSetIsNotAPlannedOne() {
        var log = planned()
        log.addRow(u(10), logRow(9))
        refused(log.removePlannedSet(u(10), u(9), reason: "No"))
        refused(log.removeAddedBlock(u(10)))
    }

    @Test func replacingAPlannedExercise() throws {
        var log = planned()
        applied(
            log.replaceExercise(
                u(11), with: lunge, reason: "Bar taken", note: "Slow", newBlockId: u(700), rowKey: u(701),
                deviationId: u(800)))

        let finish = try sent(log)
        #expect(finish.blocks.map(\.id) == [u(10), u(11), u(700), u(12)])
        #expect(finish.blocks.map(\.position) == [0, 1, 2, 3])
        #expect(finish.blocks[2].exerciseId == u(910))
        #expect(finish.blocks[2].plannedExerciseId == nil)
        #expect(finish.blocks[2].supersetId == u(50))
        #expect(finish.blocks[2].notes == "Slow")
        #expect(
            finish.deviations == [
                FinishDeviation(
                    id: u(800), kind: .removedExercise, plannedExerciseId: u(202), reason: "Bar taken",
                    details: [
                        "replaced_by_exercise_id": .string("00000000-0000-4000-8000-000000000910"),
                        "replacement_block_id": .string("00000000-0000-4000-8000-000000000700"),
                    ])
            ])
        #expect(log.replacedName(by: u(700)) == "Row")
        #expect(log.changes.map(\.headline) == ["Replaced exercise · Row → Lunge"])
        #expect(log.exercise(u(910)) == lunge)

        log.addExtraRow(u(700), key: u(702))
        log.patchRow(u(700), u(702)) { $0.reps = "6" }
        log.logRow(u(700), u(702), now: now)
        #expect(log.changes.first?.replacementLoggedSets == 1)

        applied(log.undoReplace(u(800)))
        #expect(try sent(log) == sent(planned()))
    }

    @Test func replacingAnAddedExerciseWithoutLoggedSetsIsInPlace() throws {
        var log = planned()
        log.addExercises([lunge], id: ids(700))
        applied(
            log.replaceExercise(u(700), with: LogExercise(id: u(911), name: "Curl"), newBlockId: u(710), rowKey: u(711)))
        let finish = try sent(log)
        #expect(finish.blocks.map(\.id) == [u(10), u(11), u(12), u(710)])
        #expect(finish.blocks[3].exerciseId == u(911))
        #expect(finish.deviations.isEmpty)
    }

    @Test func replacingAnAddedExerciseWithLoggedSetsKeepsThem() throws {
        var log = planned()
        log.addExercises([lunge], id: ids(700))
        log.patchRow(u(700), u(701)) { $0.reps = "6" }
        log.logRow(u(700), u(701), setId: u(750), now: now)
        log.addExtraRow(u(700), key: u(702))
        applied(
            log.replaceExercise(u(700), with: LogExercise(id: u(911), name: "Curl"), newBlockId: u(710), rowKey: u(711)))
        let finish = try sent(log)
        #expect(finish.blocks.map(\.id) == [u(10), u(11), u(12), u(700), u(710)])
        #expect(finish.blocks[3].sets.map(\.id) == [u(750)])
        #expect(log.block(u(700))?.rows.count == 1)
        #expect(finish.deviations.isEmpty)
    }

    @Test func removingAnAddedExerciseRecordsNothing() throws {
        var log = planned()
        log.addExercises([lunge], id: ids(700))
        applied(log.removeAddedBlock(u(700)))
        #expect(try sent(log) == sent(planned()))
    }

    @Test func notesAChangeWithAndWithoutAnExercise() throws {
        var log = planned()
        applied(log.noteChange(.fewerReps, plannedExerciseId: u(203), text: " Stopped early ", deviationId: u(800)))
        applied(log.noteChange(.other, plannedExerciseId: nil, text: "Gym closing", deviationId: u(801)))
        refused(log.noteChange(.removedSet, plannedExerciseId: nil, text: "x"))
        refused(log.noteChange(.other, plannedExerciseId: nil, text: "  "))

        #expect(
            try sent(log).deviations == [
                FinishDeviation(id: u(800), kind: .fewerReps, plannedExerciseId: u(203), reason: "Stopped early"),
                FinishDeviation(id: u(801), kind: .other, reason: "Gym closing"),
            ])
        #expect(log.changes.map(\.headline) == ["Fewer reps · Press", "Other change"])
        #expect(log.changes.map(\.reason) == ["Stopped early", "Gym closing"])
    }

    @Test func aChangeDescriptionIsRequiredAndCountedAsUTF16() throws {
        #expect(throws: DeviationRules.ReasonProblem(message: "Describe the change.")) {
            try DeviationRules.requiredNote(" \n ")
        }
        // Each emoji is two units.
        #expect(try DeviationRules.requiredNote(String(repeating: "😀", count: 500)).utf16.count == 1000)
        #expect(throws: DeviationRules.ReasonProblem.self) {
            try DeviationRules.requiredNote(String(repeating: "😀", count: 501))
        }
    }

    @Test func aSupersetMovesAsOne() throws {
        var log = planned()
        log.addExercises([lunge, lunge], id: ids(700))
        log.createSuperset([u(700), u(10)], id: u(60))
        // The members move next to the first of them.
        #expect(log.blocks.map(\.id) == [u(10), u(700), u(11), u(12), u(702)])
        log.moveBlock(u(700), by: 1)
        let finish = try sent(log)
        #expect(finish.blocks.map(\.id) == [u(11), u(12), u(10), u(700), u(702)])
        #expect(finish.blocks.map(\.position) == [0, 1, 2, 3, 4])
        #expect(finish.blocks.map(\.supersetId) == [u(50), u(50), u(60), u(60), nil])

        log.removeFromSuperset(u(10))
        #expect(log.blocks.map(\.supersetId) == [u(50), u(50), nil, nil, nil])
    }

    @Test func aUnitStaysOpenWhileAFormIsAboutIt() {
        var log = planned()
        let state = LoggerState(log)
        #expect(!state.isOpen(state.units[1]))
        #expect(state.isOpen(state.units[1], concerning: u(12)))
        applied(log.removePlannedExercise(u(11), reason: "a"))
        applied(log.removePlannedExercise(u(12), reason: "b"))
        let removed = LoggerState(log)
        #expect(removed.isOpen(removed.units[1]))
    }

    @Test func theTextsOfRemovedAndReplacedExercises() {
        #expect(LoggerText.removeQuestion("Lunge", loggedSets: 1) == "Remove Lunge and its 1 logged set?")
        #expect(
            LoggerText.undoReplaceQuestion("Lunge", loggedSets: 2)
                == "Undo the replace? Lunge and its 2 logged sets will be removed.")
        #expect(LoggerText.removedStatus(replacement: nil, reason: nil, loggedSets: 0) == "Removed")
        #expect(
            LoggerText.removedStatus(replacement: "Lunge", reason: " Knee ", loggedSets: 2)
                == "Replaced with Lunge — Knee · 2 logged")
    }
}
