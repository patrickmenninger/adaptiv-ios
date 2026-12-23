import Foundation
import Testing

@testable import AdaptivKit

/// Ports of `template.test.ts`, `template-form.test.ts`, `template-view.test.ts`, `adhoc.test.ts`,
/// `assign-days.test.ts` and the general-workout case of `plan-issues.test.ts`. What only reads a web
/// form, or cannot be said with these types (unknown keys, non-date text), is not ported.
private let km = Units(weight: .kg, distance: .km, pace: .km)
private let day = CalendarDate("2026-11-02")!
private let ex1 = UUID(uuidString: "a0000000-0000-0000-0000-000000000010")!
private let ex2 = UUID(uuidString: "a0000000-0000-0000-0000-000000000011")!

private func uuid(_ number: Int) -> UUID {
    UUID(uuidString: "c0000000-0000-4000-8000-\(String(format: "%012d", number))")!
}

private let strength = WorkoutDraft(
    title: "Lower", instructions: "Warm up first", plannedDurationS: 3600,
    content: .strength([
        InputExercise(
            exerciseId: ex1, restS: 120, instructions: "Slow",
            sets: [
                InputSet(targetReps: 5, targetRepsMax: 8, targetWeightKg: 100, targetRpe: 8),
                InputSet(targetReps: 10),
            ]),
        InputExercise(exerciseId: ex2, sets: []),
    ]))

private func target(_ metric: TargetMetric, _ low: Double, _ high: Double) -> CardioTarget {
    CardioTarget(metric: .known(metric), low: low, high: high)
}

private let hiitSteps = [
    InputStep(stepType: .known(.warmup), durationS: 60, targets: [target(.hrZone, 1, 2)]),
    InputStep(
        stepType: .known(.repeat), repeatCount: 8,
        children: [
            InputStep(
                stepType: .known(.active), durationS: 20, targets: [target(.rpe, 8, 9)], notes: "all out",
                exerciseId: ex1),
            InputStep(stepType: .known(.rest), durationS: 10),
        ]),
]

private func cardio(_ sport: Sport = .other, planned: Int? = nil, _ steps: [InputStep] = hiitSteps) -> WorkoutDraft {
    WorkoutDraft(title: "Tabata", plannedDurationS: planned, content: .cardio(sport: .known(sport), steps: steps))
}

/// The stored workout in a builder and sent again.
private func roundTrip(_ workout: WorkoutDraft, units: Units = km) throws -> WorkoutDraft {
    if case .strength = workout.content {
        return try StrengthDraft(template: workout, units: units, date: day).template(units: units, names: [:])
    }
    return try #require(CardioDraft(template: workout, units: units, date: day)).template(units: units, names: [:])
}

private func problems(_ workout: () throws -> WorkoutDraft) -> PlanProblems? {
    do {
        _ = try workout()
        return nil
    } catch {
        return error as? PlanProblems
    }
}

private func json(_ workout: WorkoutDraft) throws -> String {
    String(decoding: try JSONEncoder().encode(TemplateBody(workout: workout)), as: UTF8.self)
}

struct TemplatePayloadTests {
    @Test func sendsNoDayGoalPhaseOrRowIds() throws {
        for workout in [strength, cardio()] {
            let text = try json(try roundTrip(workout))
            for key in ["scheduled_date", "scheduled_time", "goal_id", "phase_id", "\"id\""] {
                #expect(!text.contains(key), "\(key)")
            }
        }
    }

    @Test func keepsTheDatedLimits() throws {
        for title in ["", String(repeating: "x", count: 121)] {
            var draft = StrengthDraft(template: strength, units: km, date: day)
            draft.details.title = title
            let found = try #require(problems { try draft.template(units: km, names: [:]) })
            #expect(found.title == (title.isEmpty ? "Enter a title." : "Title must be 120 characters or fewer."))
        }
        var draft = StrengthDraft(template: strength, units: km, date: day)
        draft.exercises = (0..<31).map { _ in DraftExercise(exerciseId: ex1, sets: []) }
        #expect(problems { try draft.template(units: km, names: [:]) } != nil)
    }

