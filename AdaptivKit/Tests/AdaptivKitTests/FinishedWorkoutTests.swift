import Foundation
import Testing

@testable import AdaptivKit

/// The text of a finished workout. The cases and strings of the first suite are those of the web app's
/// `*.test.ts` files.
@Suite struct SessionTextTests {
    private func done(_ reps: Int, _ weightKg: Double?, planned: Bool = true) -> DoneSet {
        DoneSet(logged: DoneSet.Logged(reps: reps, weightKg: weightKg), isPlanned: planned, isRemoved: false)
    }

    private let open = DoneSet(logged: nil, isPlanned: true, isRemoved: false)
    private let removed = DoneSet(logged: nil, isPlanned: true, isRemoved: true)

    private func summary(_ rows: [DoneSet], _ unit: WeightUnit = .kg) -> String {
        SessionText.doneExerciseSummary(rows, unit: unit)
    }

    private func sets(_ rows: [(block: Int, exercise: Int, reps: Int, weightKg: Double?)]) throws -> [LoggedSet] {
        func id(_ kind: Int, _ number: Int) -> String {
            "00000000-0000-4000-800\(kind)-\(String(format: "%012d", number))"
        }
        let objects: [[String: Any]] = rows.enumerated().map { index, row in
            [
                "id": id(1, index), "session_exercise_id": id(2, row.block), "exercise_id": id(3, row.exercise),
                "position": index, "reps": row.reps, "weight_kg": row.weightKg ?? NSNull(),
                "completed_at": "2026-12-01T10:00:00+00:00",
            ]
        }
        return try decoded([LoggedSet].self, from: JSONSerialization.data(withJSONObject: objects))
    }

