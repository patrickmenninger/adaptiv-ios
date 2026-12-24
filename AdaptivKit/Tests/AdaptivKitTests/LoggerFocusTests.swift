import Foundation
import Testing

@testable import AdaptivKit

// Port of `logger-focus.test.ts`.

private func rows(_ base: Int, _ count: Int, _ logged: Int) -> [LogRow] {
    (0..<count).map { logRow(base * 100 + $0, logged: $0 < logged) }
}

private let none = Removals()

private func plan(_ sets: [(reps: Int?, rpe: Double?)]) -> LivePlanBlock {
    planBlock(1, exercise: 900, rest: nil, sets: sets.enumerated().map { (40 + $0.offset, $0.element.reps, nil, $0.element.rpe) })
}

private func performance(_ sets: [(reps: Int, kg: Double?)]) -> ExercisePerformance {
    decodedJSON([
        "sessions": [
            [
                "sessionId": u(1).wire, "date": "2026-11-24",
                "sets": sets.map { ["reps": $0.reps, "weight_kg": $0.kg as Any, "rpe": NSNull()] },
            ]
        ],
        "best": NSNull(),
    ])
}

struct LoggerFocusUnitTests {
    private func active(_ blocks: [LogBlock], _ removed: Removals = none) -> LoggerFocus.UnitKey? {
        LoggerFocus.activeKey(LoggerFocus.units(blocks), removed: removed)
    }

    @Test func makesOneUnitPerExerciseAndSuperset() {
        let units = LoggerFocus.units([logBlock(1), logBlock(2, superset: 90), logBlock(3, superset: 90), logBlock(4)])
        #expect(units.map(\.key) == [.block(u(1)), .superset(u(90)), .block(u(4))])
        #expect(units[1].blocks.map(\.id) == [u(2), u(3)])
    }

    @Test func theActiveUnitIsTheFirstWithAnOpenSet() {
        #expect(active([logBlock(1, rows(1, 3, 3)), logBlock(2, rows(2, 3, 1)), logBlock(3, rows(3, 3, 0))]) == .block(u(2)))
        #expect(active([logBlock(1, rows(1, 2, 1)), logBlock(2, rows(2, 2, 0))]) == .block(u(1)))
        #expect(active([logBlock(1, rows(1, 2, 2)), logBlock(2, rows(2, 2, 0))]) == .block(u(2)))
        let planned = logBlock(1, [logRow(11, logged: true), logRow(12, planned: 62)], planned: 70)
        #expect(active([planned, logBlock(2, rows(2, 1, 0))], Removals(sets: [u(62)])) == .block(u(2)))
        #expect(active([planned, logBlock(2, rows(2, 1, 0))], Removals(exercises: [u(70)])) == .block(u(2)))
        #expect(active([logBlock(1, rows(1, 2, 2))]) == nil)
        #expect(active([]) == nil)
    }

    @Test func keepsTheAthletesChoiceWhileTheActiveUnitIsUnchanged() {
        let a = LoggerFocus.UnitKey.block(u(1))
        let b = LoggerFocus.UnitKey.block(u(2))
        let c = LoggerFocus.UnitKey.block(u(3))
        #expect(LoggerFocus.openKey(nil, active: b) == b)
        #expect(LoggerFocus.openKey(nil, active: nil) == nil)
        #expect(LoggerFocus.openKey(.init(forActive: a, key: c), active: a) == c)
        #expect(LoggerFocus.openKey(.init(forActive: a, key: c), active: b) == b)
        #expect(LoggerFocus.openKey(.init(forActive: nil, key: a), active: nil) == a)
    }

    @Test func countsLiveSets() {
        let block = logBlock(1, [logRow(11, logged: true), logRow(12, planned: 62), logRow(13)])
        #expect(LoggerFocus.progress(block, removed: none) == .init(done: 1, total: 3))
        #expect(LoggerFocus.progress(block, removed: Removals(sets: [u(62)])) == .init(done: 1, total: 2))
        let unit = LoggerFocus.units([logBlock(2, rows(2, 3, 3), superset: 90), logBlock(3, rows(3, 3, 2), superset: 90)])[0]
        #expect(LoggerFocus.progress(unit, removed: none) == .init(done: 5, total: 6))
        #expect(!LoggerFocus.isDone(unit, removed: none))
        #expect(LoggerFocus.isDone(LoggerFocus.units([logBlock(1, rows(1, 2, 2))])[0], removed: none))
        #expect(!LoggerFocus.isDone(LoggerFocus.units([logBlock(1)])[0], removed: none))
    }

