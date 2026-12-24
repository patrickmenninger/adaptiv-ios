import Foundation
import Testing

@testable import AdaptivKit

/// The cases the recorded workouts do not have: statuses, missing values and unknown values.
struct WorkoutDetailTests {
    private func detail(
        _ name: String, _ change: (inout [String: Any]) -> Void
    ) throws -> WorkoutDetail {
        WorkoutDetail(try decoded(WorkoutViewData.self, from: edited(name, change)))
    }

    @Test func skippedAndReplaced() throws {
        let other = "00000000-0000-4000-8000-000000000001"
        for replaced in [false, true] {
            let got = try detail("workout-strength") { view in
                edit(&view, "workout") {
                    $0["status"] = "skipped"
                    $0["status_reason"] = "Ill"
                    $0["replaced_by_planned_workout_id"] = replaced ? other : nil
                    if !replaced { $0["replaced_by_planned_workout_id"] = NSNull() }
                }
                view["replaced"] = replaced
                view["menuActions"] = ["unskip", "delete", "something_new"]
                view["canStart"] = false
            }
            #expect(got.statusLabel == (replaced ? "Replaced" : "Skipped"))
            #expect(got.reason == "Ill")
            #expect(got.replacingWorkoutId == (replaced ? UUID(uuidString: other) : nil))
            #expect(got.actions == [.unskip, .delete])
        }
    }

    @Test(
        arguments: [
            ("planned", "Planned"), ("in_progress", "In progress"), ("completed", "Completed"),
            ("incomplete", "Incomplete"), ("something_new", "something_new"),
        ])
    func statusLabels(status: String, label: String) throws {
        let got = try detail("workout-strength") { view in edit(&view, "workout") { $0["status"] = status } }
        #expect(got.statusLabel == label)
    }

    @Test func headerNamesMovedAndUnplannedWorkouts() throws {
        let got = try detail("workout-strength") { view in
            edit(&view, "workout") {
                $0["scheduled_time"] = NSNull()
                $0["original_scheduled_date"] = "2026-12-20"
                $0["origin"] = "adhoc"
                $0["revision"] = 3
            }
        }
        #expect(got.subtitle == "Strength • 22 Dec 2026 • Unplanned")
        #expect(got.revisionLine == "Revision 3 · Originally scheduled 20 Dec 2026")
    }

    @Test func missingValuesStayMissing() throws {
        let got = try detail("workout-strength") { view in
            edit(&view, "workout") { workout in
                editEach(&workout, "planned_exercises") { exercise in
                    exercise["rest_s"] = NSNull()
                    editEach(&exercise, "planned_sets") {
                        $0["target_weight_kg"] = NSNull()
                        $0["target_reps"] = NSNull()
                        $0["target_reps_max"] = NSNull()
                        $0["target_rpe"] = NSNull()
                    }
                }
            }
            view["exercises"] = [[String: Any]]()
        }
        guard case .strength(let plan) = got.plan else {
            Issue.record("Not a strength plan")
            return
        }
        #expect(plan.stats.volume == "—")
        #expect(plan.exercises[0].name == "Unknown exercise")
        #expect(plan.exercises[0].exerciseId == nil)
        #expect(plan.exercises[0].tags == [])
        #expect(plan.exercises[0].rest == nil)
        #expect(plan.exercises[0].sets[0] == "No targets")
        #expect(plan.muscles.unknown == ["Unknown exercise"])
        #expect(plan.muscles.rows.isEmpty)
        #expect(!plan.muscles.isEmpty)
    }

    @Test func cardioWithNoStepsAndNoPlannedTime() throws {
        let got = try detail("workout-cardio") { view in
            edit(&view, "workout") {
                $0["planned_cardio_steps"] = [[String: Any]]()
                $0["planned_duration_s"] = NSNull()
            }
        }
        guard case .cardio(let plan) = got.plan else {
            Issue.record("Not a cardio plan")
            return
        }
        // Neither a distance nor a time, and never a zero of either.
        #expect(plan.stats.map(\.label) == ["Steps"])
        #expect(plan.stats[0].value == "0")
        #expect(plan.tree.isEmpty)
        #expect(plan.chart.bars.isEmpty)
    }

