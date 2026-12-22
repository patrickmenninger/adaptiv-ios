import Foundation
import Testing

@testable import AdaptivKit

private let a = UUID(uuidString: "00000000-0000-4000-8000-00000000000a")!
private let b = UUID(uuidString: "00000000-0000-4000-8000-00000000000b")!
private let s1 = UUID(uuidString: "00000000-0000-4000-8000-000000000001")!
private let s2 = UUID(uuidString: "00000000-0000-4000-8000-000000000002")!
private let x = UUID(uuidString: "00000000-0000-4000-8000-0000000000ff")!
private let at = Instant("2026-12-07T10:00:00Z")!

private func day(_: Instant) -> String { "2026-12-07" }

/// The cases of `domain/records/format.test.ts`.
@Suite struct RecordFormatTests {
    private func strength(
        _ id: UUID, _ kind: ServerValue<StrengthKind>, _ weight: Double, _ reps: Int, previous: Lift? = nil
    ) -> NewStrengthRecord {
        NewStrengthRecord(exerciseId: id, kind: kind, weightKg: weight, reps: reps, previous: previous)
    }

    private func name(_ id: UUID) -> String { id == a ? "Bench Press" : "Squat" }

    @Test func oneRepMax() {
        let max = strength(a, .known(.oneRepMax), 102.06, 1, previous: Lift(weightKg: 99.79, reps: 1))
        let lines = RecordFormat.newStrengthLines([max], nameOf: name, unit: .lb)
        #expect(
            lines == [
                RecordLine(
                    id: "\(a.wire):one_rep_max", title: "Bench Press", meta: "One-rep max", value: "225 lb",
                    note: "was 220 lb")
            ])
        let kg = RecordFormat.newStrengthLines(
            [strength(a, .known(.oneRepMax), 102.5, 1, previous: Lift(weightKg: 100, reps: 1))], nameOf: name,
            unit: .kg)
        #expect(kg[0].value == "102.5 kg")
        #expect(kg[0].note == "was 100 kg")
    }

    @Test func setVolumeAndFirstResult() {
        let lines = RecordFormat.newStrengthLines(
            [strength(b, .known(.setVolume), 100, 12)], nameOf: name, unit: .kg)
        #expect(
            lines == [
                RecordLine(
                    id: "\(b.wire):set_volume", title: "Squat", meta: "Best set volume · 12 × 100 kg",
                    value: "1,200 kg", note: "First result")
            ])
        #expect(RecordFormat.newStrengthLines([], nameOf: name, unit: .kg).isEmpty)
        #expect(RecordFormat.newCardioLines([]).isEmpty)
    }

    @Test func cardioResults() {
        let lines = RecordFormat.newCardioLines([
            NewCardioRecord(key: .known(.run5k), value: 1361, previous: 1385),
            NewCardioRecord(key: .known(.swim1609m), value: 1805, previous: nil),
            NewCardioRecord(key: .known(.bikePower20min), value: 250, previous: 241),
        ])
        #expect(lines.map(\.title) == ["5K", "1,609 m", "20-minute power"])
        #expect(lines.map(\.value) == ["22:41", "30:05", "250 W"])
        #expect(lines.map(\.note) == ["was 23:05", "First result", "was 241 W"])
        #expect(lines.allSatisfy { $0.meta == nil })
        #expect(RecordFormat.formatEffort(.swim100m, 59) == "0:59")
        #expect(RecordFormat.formatEffort(.runHalf, 6127) == "1:42:07")
    }

    @Test func unknownKeysDoNotHideOthers() {
        let lines = RecordFormat.newCardioLines([
            NewCardioRecord(key: ServerValue("row_2k"), value: 420, previous: nil),
            NewCardioRecord(key: .known(.run5k), value: 1361, previous: nil),
        ])
        #expect(lines.map(\.title) == ["row_2k", "5K"])
        #expect(lines[0].value == "420")
        let strength = RecordFormat.newStrengthLines(
            [self.strength(a, ServerValue("three_rep_max"), 100, 3)], nameOf: name, unit: .kg)
        #expect(strength[0].meta == "three_rep_max · 3 × 100 kg")
    }

    private func current(_ key: ServerValue<EffortKey>, _ value: Double, activity: UUID?, session: UUID?)
        -> RecordsViewData.Cardio
    {
        RecordsViewData.Cardio(key: key, value: value, activityId: activity, sessionId: session, startedAt: at)
    }

    @Test func allEffortsBySport() {
        let groups = RecordFormat.cardioGroups([], dateOf: day)
        #expect(groups.map(\.title) == ["Run", "Swim", "Bike"])
        #expect(groups.map(\.lines.count) == [5, 4, 4])
        #expect(groups.flatMap(\.lines).allSatisfy { $0.value == "—" && $0.destination == nil && $0.meta == nil })
    }

    @Test func opensTheWorkoutOrTheActivity() {
        let groups = RecordFormat.cardioGroups(
            [
                current(.known(.run5k), 1361, activity: a, session: nil),
                current(.known(.run10k), 2744, activity: a, session: s1),
                current(.known(.run1mi), 400, activity: nil, session: s2),
                current(ServerValue("row_2k"), 420, activity: a, session: nil),
            ], dateOf: day)
        let run = Array(groups[0].lines.prefix(3))
        #expect(run.map(\.title) == ["1 mile", "5K", "10K"])
        #expect(run.map(\.value) == ["6:40", "22:41", "45:44"])
        #expect(run.map(\.meta) == ["2026-12-07", "2026-12-07", "2026-12-07"])
        #expect(run.map(\.destination) == [.session(s2), .activity(a), .session(s1)])
        #expect(groups.flatMap(\.lines).count == 13)
    }

    @Test func strengthGroupsByName() {
        func best(_ id: UUID, _ kind: StrengthKind, _ weight: Double, _ reps: Int) -> StrengthBest {
            StrengthBest(
                exerciseId: id, kind: .known(kind), weightKg: weight, reps: reps, sessionId: s1, startedAt: at)
        }
        let groups = RecordFormat.strengthGroups(
            [best(s2, .setVolume, 100, 6), best(b, .setVolume, 80, 8), best(b, .oneRepMax, 100, 1),
                best(x, .setVolume, 1, 1)],
            names: [s2: "Squat", b: "Bench Press"], unit: .kg, dateOf: day)
        #expect(groups.map(\.name) == ["Bench Press", "Squat"])
        #expect(groups[0].lines.map(\.title) == ["One-rep max", "Best set volume"])
        #expect(groups[0].lines.map(\.value) == ["100 kg", "640 kg"])
        #expect(groups[0].lines.map(\.note) == [nil, "8 × 80 kg"])
        #expect(groups[0].lines.allSatisfy { $0.destination == .session(s1) })
        #expect(groups[1].lines.map(\.value) == ["600 kg"])
        #expect(groups[1].lines.map(\.note) == ["6 × 100 kg"])
        #expect(RecordFormat.strengthGroups([], names: [:], unit: .kg, dateOf: day).isEmpty)
    }
}