    @Test func movementsOnlyInOtherWorkouts() throws {
        var draft = try #require(CardioDraft(template: cardio(), units: km, date: day))
        draft.setSport(.run, unit: .km)
        #expect(!(try json(try draft.template(units: km, names: [:]))).contains("exercise_id\":\""))
    }

    @Test func emptyRepeats() throws {
        let empty = cardio(.other, [InputStep(stepType: .known(.repeat), repeatCount: 6)])
        // It still opens in the builder, so that it can be fixed.
        let draft = try #require(CardioDraft(template: empty, units: km, date: day))
        let found = try #require(problems { try draft.template(units: km, names: [:]) })
        #expect(found.lines == ["Step 1: A repeat needs at least one step"])
        #expect(problems { try roundTrip(cardio(.other, [])) } == nil)
        #expect(problems { try roundTrip(cardio()) } == nil)
        #expect(TemplateRules.assignRefusal(cardio(), units: km) == nil)
        #expect(TemplateRules.assignRefusal(strength, units: km) == nil)
        #expect(
            TemplateRules.assignRefusal(empty, units: km)
                == "This workout has an empty repeat. Edit it before assigning.")
        var untitled = cardio()
        untitled.title = ""
        #expect(TemplateRules.assignRefusal(untitled, units: km) == TemplateRules.invalidMessage)
    }

    @Test func strengthRoundTrip() throws {
        let draft = StrengthDraft(template: strength, units: km, date: day)
        #expect(draft.details.durationMinutes == "60")
        #expect(draft.details.goalId == nil && draft.details.time.isEmpty)
        let first = try #require(draft.exercises.first?.sets.first)
        #expect([first.targetReps, first.targetRepsMax, first.targetWeight, first.targetRpe] == ["5", "8", "100", "8"])
        #expect(try roundTrip(strength) == strength)
    }

    @Test func weightsSurviveADisplayUnitRoundTrip() throws {
        let workout = WorkoutDraft(
            title: "x", content: .strength([InputExercise(exerciseId: ex1, sets: [InputSet(targetWeightKg: 102.06)])]))
        #expect(try roundTrip(workout, units: Units(weight: .lb, distance: .km, pace: .km)) == workout)
    }

    @Test func cardioRoundTripWithARepeatAndAMovement() throws {
        let draft = try #require(CardioDraft(template: cardio(planned: 480), units: km, date: day))
        #expect(draft.steps[1].children[0].exerciseId == ex1)
        // 8 minutes is not the steps' total of 5, so it was typed and goes back.
        #expect(draft.details.durationMinutes == "8")
        #expect(try roundTrip(cardio(planned: 480)) == cardio(planned: 480))
        // The step total is not frozen as a typed time.
        #expect(try roundTrip(cardio(planned: 300)) == cardio())
    }

    @Test func rowIdsThatAreThereAreKept() throws {
        let workout = WorkoutDraft(
            title: "x",
            content: .strength([InputExercise(id: uuid(1), exerciseId: ex1, sets: [InputSet(id: uuid(2))])]))
        #expect(try roundTrip(workout) == workout)
    }

    @Test func plannedTimeOfAnOtherWorkout() throws {
        let untimed = [InputStep(stepType: .known(.active), exerciseId: ex1)]
        let typed = try #require(CardioDraft(template: cardio(planned: 2700, untimed), units: km, date: day))
        #expect(typed.details.durationMinutes == "45")
        #expect(try typed.template(units: km, names: [:]).plannedDurationS == 2700)
        let blank = try #require(CardioDraft(template: cardio(.other, untimed), units: km, date: day))
        #expect(blank.details.durationMinutes == "")
        #expect(try blank.template(units: km, names: [:]).plannedDurationS == nil)
        let timed = [InputStep(stepType: .known(.active), durationS: 600, exerciseId: ex1)]
        let total = try #require(CardioDraft(template: cardio(planned: 600, timed), units: km, date: day))
        #expect(total.details.durationMinutes == "")
        let run = try #require(CardioDraft(template: cardio(.run, planned: 2700, []), units: km, date: day))
        #expect(run.details.durationMinutes == "45")
        #expect(try run.template(units: km, names: [:]).plannedDurationS == 2700)
    }

    @Test func dayLongLimits() throws {
        func typed(_ seconds: Int, _ sport: Sport = .other) -> PlanProblems? {
            problems { try roundTrip(cardio(sport, planned: seconds, [InputStep(stepType: .known(.active), durationS: 60)])) }
        }
        var zero = CardioDraft.new(.other, on: day)
        zero.details.durationMinutes = "0"
        #expect(problems { try zero.template(units: km, names: [:]) } != nil)
        #expect(typed(86_401) != nil)
        #expect(typed(86_400) == nil)
        for sport in [Sport.run, .bike, .swim] { #expect(typed(9999, sport) == nil) }
        let long = [
            InputStep(stepType: .known(.active), durationS: 86_400),
            InputStep(stepType: .known(.active), durationS: 60),
        ]
        #expect(problems { try roundTrip(cardio(.run, long)) }?.lines == ["Total duration must not exceed 24 hours"])
    }
}