    @Test func garminValuesThatWereNotReportedAreLeftOut() throws {
        let got = try detail("workout-completed") { view in
            edit(&view, "linkedActivity") { linked in
                linked["link_status"] = "suggested"
                edit(&linked, "activity") {
                    $0["distance_m"] = 0
                    $0["duration_s"] = NSNull()
                    $0["avg_hr_bpm"] = NSNull()
                    $0["sport"] = NSNull()
                }
            }
        }
        #expect(got.linked?.line == "")
        #expect(got.linked?.sport == "Activity")
        #expect(got.linked?.badge == "Suggested")
    }

    @Test func historyAndRecommendations() throws {
        let workoutNote = { (number: Int, severity: String, date: Any) -> [String: Any] in
            [
                "id": "00000000-0000-4000-8000-00000000000\(number)",
                "report_id": "00000000-0000-4000-8000-0000000000ff", "planned_workout_id": NSNull(),
                "session_id": NSNull(), "date": date, "severity": severity, "topic": "training",
                "title": "Note \(number)", "body": "Body", "created_at": "2026-12-20T08:00:00Z",
            ]
        }
        let got = try detail("workout-strength") { view in
            view["timezone"] = "UTC"
            view["revisions"] = [
                [
                    "revision": 2, "created_at": "2026-12-03T18:30:00Z", "change_source": "coach_auto",
                    "reason": "Easier week",
                ]
            ]
            view["recommendations"] = [
                workoutNote(1, "info", "2026-12-01"), workoutNote(2, "important", NSNull()),
                workoutNote(3, "important", "2026-12-24"), workoutNote(4, "new_kind", "2026-12-01"),
                workoutNote(5, "caution", "2026-12-01"),
            ]
        }
        #expect(got.historyTitle == "Plan history (1 change)")
        #expect(got.history == ["Revision 2 · 3 Dec 2026, 6:30 PM · coach_auto · Easier week"])
        #expect(got.notes.map(\.title) == ["Note 3", "Note 2", "Note 5", "Note 1", "Note 4"])
        #expect(got.notes[0].severityLabel == "Important")
        #expect(got.notes[0].date == "24 Dec 2026")
        #expect(got.notes[1].date == nil)
        #expect(got.notes[4].severityLabel == "new_kind")
    }

    @Test func tagsAreCapitalizedAsCSSDoes() {
        #expect(WorkoutDetail.capitalizedWords("EZ curl bar") == "EZ Curl Bar")
        #expect(WorkoutDetail.capitalizedWords("Upper push") == "Upper Push")
        #expect(WorkoutDetail.categoryLabel("lower") == "Lower body")
    }
}

/// Ports of `workout-menu.test.ts` (`deleteWarning`).
struct DeleteWarningTests {
    private static let plan = "Its plan history goes too. This can't be undone."
    private static let day = "2026-11-03"

    private func warning(
        origin: String = "user", garmin: (Int, String?) = (0, nil), strength: (Int, Int, String?) = (0, 0, nil),
        cardio: (Int, String?) = (0, nil), linked: Int = 0
    ) throws -> [String] {
        func value(_ date: String?) -> Any { date ?? NSNull() as Any }
        let json: [String: Any] = [
            "origin": origin,
            "garmin": ["count": garmin.0, "latestDate": value(garmin.1)],
            "loggedStrength": ["count": strength.0, "setCount": strength.1, "latestDate": value(strength.2)],
            "loggedCardio": ["count": cardio.0, "latestDate": value(cardio.1)],
            "linkedActivities": linked,
        ]
        return WorkoutDetail.warning(
            try decoded(DeleteSummary.self, from: JSONSerialization.data(withJSONObject: json)))
    }

    @Test func nothingLogged() throws {
        #expect(try warning() == [Self.plan])
    }