/// `formatHistorySet` cases of `domain/exercises/history.test.ts`, the labels, and `formatClock` from
/// `duration.test.ts`. The rest is read from the components.
@Suite struct TrainingTextTests {
    @Test func historySets() {
        #expect(ExerciseText.formatHistorySet(PlainSet(reps: 5, weightKg: 60, rpe: 8), .kg) == "5 × 60 kg · RPE 8")
        #expect(
            ExerciseText.formatHistorySet(PlainSet(reps: 5, weightKg: 45.359237, rpe: nil), .lb) == "5 × 100 lb")
        #expect(ExerciseText.formatHistorySet(PlainSet(reps: 12, weightKg: nil, rpe: nil), .kg) == "12 × BW")
        #expect(
            ExerciseText.formatHistorySet(PlainSet(reps: 3, weightKg: 100, rpe: 8.5), .kg)
                == "3 × 100 kg · RPE 8.5")
    }

    @Test func labels() {
        #expect(ExerciseText.label(ServerValue<Muscle>.known(.lowerBack)) == "Lower back")
        #expect(ExerciseText.label(ServerValue<Muscle>("delts")) == "delts")
        #expect(ExerciseText.muscleList(nil) == "Unknown")
        #expect(ExerciseText.muscleList([]) == "None")
        #expect(ExerciseText.muscleList([.known(.chest), .known(.triceps)]) == "Chest, Triceps")
        #expect(
            ExerciseText.categoryOrder.map { ExerciseText.label(ServerValue.known($0)) }
                == [
                    "Upper push", "Upper pull", "Lower body", "Core", "Full body", "Olympic lifts", "Conditioning",
                    "Mobility", "Other",
                ])
    }

    @Test func sectionsKeepUnknownCategories() throws {
        func item(_ n: Int, _ category: String) -> String {
            """
            {"id":"00000000-0000-4000-8000-00000000000\(n)","name":"Move \(n)","category":"\(category)",
            "equipment":null,"default_rest_s":null,"instructions":null,"archived":false,"fromCatalog":false,
            "primary_muscles":null,"secondary_muscles":null}
            """
        }
        let json = "{\"exercises\":[\(item(1, "core")),\(item(2, "grip")),\(item(3, "upper_push")),\(item(4, "core"))]}"
        let view = try decoded(ExercisesViewData.self, from: Data(json.utf8))
        let sections = ExerciseText.sections(view.exercises)
        #expect(sections.map(\.title) == ["Upper push", "Core", "grip"])
        #expect(sections[1].exercises.map(\.name) == ["Move 1", "Move 4"])
    }

    private func row(
        kind: String, source: String = "logged", sport: String? = nil, plan: String? = nil, sets: Int = 0,
        exercises: Int = 0, distance: Double? = nil, duration: Int? = nil
    ) throws -> HistoryViewData.Row {
        func text(_ value: String?) -> String { value.map { "\"\($0)\"" } ?? "null" }
        let json = """
            {"id":"\(s1.wire)","kind":"\(kind)","status":"completed","source":"\(source)",
            "started_at":"2026-12-07T10:00:00Z","active_duration_s":null,"plan_title":\(text(plan)),
            "sport":\(text(sport)),"set_count":\(sets),"exercise_count":\(exercises),"deviation_count":0,
            "distance_m":\(distance.map { "\($0)" } ?? "null"),"duration_s":\(duration.map { "\($0)" } ?? "null")}
            """
        return try decoded(HistoryViewData.Row.self, from: Data(json.utf8))
    }

    @Test func historyRows() throws {
        let run = try row(kind: "cardio", sport: "run", distance: 5000, duration: 1500)
        #expect(HistoryText.title(run) == "Unplanned cardio session")
        #expect(HistoryText.summaryLine(run, .km) == "5 km · 25:00")
        let swim = try row(kind: "cardio", sport: "swim", plan: "Pool", distance: 1500)
        #expect(HistoryText.title(swim) == "Pool")
        #expect(HistoryText.summaryLine(swim, .mi) == "1,500 m")
        #expect(HistoryText.summaryLine(try row(kind: "cardio"), .km) == "No results entered")
        #expect(HistoryText.summaryLine(try row(kind: "cardio", source: "garmin"), .km) == "Recorded on Garmin")
        #expect(HistoryText.summaryLine(try row(kind: "strength", source: "garmin"), .km) == "Recorded on Garmin")
        #expect(HistoryText.summaryLine(try row(kind: "strength"), .km) == "No sets logged")
        #expect(
            HistoryText.summaryLine(try row(kind: "strength", sets: 1, exercises: 1), .km) == "1 set · 1 exercise")
        #expect(
            HistoryText.summaryLine(try row(kind: "strength", sets: 12, exercises: 3), .km)
                == "12 sets · 3 exercises")
        #expect(HistoryText.workoutType(kind: run.kind, sport: run.sport) == "run")
        #expect(HistoryText.workoutType(kind: .known(.strength), sport: nil) == "strength")
        #expect(HistoryText.workoutType(kind: .known(.cardio), sport: nil) == "other")
    }

    @Test func garminSummary() throws {
        func activity(_ sport: String, _ distance: String, _ heartRate: String) throws -> ActivitySummary {
            let json = """
                {"id":"\(a.wire)","sport":"\(sport)","start_time":"2026-12-07T10:00:00Z","duration_s":null,
                "distance_m":\(distance),"avg_hr_bpm":\(heartRate)}
                """
            return try decoded(ActivitySummary.self, from: Data(json.utf8))
        }
        #expect(HistoryText.garminSummary(try activity("running", "5012.4", "148.6")) == ["5.01 km", "149 bpm"])
        #expect(HistoryText.garminSummary(try activity("lap_swimming", "1500", "null"), .mi) == ["1,500 m"])
        #expect(HistoryText.garminSummary(try activity("strength_training", "0", "null")).isEmpty)
    }

    @Test func statusAndClock() {
        #expect(HistoryText.statusLabel("in_progress") == "In progress")
        #expect(HistoryText.statusLabel("skipped") == "Skipped")
        #expect(HistoryText.statusLabel("skipped", replaced: true) == "Replaced")
        #expect(HistoryText.statusLabel("archived") == "archived")
        #expect([0, 75, 3600, 3725, -5].map(HistoryText.formatClock) == ["0:00", "1:15", "1:00:00", "1:02:05", "0:00"])
    }
}