struct AssignTests {
    private func dates(_ count: Int) throws -> [CalendarDate] {
        let start = try #require(CalendarDate("2026-01-01"))
        return try (0..<count).map { try CalendarMath.addDays(start, $0) }
    }

    private func message(
        _ dates: [CalendarDate], time: String = "", replace: [UUID] = []
    ) -> String? {
        do throws(AssignRules.Problem) {
            _ = try AssignRules.body(dates: dates, time: time, goalId: nil, replaceIds: replace)
            return nil
        } catch {
            return error.message
        }
    }

    @Test func daysAreSortedOnceEachAndLimited() throws {
        let later = try #require(CalendarDate("2026-12-02"))
        let earlier = try #require(CalendarDate("2026-11-30"))
        let body = try AssignRules.body(dates: [later, earlier, later], time: "", goalId: nil, replaceIds: [])
        #expect(body.dates == [earlier, later])
        #expect(body.time == nil && body.goalId == nil && body.replaceIds == nil)
        #expect(message([]) == "Choose at least one day.")
        #expect(message(try dates(60)) == nil)
        #expect(message(try dates(61)) == "Choose at most 60 days at a time.")
        #expect(CalendarDate("2026-02-30") == nil)
    }

    @Test func timeGoalAndReplacedWorkouts() throws {
        let days = try dates(1)
        let body = try AssignRules.body(
            dates: days, time: "07:30", goalId: uuid(9), replaceIds: [uuid(2), uuid(1)])
        #expect(body.time?.description == "07:30")
        #expect(body.goalId == uuid(9))
        #expect(body.replaceIds == [uuid(2), uuid(1)])
        #expect(message(days, time: "25:00") == "Enter a valid time (HH:MM).")
        #expect(message(days, replace: [uuid(1), uuid(1)])?.contains("chosen twice") == true)
        #expect(message(days, replace: (0..<201).map(uuid)) == "Too many workouts to replace.")
        #expect(message(days, replace: (0..<200).map(uuid)) == nil)
    }