    @Test func exerciseSummaries() {
        #expect(
            summary([done(8, 77.5), done(7, 77.5), done(8, 77.5), done(7, 77.5)]) == "4 sets · top 77.5 kg × 8")
        #expect(summary([done(10, 60), done(6, 80), done(8, 70)]) == "3 sets · top 80 kg × 6")
        #expect(summary([done(5, 100)], .lb) == "1 set · top 220.5 lb × 5")
        #expect(summary([done(8, 50), done(8, 50), open]) == "2 of 3 sets · top 50 kg × 8")
        #expect(summary([done(8, 50), done(8, 50), removed]) == "2 of 3 sets · top 50 kg × 8 · 1 removed")
        #expect(summary([done(8, 50), done(6, 55, planned: false)]) == "2 sets · top 55 kg × 6")
        #expect(summary([done(12, nil), done(10, nil)]) == "2 sets · bodyweight")
        #expect(summary([done(12, nil), done(5, 10)]) == "2 sets · top 10 kg × 5")
        #expect(summary([done(12, 0)]) == "1 set · top 0 kg × 12")
        #expect(summary([]) == "No sets logged")
        #expect(summary([open, open, open]) == "3 sets planned")
        #expect(summary([open, removed]) == "2 sets planned · 1 removed")
    }

    @Test func removedStatus() {
        #expect(
            SessionText.removedStatus(replacedWith: nil, reason: "Wrist sore", loggedCount: 0)
                == "Removed — Wrist sore")
        #expect(
            SessionText.removedStatus(replacedWith: "Ab Roller", reason: "Wrist sore", loggedCount: 0)
                == "Replaced with Ab Roller — Wrist sore")
        #expect(
            SessionText.removedStatus(replacedWith: nil, reason: "Tired", loggedCount: 2)
                == "Removed — Tired · 2 logged")
        #expect(SessionText.removedStatus(replacedWith: nil, reason: nil, loggedCount: 1) == "Removed · 1 logged")
        #expect(SessionText.removedStatus(replacedWith: "X", reason: "  ", loggedCount: 0) == "Replaced with X")
    }

    @Test func supersetLabels() {
        let x = UUID()
        let y = UUID()
        let labels = SessionText.supersetLabels([
            (key: "a", position: 0, superset: x), (key: "b", position: 1, superset: x),
            (key: "c", position: 2, superset: nil), (key: "d", position: 3, superset: y),
            (key: "e", position: 4, superset: y), (key: "f", position: 5, superset: y),
        ])
        #expect(labels == ["a": "A1", "b": "A2", "d": "B1", "e": "B2", "f": "B3"])
        #expect(SessionText.supersetLetter("B12") == "B")
    }

    @Test func initials() {
        #expect(SessionText.exerciseInitials("Bench Press") == "BP")
        #expect(SessionText.exerciseInitials("Incline DB Press") == "ID")
        #expect(SessionText.exerciseInitials("Squat") == "SQ")
        #expect(SessionText.exerciseInitials("Bench Press · 2") == "BP")
        #expect(SessionText.exerciseInitials("") == "?")
    }

    @Test func plannedAndLoggedSets() {
        func planned(
            _ reps: Int?, _ max: Int? = nil, _ weight: Double? = nil, _ rpe: Double? = nil,
            _ unit: WeightUnit = .kg
        ) -> String {
            SessionText.setSummary(reps: reps, repsMax: max, weightKg: weight, rpe: rpe, unit: unit)
        }
        #expect(planned(5, 8, 100, 8) == "5–8 reps @ 100 kg · RPE 8")
        #expect(planned(5, nil, 100, nil, .lb) == "5 reps @ 220.5 lb")
        #expect(planned(5, 5) == "5 reps")
        #expect(planned(nil, nil, 40) == "@ 40 kg")
        #expect(planned(nil) == "No targets")
        #expect(SessionText.loggedSet(reps: 6, weightKg: 100, rpe: 8.5, unit: .kg) == "6 reps @ 100 kg · RPE 8.5")
        // Bodyweight has no weight, not 0.
        #expect(SessionText.loggedSet(reps: 12, weightKg: nil, rpe: nil, unit: .kg) == "12 reps")
    }

    @Test func strengthTotals() throws {
        let mixed = try sets([(1, 1, 5, 100), (1, 1, 5, 100), (2, 2, 10, 20)])
        let stats = SessionText.finishedStrengthStats(mixed, activeDurationS: 1800, unit: .kg)
        #expect(stats == StrengthStats(exercisesDone: "2", activeTime: "30:00", volume: "1,200 kg"))
        let pounds = try sets([(1, 1, 10, 45.359237)])
        #expect(SessionText.finishedStrengthStats(pounds, activeDurationS: 60, unit: .lb).volume == "1,000 lb")
        func volume(_ rows: [(block: Int, exercise: Int, reps: Int, weightKg: Double?)]) throws -> String {
            SessionText.finishedStrengthStats(try sets(rows), activeDurationS: nil, unit: .kg).volume
        }
        #expect(try volume([(1, 1, 5, 0)]) == "0 kg")
        #expect(try volume([(1, 1, 5, nil)]) == "BW")
        #expect(try volume([(1, 1, 20, nil), (1, 1, 2, 50)]) == "100 kg")
        #expect(
            SessionText.finishedStrengthStats([], activeDurationS: nil, unit: .kg)
                == StrengthStats(exercisesDone: "0", activeTime: "—", volume: "—"))
    }

    @Test func summaryStats() throws {
        let weighted = try sets([(1, 1, 5, 100), (2, 2, 5, 100)])
        let stats = SessionText.strengthDoneStats(
            SessionText.finishedStrengthStats(weighted, activeDurationS: 4222, unit: .kg), fromGarmin: false)
        #expect(
            stats == [
                DoneStat(label: "Active time", value: "1:10:22", unit: "", sub: ""),
                DoneStat(label: "Exercises", value: "2", unit: "", sub: ""),
                DoneStat(label: "Total volume", value: "1,000", unit: "kg", sub: ""),
            ])
        let garmin = SessionText.strengthDoneStats(
            SessionText.garminStrengthStats(activeDurationS: 1800), fromGarmin: true)
        #expect(garmin.map(\.value) == ["30:00", "—", "—"])
        #expect(garmin.map(\.sub) == ["Garmin", "", ""])
        let unknown = SessionText.strengthDoneStats(
            SessionText.garminStrengthStats(activeDurationS: nil), fromGarmin: true)
        #expect(unknown[0].value == "—")
        #expect(unknown[0].sub == "")
        #expect(SessionText.garminStrengthStats(activeDurationS: 3600).activeTime == "1:00:00")
    }

    @Test func volumeTable() throws {
        let table = SessionText.volumeByExercise(
            try sets([(1, 2, 10, 50), (2, 1, 5, 100), (1, 2, 8, 50)]), unit: .kg)
        #expect(table.rows.map(\.figures.sets) == [2, 1])
        #expect(table.rows.map(\.figures.reps) == [18, 5])
        #expect(table.rows.map(\.figures.volume) == ["900 kg", "500 kg"])
        #expect(table.total == VolumeFigures(sets: 3, reps: 23, volume: "1,400 kg"))
        let none = SessionText.volumeByExercise([], unit: .kg)
        #expect(none.rows.isEmpty)
        #expect(none.total == VolumeFigures(sets: 0, reps: 0, volume: "—"))
    }

    @Test func garminSummary() {
        func line(_ sport: String?, _ m: Double?, _ s: Double?, _ hr: Double?, _ unit: DistanceUnit = .km) -> String {
            let parts = SessionText.garminSummary(sport: sport, distanceM: m, durationS: s, avgHrBpm: hr, unit: unit)
            return "\(parts.sport)|\(parts.line)"
        }
        #expect(line("running", 8046, 3600, nil, .mi) == "Running|5.00 mi · 1:00:00")
        #expect(line("lap_swimming", 750, 1200, nil, .mi) == "Lap Swimming|750 m · 20:00")
        #expect(line("running", 5000, 1500, 150.4) == "Running|5 km · 25:00 · avg 150 bpm")
        #expect(line("strength_training", 0, 3000, nil) == "Strength training|50:00")
        #expect(line(nil, nil, nil, nil) == "Activity|")
    }

    @Test func pace() {
        func pace(_ sport: String?, _ m: Double?, _ s: Double?, _ unit: PaceUnit = .km) -> String? {
            SessionText.derivedPace(sport: sport, distanceM: m, durationS: s, paceUnit: unit)
                .map { SessionText.paceText($0.seconds, per: $0.per) }
        }
        #expect(pace("run", 1609.344, 450, .mi) == "7:30 /mi")
        #expect(pace("run", 10000, 3000) == "5:00 /km")
        #expect(pace("swim", 1000, 1500, .mi) == "2:30 /100 m")
        #expect(pace("row", 2000, 480) == nil)
        #expect(pace("run", nil, 3000) == nil)
        #expect(pace("run", 10000, nil) == nil)
        #expect(pace("bike", 10000, 3000) == nil)
        #expect(pace(nil, 10000, 3000) == nil)
    }

    @Test func repBarsAndDates() throws {
        #expect(SessionText.repBarPercent(pace: 180, fastest: 180) == 100)
        #expect(abs(SessionText.repBarPercent(pace: 200, fastest: 180) - 90) < 0.001)
        #expect(SessionText.repBarPercent(pace: 2000, fastest: 180) == 12)
        #expect(SessionText.repBarPercent(pace: nil, fastest: 180) == 0)
        #expect(SessionText.splitUnit("10.2 km") == ("10.2", "km"))
        #expect(SessionText.splitUnit("54:48") == ("54:48", ""))

        let morning = try #require(Instant("2026-12-03T07:05:00Z")).date
        #expect(SessionText.cardioDateLabel(morning, timeZone: "UTC") == "Thu 3 Dec · 7:05 AM")
        let night = try #require(Instant("2026-12-03T23:30:00Z")).date
        #expect(SessionText.cardioDateLabel(night, timeZone: "Europe/Stockholm") == "Fri 4 Dec · 12:30 AM")
        #expect(SessionText.cardioDateLabel(night, timeZone: "Nowhere/Town") == nil)
    }

    @Test func labels() {
        #expect(SessionText.deviationLabel(.known(.removedSet)) == "Removed set")
        #expect(SessionText.deviationLabel(.unknown("mystery")) == "mystery")
        #expect(SessionText.feeling(1) == "Awful")
        #expect(SessionText.fatigue(2) == "2 · Fresh")
        #expect(SessionText.pain(0) == "0 · No pain")
        #expect(SessionText.feeling(9) == "9")
    }
}