    @Test func strengthSessions() throws {
        #expect(
            try warning(strength: (1, 12, Self.day))[1]
                == "Your logged session from 3 Nov 2026 and its 12 sets will be deleted too.")
        #expect(try warning(strength: (1, 1, Self.day))[1].contains("its 1 set will"))
        #expect(
            try warning(strength: (2, 9, Self.day))[1]
                == "Your 2 logged sessions and their 9 sets will be deleted too.")
        #expect(try warning(strength: (2, 1, Self.day))[1].contains("their 1 set will"))
    }

    @Test func garminSessions() throws {
        #expect(
            try warning(garmin: (1, Self.day))[1]
                == "The session recorded on Garmin (3 Nov 2026) will be removed and its Garmin activity unlinked. The activity itself is kept."
        )
        #expect(
            try warning(garmin: (3, Self.day))[1]
                == "The 3 sessions recorded on Garmin will be removed and their Garmin activities unlinked. The activities themselves are kept."
        )
    }

    @Test func cardioSessionsAndMissingDates() throws {
        #expect(try warning(cardio: (1, Self.day))[1] == "Your logged session from 3 Nov 2026 will be deleted too.")
        #expect(try warning(cardio: (2, Self.day))[1] == "Your 2 logged sessions will be deleted too.")
        #expect(try warning(cardio: (1, nil))[1] == "Your logged session will be deleted too.")
        #expect(try warning(garmin: (1, nil))[1].hasPrefix("The session recorded on Garmin will be removed"))
    }

    @Test func linkedActivities() throws {
        #expect(try warning(linked: 1)[1] == "Its Garmin activity will be unlinked and kept.")
        #expect(try warning(linked: 2)[1] == "Their 2 Garmin activities will be unlinked and kept.")
    }

    @Test func everythingInOrderWithTheCoachLast() throws {
        #expect(
            try warning(
                origin: "coach", garmin: (1, "2026-11-05"), strength: (1, 4, Self.day), cardio: (2, Self.day),
                linked: 1) == [
                    Self.plan,
                    "The session recorded on Garmin (5 Nov 2026) will be removed and its Garmin activity unlinked. The activity itself is kept.",
                    "Your logged session from 3 Nov 2026 and its 4 sets will be deleted too.",
                    "Your 2 logged sessions will be deleted too.",
                    "Its Garmin activity will be unlinked and kept.",
                    "Your coach planned this workout.",
                ])
    }

    @Test func thePlanAsThePageShowsIt() throws {
        let lift = WorkoutDetail(try decoded(WorkoutViewData.self, from: fixture("workout-strength")))
        guard case .strength(let strength) = lift.plan else { return #expect(Bool(false)) }
        let first = try #require(strength.exercises.first)
        #expect(first.cells.first == SetCell(reps: "6–8", weight: "77.5 kg", effort: "RPE 8"))
        #expect(first.exerciseId.flatMap { lift.last[$0] } == "80 kg × 6")
        #expect(lift.when == "Tuesday 22 December, 6:30 AM" && lift.stateLine == nil)
        #expect(strength.plannedTime == "1h 15m")

        let run = WorkoutDetail(try decoded(WorkoutViewData.self, from: fixture("workout-cardio")))
        guard case .cardio(let cardio) = run.plan else { return #expect(Bool(false)) }
        #expect(cardio.items.map(\.title) == ["Warm up", "Repeat", "Cool down"])
        let effort = try #require(cardio.items[1].children.first)
        #expect(cardio.items[1].rounds == 6)
        #expect(effort.amounts == [LabelledValue(value: "800", unit: "m", label: "distance")])
        #expect(effort.last == "Last time 4:21 /km")
        #expect(cardio.items[1].children.last?.amounts == [LabelledValue(value: "1:30", label: "time")])
        #expect(StepItem.target(PlanTarget(metric: .hrZone, low: 2, high: 2), paceUnit: .km).value == "Zone 2")
        #expect(StepItem.target(PlanTarget(metric: .paceSPerKm, low: 1000, high: 1050), paceUnit: .m100)
            == LabelledValue(value: "1:40–1:45", label: "pace per 100 m"))
    }
}