    @Test func labels() throws {
        let fifth = try #require(CalendarDate("2026-11-05"))
        #expect(DaySelection.fullDate(fifth) == "Thursday 5 November 2026")
        #expect(DaySelection.dayLabel(fifth, today: false) == "Thursday 5 November 2026")
        #expect(
            DaySelection.dayLabel(fifth, today: true, planned: true)
                == "Thursday 5 November 2026, today, already planned")
        #expect(DaySelection.countLabel(1) == "1 day selected")
        #expect(DaySelection.countLabel(4) == "4 days selected")
        #expect(DaySelection.countLabel(0) == "0 days selected")
    }

    @Test func monthsAndCells() throws {
        let december = try #require(CalendarDate("2026-12-15"))
        #expect(DaySelection.shiftMonth(december, 1).description == "2027-01-01")
        #expect(DaySelection.shiftMonth(try #require(CalendarDate("2027-01-31")), -1).description == "2026-12-01")
        let november = try #require(CalendarDate("2026-11-01"))
        #expect(DaySelection.cells(november, weekStart: .sunday).first == november)
        let thursday = DaySelection.cells(november, weekStart: .thursday)
        #expect(thursday.prefix(3).allSatisfy { $0 == nil })
        #expect(thursday[3] == november)
        #expect(thursday.count % 7 == 0)
        let monday = DaySelection.cells(november, weekStart: .monday)
        #expect(monday.count % 7 == 0)
        #expect(monday.prefix(6).allSatisfy { $0 == nil })
        #expect(monday[6] == november)
        #expect(monday.compactMap { $0 }.count == 30)
    }

    @Test func tickingDays() throws {
        let one = try #require(CalendarDate("2026-11-01"))
        let five = try #require(CalendarDate("2026-11-05"))
        var result = DaySelection.toggle(five, in: [])
        result = DaySelection.toggle(one, in: result.selected)
        #expect(result.selected == [one, five])
        result = DaySelection.toggle(one, in: result.selected)
        #expect(result.selected == [five] && result.error == nil)
        let two = try #require(CalendarDate("2026-11-02"))
        let three = try #require(CalendarDate("2026-11-03"))
        let over = DaySelection.toggle(three, in: [one, two], limit: 2)
        #expect(over.selected == [one, two])
        #expect(over.error == "Choose at most 2 days at a time.")
        #expect(DaySelection.toggle(two, in: [one, two], limit: 2).selected == [one])
    }

    private func conflicts() throws -> [AssignConflictsViewData.Day] {
        let body = """
            {"days":[
              {"date":"2026-11-05","workouts":[
                {"id":"\(uuid(1))","title":"Legs","kind":"strength","sport":null,"scheduled_time":"07:30:00"},
                {"id":"\(uuid(2))","title":"Run","kind":"cardio","sport":"run","scheduled_time":null}]},
              {"date":"2026-11-06","workouts":[
                {"id":"\(uuid(3))","title":"Push","kind":"strength","sport":null,"scheduled_time":null}]}]}
            """
        return try decoded(AssignConflictsViewData.self, from: Data(body.utf8)).days
    }

    @Test func replaceChoices() throws {
        let days = try conflicts()
        let (first, second) = (days[0].date, days[1].date)
        let ninth = try #require(CalendarDate("2026-11-09"))

        var choices = ReplaceChoices()
        #expect(choices.isAdding(on: first))
        choices.toggle(uuid(1), on: first)
        choices.toggle(uuid(2), on: first)
        #expect(choices.ticks(on: first) == [uuid(1), uuid(2)])
        #expect(!choices.isAdding(on: first))
        choices.toggle(uuid(1), on: first)
        #expect(choices.ticks(on: first) == [uuid(2)])

        var both = ReplaceChoices([first: [uuid(1)], second: [uuid(3)]])
        both.addInstead(on: first)
        #expect(both.isAdding(on: first))
        #expect(both.ticks(on: second) == [uuid(3)])

        let stale = ReplaceChoices([first: [uuid(1), uuid(99)], second: [uuid(3)], ninth: [uuid(98)]])
        #expect(stale.ids(in: days) == [uuid(1), uuid(3)])
        #expect(ReplaceChoices().ids(in: days) == [])
        var pruned = stale
        pruned.prune(to: [days[0]])
        #expect(pruned == ReplaceChoices([first: [uuid(1)]]))

        #expect(ReplaceChoices.label(title: "Legs", time: days[0].workouts[0].scheduledTime) == "Replace: Legs 7:30 AM")
        #expect(ReplaceChoices.label(title: "Run", time: nil) == "Replace: Run")
    }

    @Test func messages() {
        #expect(AssignRules.success(days: 1, replaced: 0) == "Added to 1 day")
        #expect(AssignRules.success(days: 3, replaced: 1) == "Added to 3 days · replaced 1 workout")
        #expect(AssignRules.success(days: 2, replaced: 2) == "Added to 2 days · replaced 2 workouts")
        #expect(AssignRules.needsReview("A workout changed. Review the days again."))
        #expect(!AssignRules.needsReview("Could not add the workout to those days. Try again."))
    }
}

struct TemplateViewTests {
    private let steps = [
        InputStep(stepType: .known(.warmup), durationS: 60, targets: [target(.hrZone, 1, 2)]),
        InputStep(
            stepType: .known(.repeat), repeatCount: 2,
            children: [
                InputStep(stepType: .known(.active), durationS: 30, distanceM: 100),
                InputStep(stepType: .known(.recovery), durationS: 30),
            ]),
        InputStep(stepType: .known(.cooldown), durationS: 60),
    ]

