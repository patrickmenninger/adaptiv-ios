import Foundation
import Testing

@testable import AdaptivKit

// The cases of the PWA's `domain/goals/form.test.ts` and `target-date.test.ts`, then what the app adds.

private func day(_ text: String) -> CalendarDate { CalendarDate(text)! }
private let today = day("2026-12-04")

private func context(
    _ weight: WeightUnit = .kg, _ distance: DistanceUnit = .km, primaries: [PrimaryCandidate] = []
) -> GoalFormContext {
    GoalFormContext(weightUnit: weight, distanceUnit: distance, today: today, primaries: primaries)
}

private func form(_ type: GoalType, _ change: (inout GoalForm) -> Void = { _ in }) -> GoalForm {
    var form = GoalForm()
    form.name = "Goal"
    form.priority = .primary
    form.type = type
    change(&form)
    return form
}

private func strength(_ lifts: [Int: (String, String, String)]) -> GoalForm {
    form(.strength) { form in
        for (index, lift) in lifts {
            form.lifts[index] = GoalForm.Lift(name: lift.0, weight: lift.1, reps: lift.2)
        }
    }
}

private func json(_ body: GoalBody?) throws -> NSDictionary {
    let data = try JSONEncoder().encode(try #require(body))
    return try #require(try JSONSerialization.jsonObject(with: data) as? NSDictionary)
}

private func metrics(_ body: GoalBody?, _ expected: String) throws {
    let sent = try #require(try json(body)["target_metrics"] as? NSDictionary)
    let wanted = try #require(try JSONSerialization.jsonObject(with: Data(expected.utf8)) as? NSDictionary)
    #expect(sent == wanted, "\(sent)")
}

@Suite struct GoalFormTests {
    @Test func marathonFinishTime() throws {
        let filled = form(.marathon) { $0.finishTime = "3:30:00" }
        try metrics(filled.body(context()), #"{"target_finish_time_s":12600}"#)
        let bad = form(.marathon) { $0.finishTime = "1:75:00" }
        #expect(bad.problems(context())[.finishTime] == ["Use h:mm:ss or mm:ss"])
        #expect(bad.body(context()) == nil)
    }

    @Test func finishTimeLimits() {
        let zero = form(.marathon) { $0.finishTime = "0:00" }
        #expect(zero.problems(context())[.finishTime] == ["Finish time must be at least 0:00:01"])
        let long = form(.marathon) { $0.finishTime = "48:00:01" }
        #expect(long.problems(context())[.finishTime] == ["Finish time must be at most 48:00:00"])
        #expect(form(.marathon) { $0.finishTime = "48:00:00" }.body(context()) != nil)
    }

    @Test func fieldsOfOtherTypesAndBlankRowsAreLeftOut() throws {
        let custom = form(.custom) {
            $0.finishTime = "9:99"
            $0.distanceText = "abc"
        }
        try metrics(custom.body(context()), "{}")
        try metrics(
            strength([0: ("Squat", "140", "5")]).body(context()),
            #"{"lifts":[{"exercise_name":"Squat","weight_kg":140,"reps":5}]}"#)
    }

    private func cycling(_ text: String, _ unit: DistanceUnit = .km) -> (GoalForm, [String]) {
        let filled = form(.cyclingEvent) { $0.distanceText = text }
        return (filled, filled.problems(context(.kg, unit))[.distanceKm])
    }

    @Test func cyclingDistance() throws {
        #expect(cycling("abc").1 == ["Enter the distance as a number"])
        #expect(cycling("0").1 == ["Distance must be more than 0"])
        #expect(cycling("-5").1 == ["Distance must be more than 0"])
        #expect(cycling("2001").1 == ["Distance must be at most 2,000 km"])
        #expect(cycling("2000.1").1 == ["Distance must be at most 2,000 km"])
        #expect(cycling("2000").1 == [])
        try metrics(cycling("160").0.body(context()), #"{"distance_km":160}"#)
        try metrics(cycling("99.7794").0.body(context()), #"{"distance_km":99.7794}"#)
        try metrics(cycling("").0.body(context()), "{}")
    }

    @Test func cyclingDistanceInMiles() throws {
        try metrics(cycling("62", .mi).0.body(context(.kg, .mi)), #"{"distance_km":99.779}"#)
        #expect(cycling("1242", .mi).1 == [])
        #expect(cycling("1243", .mi).1 == ["Distance must be at most 1,242 mi"])
        #expect(cycling("abc", .mi).1 == ["Enter the distance as a number"])
        #expect(cycling("0", .mi).1 == ["Distance must be more than 0"])
        #expect(cycling("-3", .mi).1 == ["Distance must be more than 0"])
    }

    private func problems(_ lifts: [Int: (String, String, String)], _ unit: WeightUnit = .kg) -> [GoalFormField: [String]] {
        strength(lifts).problems(context(unit)).fields
    }

    @Test func liftProblems() {
        #expect(problems([0: ("Squat", "", "5")]) == [.lift(0): ["Lift 1 (Squat): enter a weight"]])
        #expect(problems([1: ("", "100", "5")]) == [.lift(1): ["Lift 2: enter the exercise name"]])
        #expect(problems([0: ("Squat", "100", "")]) == [.lift(0): ["Lift 1 (Squat): enter the reps"]])
        #expect(
            problems([0: ("Squat", "heavy", "x")])[.lift(0)]
                == ["Lift 1 (Squat): weight must be a number", "Lift 1 (Squat): reps must be a number"])
        for reps in ["0", "101", "2.5"] {
            #expect(problems([0: ("Squat", "100", reps)])[.lift(0)] == ["Lift 1 (Squat): reps must be between 1 and 100"])
        }
        for weight in ["0", "-5"] {
            #expect(problems([0: ("Squat", weight, "5")])[.lift(0)] == ["Lift 1 (Squat): weight must be more than 0"])
        }
        #expect(
            problems([0: ("Squat", "100", "5"), 1: ("Deadlift", "2500", "1")], .lb)
                == [.lift(1): ["Lift 2 (Deadlift): weight must be at most 2,204 lb"]])
        #expect(problems([0: ("Deadlift", "1001", "1")])[.lift(0)] == ["Lift 1 (Deadlift): weight must be at most 1,000 kg"])
        #expect(
            problems([0: ("Squat", "", "5"), 2: ("Bench", "80", "")])
                == [.lift(0): ["Lift 1 (Squat): enter a weight"], .lift(2): ["Lift 3 (Bench): enter the reps"]])
    }

    @Test func pounds() throws {
        try metrics(
            strength([0: ("Squat", "225", "5")]).body(context(.lb)),
            #"{"lifts":[{"exercise_name":"Squat","weight_kg":102.06,"reps":5}]}"#)
    }

    @Test func nameAndDates() {
        let blank = form(.marathon) { $0.name = "  " }
        #expect(blank.problems(context())[.name] == ["Name is required"])
        let reversed = form(.marathon) {
            $0.startDate = day("2027-02-02")
            $0.targetDate = day("2027-02-01")
        }
        #expect(reversed.problems(context())[.startDate] == ["Start date must be on or before the target date."])
    }

    @Test func targetDateInThePast() {
        func problem(_ submitted: String?, stored: String?) -> [String] {
            let filled = form(.marathon) {
                $0.priority = .secondary
                $0.targetDate = submitted.map(day)
            }
            var checked = context()
            checked.storedTargetDate = stored.map(day)
            return filled.problems(checked)[.targetDate]
        }
        let past = ["Target date must be today or later."]
        #expect(problem("2026-12-03", stored: nil) == past)
        #expect(problem("2026-12-04", stored: nil) == [])
        #expect(problem(nil, stored: "2020-01-01") == [])
        #expect(problem("2027-01-01", stored: nil) == [])
        #expect(problem("2020-01-01", stored: "2020-01-01") == [])
        #expect(problem("2020-01-02", stored: "2020-01-01") == past)
        #expect(problem("2027-05-01", stored: "2020-01-01") == [])
    }

    @Test func primaryClashAndHint() {
        let other = PrimaryCandidate(id: UUID(), name: "Half", targetDate: day("2027-03-01"))
        let checked = context(primaries: [other])
        let now = form(.marathon)
        #expect(
            now.primaryHint(checked)
                == "Replaces Half as your primary goal now. To plan ahead instead, set a later start date.")
        #expect(now.body(checked) != nil)
        let later = form(.marathon) { $0.startDate = day("2027-03-02") }
        #expect(
            later.primaryHint(checked)
                == "Becomes your primary goal on Tue, Mar 2, 2027. Half stays primary until then.")
        let inside = form(.marathon) { $0.startDate = day("2027-01-01") }
        let message = "Half is your primary goal until Mon, Mar 1, 2027. Choose a start date after that."
        #expect(inside.primaryHint(checked) == message)
        #expect(inside.problems(checked)[.startDate] == [message])
        #expect(form(.marathon) { $0.priority = .secondary }.primaryHint(checked) == "")
        #expect(now.primaryHint(context()) == "")
    }

    @Test func onlyAnActiveGoalCanBecomePrimary() {
        var paused = context()
        paused.goalID = UUID()
        paused.storedStatus = .paused
        paused.storedPriority = .secondary
        #expect(!paused.offersPrimary)
        #expect(form(.marathon).problems(paused)[.priority] == ["Only an active goal can be primary. Resume it first."])
        paused.storedPriority = .primary
        #expect(paused.offersPrimary && form(.marathon).body(paused) != nil)
    }

    /// Every type, as the whole body of `GoalBody` in api.md.
    @Test func allNineTypes() throws {
        let expected: [(GoalType, String)] = [
            (.ironman, #"{"target_finish_time_s":3600}"#),
            (.halfIronman, #"{"target_finish_time_s":3600}"#),
            (.marathon, #"{"target_finish_time_s":3600}"#),
            (.halfMarathon, #"{"target_finish_time_s":3600}"#),
            (.fiveToTenK, #"{"distance":"10k","target_finish_time_s":3600}"#),
            (.cyclingEvent, #"{"distance_km":90,"target_finish_time_s":3600}"#),
            (.strength, #"{"lifts":[{"exercise_name":"Squat","weight_kg":100,"reps":3}]}"#),
            (.generalFitness, "{}"),
            (.custom, "{}"),
        ]
        #expect(expected.map(\.0) == GoalForm.types)
        for (type, target) in expected {
            let filled = form(type) {
                $0.name = " Race "
                $0.priority = .secondary
                $0.distance = .tenK
                $0.distanceText = "90"
                $0.finishTime = "1:00:00"
                $0.lifts[0] = GoalForm.Lift(name: "Squat", weight: "100", reps: "3")
                $0.notes = "  "
            }
            let whole = """
                {"name":"Race","priority":"secondary","start_date":null,"target_date":null,"notes":null,\
                "goal_type":"\(type.rawValue)","target_metrics":\(target)}
                """
            let wanted = try #require(
                try JSONSerialization.jsonObject(with: Data(whole.utf8)) as? NSDictionary)
            #expect(try json(filled.body(context())) == wanted, "\(type)")
        }
    }

    @Test func typingClearsThatFieldsMessage() {
        var filled = strength([0: ("Squat", "", "5")])
        filled.name = ""
        var problems = filled.problems(context())
        let before = filled
        filled.lifts[0].weight = "100"
        problems.clear(from: before, to: filled)
        #expect(problems.fields == [.name: ["Name is required"]])
    }
}

@Suite struct MilestoneFormTests {
    @Test func startsTodayOrOnAPassedGoalDate() {
        #expect(MilestoneForm(today: today, goalTargetDate: nil).date == today)
        #expect(MilestoneForm(today: today, goalTargetDate: day("2027-01-01")).date == today)
        #expect(MilestoneForm(today: today, goalTargetDate: day("2026-01-01")).date == day("2026-01-01"))
    }

    @Test func rules() {
        var filled = MilestoneForm(today: today, goalTargetDate: nil)
        #expect(filled.problems(goalTargetDate: nil) == [.name: "Name is required"])
        filled.name = " Long run "
        filled.notes = " "
        #expect(
            filled.body(goalTargetDate: day("2026-12-04"))
                == MilestoneBody(name: "Long run", date: today, kind: .milestone, notes: nil))
        #expect(
            filled.problems(goalTargetDate: day("2026-12-01"))
                == [.date: "Milestone date must be on or before the goal date (Tue, Dec 1, 2026)."])
    }
}