/// The page built from the recorded sessions, and from changed copies for what the seed does not have.
@Suite struct FinishedWorkoutTests {
    private let squat = "c231f974-e759-4985-8da3-9353832720ec"
    private let rdl = "eaa64cfb-d8f8-4b78-8981-72d489d9db21"
    private let press = "32200033-f318-45d9-8d66-c6f012cb57ba"

    private func page(_ data: Data) throws -> FinishedWorkout {
        let page = FinishedWorkoutPage(try decoded(SessionViewData.self, from: data))
        guard case .finished(let workout) = page else {
            Issue.record("Not finished")
            throw CancellationError()
        }
        return workout
    }

    private func page(_ name: String) throws -> FinishedWorkout {
        try page(fixture(name))
    }

    private func strength(_ workout: FinishedWorkout) throws -> FinishedStrength {
        guard case .strength(let part) = workout.content else {
            Issue.record("Not strength")
            throw CancellationError()
        }
        return part
    }

    private func cardio(_ workout: FinishedWorkout) throws -> FinishedCardio {
        guard case .cardio(let part) = workout.content else {
            Issue.record("Not cardio")
            throw CancellationError()
        }
        return part
    }

    private func lines(_ fields: [FinishedWorkout.Field]) -> [String] {
        fields.map { "\($0.label): \($0.value)" }
    }