    @Test func stepsAreFlattened() throws {
        let rows = TemplateDetail.rows(steps)
        #expect(rows.count == 5)
        let group = try #require(rows.first { $0.stepType.value == .repeat })
        #expect(group.parentStepId == nil)
        #expect(rows.filter { $0.parentStepId == group.id }.map(\.stepType.rawValue) == ["active", "recovery"])
        #expect(Set(rows.map(\.id)).count == 5)
        let intervals = CardioPlan.intervals(rows)
        #expect(
            intervals.map(\.stepType) == ["warmup", "active", "recovery", "active", "recovery", "cooldown"])
        #expect(intervals[1].round == 1 && intervals[3].round == 2)
        #expect(intervals[0].targets.count == 1)
    }

    @Test func movementNamesAndMissingDistance() {
        let rows = TemplateDetail.rows([InputStep(stepType: .known(.active), durationS: 20, exerciseId: ex1)])
        #expect(CardioPlan.intervals(rows, names: [ex1: "Burpee"]).first?.movement == "Burpee")
        let totals = CardioPlan.totals(TemplateDetail.rows(steps), plannedDurationS: nil)
        #expect(totals.steps == 3)
        #expect(totals.duration != CardioPlan.missing)
        #expect(totals.distance == CardioPlan.missing)
    }

    @Test func missingSetValuesAndVolume() {
        let rows = TemplateDetail.rows([
            InputExercise(exerciseId: ex1, sets: [InputSet(targetReps: 5, targetWeightKg: 100), InputSet(targetReps: 8)]),
            InputExercise(exerciseId: ex1, sets: []),
        ])
        #expect(rows[0].plannedSets[1].targetWeightKg == nil && rows[0].plannedSets[1].targetRpe == nil)
        #expect(rows[0].restS == nil)
        let got = WorkoutDetail.strength(rows, library: [], unit: .kg)
        #expect(got.stats.exercises == 2 && got.stats.sets == 2)
        #expect(got.stats.volume == "500 kg")
    }

    private func view(_ name: String) throws -> TemplateDetail {
        TemplateDetail(
            try decoded(TemplateDetailViewData.self, from: fixture(name)),
            now: try #require(Instant("2026-12-22T12:00:00Z")).date)
    }

    @Test func recordedStrengthWorkout() throws {
        let got = try view("template-strength")
        #expect(got.title == "Parity Push Day" && got.subtitle == "Strength" && !got.isArchived)
        guard case .strength(let strength) = got.plan else {
            Issue.record("not strength")
            return
        }
        #expect(strength.exercises.map(\.name) == ["Bench Press", "Pull-ups"])
        #expect(got.upcoming.map(\.date) == ["25 Dec 2026 7:00 AM"])
        #expect(got.upcoming.first?.status == nil)
        #expect(got.sessions.map(\.summary) == ["2 exercises · 3 sets"])
        #expect(got.sessions.first?.status == "Incomplete")
        #expect(got.sessions.first?.date == "Sat, Dec 19 · 6:35 AM")
    }

    @Test func recordedRun() throws {
        let got = try view("template-cardio")
        #expect(got.subtitle == "Run" && got.type == "run")
        guard case .cardio(let cardio, let totals) = got.plan else {
            Issue.record("not cardio")
            return
        }
        #expect(cardio.tree.map(\.stepType) == ["warmup", "repeat", "cooldown"])
        #expect(totals.duration == "40:00" && totals.steps == 3 && totals.distance == CardioPlan.missing)
        #expect(got.sessions.map(\.summary) == ["20:00 · —"])
    }

    @Test func list() throws {
        let data = try decoded(TemplatesViewData.self, from: fixture("templates"))
        let all = TemplateList.rows(data, showsArchived: true)
        let active = TemplateList.rows(data, showsArchived: false)
        #expect(active.map(\.title) == ["Parity Tempo Run", "Parity Push Day"])
        #expect(active.first?.meta.hasPrefix("Run · ") == true)
        #expect(active.last?.meta.hasPrefix("Strength · ") == true)
        #expect(all.count == 4 && all.filter(\.isArchived).count == 2)
        #expect(TemplateList.emptyText(showsArchived: true) == "No saved or archived workouts yet.")
    }
}