    @Test func countsSupersetRounds() {
        func round(_ x: (Int, Int), _ y: (Int, Int)) -> LoggerFocus.Round? {
            LoggerFocus.supersetRound([logBlock(1, rows(1, x.0, x.1)), logBlock(2, rows(2, y.0, y.1))], removed: none)
        }
        #expect(round((3, 0), (3, 0)) == .init(round: 1, rounds: 3))
        #expect(round((3, 2), (3, 1)) == .init(round: 2, rounds: 3))
        #expect(round((3, 2), (3, 2)) == .init(round: 3, rounds: 3))
        #expect(round((2, 2), (3, 2)) == .init(round: 3, rounds: 3))
        #expect(round((2, 2), (2, 2)) == .init(round: 2, rounds: 2))
        #expect(LoggerFocus.supersetRound([logBlock(1)], removed: none) == nil)
        let removed = logBlock(1, [logRow(11, logged: true), logRow(12, planned: 62)])
        #expect(LoggerFocus.supersetRound([removed], removed: Removals(sets: [u(62)])) == .init(round: 1, rounds: 1))
    }

    @Test func takesInitialsFromTheFirstTwoWords() {
        let names = ["Bench Press", "Incline DB Press", "Squat", "Bench Press · 2", ""]
        #expect(names.map(SessionText.exerciseInitials) == ["BP", "ID", "SQ", "BP", "?"])
    }
}

struct LoggerFocusTextTests {
    @Test func readsTheSchemeAllSetsShare() {
        let same = plan(Array(repeating: (8, 8), count: 4))
        #expect(LoggerFocus.schemeText(same, removedSets: []) == "4 × 8 · RPE 8")
        #expect(LoggerFocus.schemeText(plan([(8, nil), (6, nil)]), removedSets: []) == "2 sets")
        #expect(LoggerFocus.schemeText(plan([(10, nil), (10, nil), (10, nil)]), removedSets: []) == "3 × 10")
        #expect(LoggerFocus.schemeText(nil, removedSets: []) == nil)
        #expect(LoggerFocus.schemeText(plan([(8, nil), (8, nil)]), removedSets: [u(41)]) == "1 × 8")
    }

    @Test func readsTheHeaviestSetOfTheLastSession() {
        let kg = performance([(10, 26), (10, 28), (9, 28)])
        #expect(LoggerFocus.lastPerformanceText(kg, unit: .kg) == "last 28 kg × 10")
        #expect(LoggerFocus.lastPerformanceText(performance([(5, 100)]), unit: .lb) == "last 220.5 lb × 5")
        #expect(LoggerFocus.lastPerformanceText(performance([(12, nil)]), unit: .kg) == "last 12 reps")
        #expect(LoggerFocus.lastPerformanceText(nil, unit: .kg) == nil)
        let empty: ExercisePerformance = decodedJSON(["sessions": [Any](), "best": NSNull()])
        #expect(LoggerFocus.lastPerformanceText(empty, unit: .kg) == nil)
    }

    private func set(_ key: Int, _ weight: String, _ reps: String, logged: Bool = true) -> LogRow {
        logRow(key, logged: logged, reps: reps, weight: weight)
    }

    private func top(_ rows: [LogRow], _ unit: WeightUnit = .kg) -> String? {
        LoggerFocus.topLoggedText(logBlock(1, rows), unit: unit)
    }

    @Test func readsTheHeaviestLoggedSet() {
        #expect(
            top([set(1, "80", "8"), set(2, "82.5", "6"), set(3, "82.5", "8"), set(4, "90", "8", logged: false)])
                == "top 82.5 kg × 8")
        #expect(top([set(1, "", "12")]) == "top 12 reps")
        #expect(top([logRow(1)]) == nil)
        #expect(top([set(1, "135,75", "8")], .lb) == "top 135.8 lb × 8")
        #expect(top([set(1, " 100 ", "5")]) == "top 100 kg × 5")
        #expect(top([set(1, "100", "5"), set(2, "", "12")]) == "top 100 kg × 5")
        var loaded = set(1, "220.5", "5")
        loaded.loadedWeight = LoadedValue(display: "220.5", stored: 100)
        #expect(top([loaded], .lb) == "top 220.5 lb × 5")
    }

    @Test func writesTheCollapsedLine() {
        let scheme = plan([(10, nil), (10, nil), (10, nil)])
        #expect(
            LoggerFocus.collapsedSubText(
                block: logBlock(1, rows(1, 3, 0)), plan: scheme, performance: performance([(10, 28)]), unit: .kg,
                removed: none) == "3 × 10 · last 28 kg × 10")
        let done = logBlock(1, [set(1, "80", "8"), set(2, "82.5", "8")])
        #expect(
            LoggerFocus.collapsedSubText(block: done, plan: nil, performance: nil, unit: .kg, removed: none)
                == "2 sets · top 82.5 kg × 8")
        #expect(
            LoggerFocus.collapsedSubText(
                block: logBlock(1, rows(1, 2, 0)), plan: nil, performance: nil, unit: .kg, removed: none) == "2 sets")
    }
}