    @Test func recordedStrength() throws {
        let workout = try page("session-strength")
        #expect(
            workout.header
                == FinishedWorkout.Header(
                    status: "✓ Completed", tone: .good, title: "Lower Body Strength", type: "strength",
                    date: "Thu 17 Dec · 6:36 AM"))
        #expect(workout.started == "Started 17 Dec 2026, 6:36 AM")
        #expect(workout.timezoneNote == "Times shown in America/New_York.")
        #expect(workout.endedEarly == nil)
        #expect(workout.records?.title == "New record")
        #expect(workout.records?.source == "from your logged sets")
        #expect(
            workout.records?.lines.map { [$0.title, $0.meta ?? "", $0.value, $0.note ?? ""] }
                == [["Romanian Deadlift", "Best set volume · 8 × 90 kg", "720 kg", "was 700 kg"]])
        #expect(workout.plan?.text == "Plan as of revision 1")
        #expect(workout.plan?.templateId == nil)
        #expect(workout.changes.isEmpty)
        #expect(workout.garmin == nil)
        #expect(lines(workout.notes) == ["Feeling: Good", "Fatigue: 2 · Fresh", "Session RPE: 9", "Pain: 0 · No pain"])
        #expect(workout.generalNotes == nil)

        let part = try strength(workout)
        #expect(part.stats.map(\.value) == ["1:06:31", "4", "11,995"])
        #expect(part.stats[2].unit == "kg")
        #expect(part.emptyText == nil)
        #expect(part.units.count == 4)
        let first = try #require(part.units.first?.exercises.first)
        #expect(first.name == "Back Squat")
        #expect(first.summary == "4 sets · top 100 kg × 6")
        #expect(first.tags == ["Lower Body", "Barbell"])
        #expect(first.progress == "4/4")
        #expect(first.isDone)
        #expect(first.canOpen)
        #expect(first.rows[0].planned == "5–6 reps @ 100 kg · RPE 8")
        #expect(first.rows[0].actual == "6 reps @ 100 kg · RPE 8.5")
        #expect(first.rows[0].state == .done)

        #expect(part.volume.map(\.name) == ["Leg Press", "Back Squat", "Seated Calf Raise", "Romanian Deadlift"])
        #expect(part.volume.map(\.figures.volume) == ["5,425 kg", "2,300 kg", "2,200 kg", "2,070 kg"])
        #expect(part.volumeTotal == VolumeFigures(sets: 13, reps: 125, volume: "11,995 kg"))
        #expect(part.volumeEmptyText == nil)
    }

    @Test func supersetRemovedReplacedExtraAndNotLogged() throws {
        let data = try edited("session-strength") { object in
            var blocks = object["blocks"] as? [[String: Any]] ?? []
            for index in blocks.indices where index < 2 {
                blocks[index]["superset_id"] = "00000000-0000-4000-8000-00000000aaaa"
            }
            blocks[0]["notes"] = "Belt on."
            object["blocks"] = blocks
            edit(&object, "comparison") { comparison in
                var cards = comparison["cards"] as? [[String: Any]] ?? []
                var rows = cards[1]["rows"] as? [[String: Any]] ?? []
                rows[1]["actual"] = NSNull()
                rows[1]["status"] = "not_logged"
                rows[2]["actual"] = NSNull()
                rows[2]["status"] = "removed"
                rows[2]["reason"] = "Tired"
                cards[1]["rows"] = rows
                cards[2]["removed"] = true
                cards[2]["removed_reason"] = "Knee sore"
                cards[2]["replaced_by"] = cards[3]["exercise_id"]
                cards[3]["planned"] = false
                cards[3]["replaces"] = cards[2]["exercise_id"]
                comparison["cards"] = cards
            }
        }
        let part = try strength(try page(data))
        #expect(part.units.map(\.letter) == ["A", nil, nil])
        #expect(part.units[0].exercises.map(\.supersetLabel) == ["A1", "A2"])
        #expect(part.units[0].exercises[0].exerciseNote == "Belt on.")
        let deadlift = part.units[0].exercises[1]
        #expect(deadlift.summary == "1 of 3 sets · top 90 kg × 8 · 1 removed")
        #expect(deadlift.progress == "1/2")
        #expect(!deadlift.isDone)
        #expect(deadlift.rows[1].state == .open)
        #expect(deadlift.rows[1].missingActual == "Not logged")
        #expect(deadlift.rows[2].state == .removed)
        #expect(deadlift.rows[2].reason == "Tired")
        let legPress = part.units[1].exercises[0]
        #expect(legPress.isRemoved)
        #expect(!legPress.isDone)
        #expect(legPress.summary == "Replaced with Seated Calf Raise — Knee sore · 3 logged")
        let extra = part.units[2].exercises[0]
        #expect(extra.note == "Replaces Leg Press")
        #expect(!extra.showsPlanned)
        #expect(extra.rows.allSatisfy { $0.state == .extra && $0.planned == nil })
    }

    @Test func loggedSetsWithoutAComparison() throws {
        let data = try edited("session-strength") { object in
            object["comparison"] = NSNull()
            object["planAt"] = NSNull()
            editEach(&object, "sets") { $0["weight_kg"] = NSNull() }
        }
        let part = try strength(try page(data))
        #expect(part.units.map { $0.exercises[0].name }.first == "Back Squat")
        let first = part.units[0].exercises[0]
        #expect(first.summary == "4 sets · bodyweight")
        #expect(!first.showsPlanned)
        #expect(first.rows[0].actual == "6 reps · RPE 8.5")
        #expect(part.stats[2].value == "BW")
        #expect(part.volumeTotal.volume == "BW")

        let empty = try edited("session-strength") { object in
            object["comparison"] = NSNull()
            object["sets"] = [Any]()
        }
        let none = try strength(try page(empty))
        #expect(none.units.isEmpty)
        #expect(none.emptyText == "No sets were logged.")
        #expect(none.volumeEmptyText == "No sets were logged.")
    }

    @Test func garminStrength() throws {
        let data = try edited("session-strength") { object in
            edit(&object, "session") {
                $0["source"] = "garmin"
                $0["active_duration_s"] = NSNull()
            }
            object["comparison"] = NSNull()
            object["totals"] = NSNull()
            object["blocks"] = [Any]()
            object["sets"] = [Any]()
            object["newRecords"] = [Any]()
        }
        let workout = try page(data)
        #expect(workout.started == "Started 17 Dec 2026, 6:36 AM · Recorded on Garmin")
        #expect(workout.records == nil)
        #expect(!workout.recordsUnreadable)
        let part = try strength(workout)
        #expect(part.stats.map(\.value) == ["—", "—", "—"])
        #expect(part.emptyText == "Recorded on Garmin — no sets logged.")
        #expect(part.volumeEmptyText == "Recorded on Garmin — no sets logged, so no volume.")
        let first = part.units[0].exercises[0]
        #expect(first.summary == "4 sets planned")
        #expect(!first.showsActual)
        #expect(first.progress == "0/4")
    }

    @Test func changesPlanRecommendationsAndNotes() throws {
        let data = try edited("session-strength") { object in
            edit(&object, "session") {
                $0["status"] = "incomplete"
                $0["status_reason"] = "Out of time"
                $0["notes"] = "  Felt strong.  "
                $0["feeling"] = NSNull()
                $0["perceived_effort_rpe"] = 8.5
            }
            edit(&object, "planAt") { $0["source"] = "snapshot" }
            edit(&object, "plan") { $0["template_id"] = "00000000-0000-4000-8000-00000000bbbb" }
            object["newRecords"] = NSNull()
            object["deviations"] = [
                [
                    "id": "00000000-0000-4000-8000-00000000d001", "kind": "fewer_reps",
                    "planned_set_id": "32564e69-0dfe-468b-8c32-3d6c838a48b3", "reason": "Grip",
                ],
                ["id": "00000000-0000-4000-8000-00000000d002", "kind": "new_kind", "reason": NSNull()],
                [
                    "id": "00000000-0000-4000-8000-00000000d003", "kind": "removed_exercise",
                    "planned_exercise_id": "508f00bb-852a-4044-8a3e-0af32f3340d4", "reason": "Knee",
                ],
            ]
            object["recommendations"] = [
                self.recommendation(1, severity: "info", date: "2026-12-18"),
                self.recommendation(2, severity: "shout", date: NSNull()),
                self.recommendation(3, severity: "important", date: NSNull()),
            ]
        }
        let workout = try page(data)
        #expect(workout.header.status == "Incomplete")
        #expect(workout.header.tone == .warning)
        #expect(workout.endedEarly == "Ended early: Out of time")
        #expect(workout.records == nil)
        #expect(workout.recordsUnreadable)
        #expect(workout.plan?.text == "Plan as of revision 1 — the plan has changed since this session")
        #expect(workout.plan?.templateId != nil)
        #expect(workout.changes.map(\.label) == ["Fewer reps", "new_kind", "Removed exercise"])
        #expect(workout.changes.map(\.target) == ["Romanian Deadlift · set 2", nil, "Leg Press"])
        #expect(workout.changes.map(\.reason) == ["Grip", nil, "Knee"])
        #expect(workout.recommendations.map(\.label) == ["Important", "Info", "shout"])
        #expect(workout.recommendations.map(\.date) == [nil, "18 Dec 2026", nil])
        #expect(lines(workout.notes) == ["Fatigue: 2 · Fresh", "Session RPE: 8.5", "Pain: 0 · No pain"])
        #expect(workout.generalNotes == "Felt strong.")

        let gone = try page(try edited("session-strength") { $0["planAt"] = NSNull() })
        #expect(gone.plan?.text == "The plan as it was for this session is not available.")
    }

    private func recommendation(_ number: Int, severity: String, date: Any) -> [String: Any] {
        [
            "id": "00000000-0000-4000-8000-00000000c00\(number)",
            "report_id": "00000000-0000-4000-8000-00000000c100", "date": date, "severity": severity,
            "topic": "training", "title": "Title \(number)", "body": "Body",
            "created_at": "2026-12-18T10:00:00+00:00",
        ]
    }

    @Test func recordedCardio() throws {
        let workout = try page("session-cardio")
        #expect(workout.header.title == "Run Intervals, 6 x 800 m")
        #expect(workout.header.type == "run")
        #expect(workout.header.date == "Wed 16 Dec · 6:00 PM")
        #expect(workout.records == nil)
        #expect(!workout.recordsUnreadable)

        let part = try cardio(workout)
        guard case .table(let table)? = part.reps else {
            Issue.record("No reps")
            return
        }
        #expect(table.aside == "target 3:00–3:10 /km · Garmin laps")
        #expect(table.reps.map(\.pace) == ["3:03", "3:04", "3:02", "3:05", "3:12", "3:06"])
        #expect(table.reps.map(\.heartRate) == ["168", "170", "172", "174", "176", "178"])
        #expect(table.reps.map(\.isMiss) == [false, false, false, false, true, false])
        #expect(table.reps[2].bar == 1)
        #expect(
            table.footnote
                == "5 of 6 reps within the target pace. Laps are matched to the plan's work steps by their Garmin intensity."
        )
        #expect(
            part.results.map { lines($0.rows) } == [
                "Duration: 46:50", "Distance: 10.35 km", "Pace (calculated): 4:31 /km", "Avg HR: 148 bpm",
                "Max HR: 178 bpm", "Avg cadence: 171", "Elevation gain: 55 m",
            ])
        #expect(part.results?.notes == nil)
        #expect(lines(part.insights) == ["Distance: 10.35 km", "Duration: 46:50", "Calc. pace: 4:31 /km"])

        let garmin = try #require(workout.garmin)
        #expect(garmin.status == "Confirmed")
        #expect(!garmin.isSuggested)
        #expect(garmin.summary == "Running · 10.35 km · 46:50 · avg 148 bpm")
        #expect(!garmin.content.charts.isEmpty)
    }

    @Test func repStatesAndMissingValues() throws {
        func reps(_ status: String) throws -> FinishedCardio.Reps? {
            try cardio(try page(try edited("session-cardio") { $0["reps"] = ["status": status] })).reps
        }
        #expect(try reps("none") == nil)
        #expect(try reps("not-read") == .message("Garmin laps not imported yet"))
        #expect(try reps("no-match") == .message("Laps don't line up with the plan, so reps aren't shown"))
        #expect(try reps("later") == .message("This version of the app can't show these reps"))

        let data = try edited("session-cardio") { object in
            object["results"] = NSNull()
            object["linkStatus"] = "suggested"
            object["actuals"] = ["distance": NSNull(), "time": NSNull(), "hr": NSNull(), "pace": NSNull()]
            edit(&object, "reps") { matched in
                matched["how"] = "order"
                matched["targetLabel"] = NSNull()
                editFirst(&matched, "reps") {
                    $0["paceSPerKm"] = NSNull()
                    $0["hrBpm"] = NSNull()
                    $0["miss"] = NSNull()
                }
            }
        }
        let workout = try page(data)
        let part = try cardio(workout)
        #expect(part.results == nil)
        #expect(lines(part.insights) == ["Distance: —", "Duration: —", "Calc. pace: —"])
        guard case .table(let table)? = part.reps else {
            Issue.record("No reps")
            return
        }
        #expect(table.aside == "Garmin laps")
        #expect(table.reps[0].pace == "—")
        #expect(table.reps[0].heartRate == "—")
        #expect(table.reps[0].bar == 0)
        #expect(
            table.footnote == "4 of 5 reps within the target pace. Laps are matched to the plan's work steps by order.")
        #expect(workout.garmin?.status == "Suggested")
        #expect(workout.garmin?.isSuggested == true)

        let empty = try edited("session-cardio") { object in
            edit(&object, "results") { results in
                for key in results.keys { results[key] = NSNull() }
            }
        }
        let results = try #require(try cardio(try page(empty)).results)
        #expect(results.rows.isEmpty)
        #expect(results.notes == nil)
    }

    @Test func recordedGarminSession() throws {
        let workout = try page("session-garmin")
        #expect(workout.header.title == "Parity Watch Run")
        #expect(workout.header.date == "Fri 18 Dec · 12:02 PM")
        // Entered results replace Garmin's, so the line no longer says it.
        #expect(workout.started == "Started 18 Dec 2026, 12:02 PM")
        #expect(workout.notes.isEmpty)
        #expect(workout.generalNotes == nil)
        #expect(workout.garmin?.summary == "Running · 5.6 km · 33:00 · avg 148 bpm")
        #expect(workout.garmin?.content.hasSamples == false)
        #expect(try cardio(workout).reps == nil)

        let fromWatch = try page(try edited("session-garmin") { $0["results"] = NSNull() })
        #expect(fromWatch.started == "Started 18 Dec 2026, 12:02 PM · Recorded on Garmin")
    }

    @Test func aRunningSessionIsNotFinished() throws {
        let data = try edited("session-strength") { object in
            object["mode"] = "live_strength"
            edit(&object, "session") { $0["status"] = "in_progress" }
        }
        let page = FinishedWorkoutPage(try decoded(SessionViewData.self, from: data))
        guard case .running(let summary) = page else {
            Issue.record("Shown as finished")
            return
        }
        #expect(summary.planTitle == "Lower Body Strength")
    }
}