struct TemplateSaveTests {
    private func stored(
        _ change: (inout [String: Any]) -> Void = { _ in }
    ) throws -> TemplateDetailViewData.Template {
        try decoded(TemplateDetailViewData.self, from: edited("template-cardio", change)).template
    }

    @Test func aLostEditIsJudgedByWhatIsStored() throws {
        let template = try stored()
        var sent = try roundTrip(template.payload)
        // The server adds up the steps when no time is sent.
        #expect(sent.plannedDurationS == nil)
        #expect(TemplateSaves.update(sent, loadedAt: template.updatedAt, stored: template) == .saved)
        sent.title = "Another"
        #expect(TemplateSaves.update(sent, loadedAt: template.updatedAt, stored: template) == .notSaved)
        let earlier = Instant(template.updatedAt.date.addingTimeInterval(-60))
        #expect(TemplateSaves.update(sent, loadedAt: earlier, stored: template) == .outdated)
    }

    @Test func spacesIdsAndRoundingAreNotChanges() {
        let sent = WorkoutDraft(
            title: " Legs ", instructions: "",
            content: .strength([
                InputExercise(id: uuid(1), exerciseId: ex1, sets: [InputSet(id: uuid(2), targetWeightKg: 45.359237)])
            ]))
        let kept = WorkoutDraft(
            title: "Legs",
            content: .strength([InputExercise(exerciseId: ex1, sets: [InputSet(targetWeightKg: 45.36)])]))
        #expect(TemplateSaves.holds(kept, sent))
    }
}

struct StartSheetTests {
    @Test func everyTypeStartsEmptyUnderItsName() throws {
        #expect(PlanType.allCases.map(\.rawValue) == ["strength", "run", "bike", "swim", "other"])
        let strength = StrengthDraft.new(on: day)
        #expect(strength.details.title == "Strength" && strength.exercises.isEmpty)
        _ = try strength.workout(units: km, names: [:])
        for sport in [Sport.run, .bike, .swim, .other] {
            let draft = CardioDraft.new(sport, on: day)
            #expect(draft.sport == sport && draft.steps.isEmpty)
            #expect(draft.details.title.lowercased() == sport.rawValue)
            _ = try draft.workout(units: km, names: [:])
        }
    }

    @Test func startWithNothingDropsTheContent() throws {
        var emptied = StrengthDraft(template: strength, units: km, date: day)
        emptied = emptied.emptied
        #expect(emptied.exercises.isEmpty && emptied.details.durationMinutes == "")
        #expect(try emptied.workout(units: km, names: [:]).workout.plannedDurationS == nil)
        let cardio = try #require(CardioDraft(template: cardio(planned: 900), units: km, date: day)).emptied
        #expect(cardio.steps.isEmpty)
        #expect(try cardio.workout(units: km, names: [:]).workout.plannedDurationS == nil)
    }

    @Test func unplannedOrigins() {
        #expect(Origin.adhoc.isUnplanned && Origin.garmin.isUnplanned)
        #expect(!Origin.user.isUnplanned && !Origin.coach.isUnplanned)
    }

    @Test func todaysPlannedWorkoutsMayBeReplaced() throws {
        let home = try decoded(HomeViewData.self, from: fixture("home"))
        #expect(StartRules.replaceable(home).map(\.label) == ["Replace: Upper Body Strength", "Replace: Easy Run, Zone 2"])
        let week = try decoded(CalendarViewData.self, from: fixture("calendar-week"))
        let found = StartRules.replaceable(week.entries, today: week.today)
        #expect(found.map(\.title).sorted() == ["Easy Run, Zone 2", "Upper Body Strength"])
    }

    @Test func aRunningWorkoutBlocks() throws {
        let none = try decoded(ActiveSessionViewData.self, from: fixture("active-session"))
        let running = try decoded(
            ActiveSessionViewData.self,
            from: Data(
                """
                {"session":{"id":"\(uuid(5))","status":"in_progress","kind":"strength","title":"Legs",
                "sport":null,"events":[]}}
                """.utf8))
        #expect(StartRules.running(nil, page: uuid(1)) == uuid(1))
        #expect(StartRules.running(none, page: uuid(1)) == nil)
        #expect(StartRules.running(running, page: nil) == uuid(5))
        #expect(StartRules.started(running) == uuid(5))
        #expect(StartRules.started(none) == nil)
    }
}
