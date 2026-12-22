import Foundation
import Testing

@testable import AdaptivKit

private func day(_ text: String) throws -> CalendarDate { try #require(CalendarDate(text)) }
private func id(_ text: String) throws -> UUID { try #require(UUID(uuidString: text)) }

@Suite struct GarminReviewDecodingTests {
    @Test func recorded() throws {
        let view = try decodeFixture(GarminReviewViewData.self, "garmin-review")
        #expect(view.today == (try day("2026-12-22")))
        #expect(view.items.count == 4)
        let run = view.items[0]
        #expect(run.sport == "running")
        #expect(run.distanceM == 3300)
        #expect(run.suggestion == nil)
        #expect(run.completeOptions.map(\.title) == ["Easy Run, Zone 2"])
        #expect(run.replaceOptions[0].sport == nil)
        #expect(run.replaceOptions[0].time == "06:30:00")
        #expect(view.items[2].suggestion?.kind == .known(.plan))
        #expect(view.items[3].suggestion?.kind == .known(.session))
    }

    @Test func missingValuesAreNil() throws {
        let data = try edited("garmin-review") { view in
            editFirst(&view, "items") { item in
                item["sport"] = NSNull()
                item["distanceM"] = NSNull()
                item["durationS"] = nil
                item["avgHrBpm"] = NSNull()
            }
        }
        let item = try decoded(GarminReviewViewData.self, from: data).items[0]
        #expect(item.sport == nil)
        #expect(item.distanceM == nil)
        #expect(item.durationS == nil)
        #expect(item.avgHrBpm == nil)
    }

    @Test func unknownValuesAreKept() throws {
        let data = try edited("garmin-review") { view in
            editFirst(&view, "items") { item in
                editFirst(&item, "completeOptions") { $0["kind"] = "yoga" }
            }
        }
        let item = try decoded(GarminReviewViewData.self, from: data).items[0]
        #expect(item.completeOptions[0].kind == .unknown("yoga"))
    }
}

@Suite struct CalendarDecodingTests {
    @Test func week() throws {
        let view = try decodeFixture(CalendarViewData.self, "calendar-week")
        #expect(view.view == .known(.week))
        #expect(view.from == (try day("2026-12-21")))
        #expect(view.to == (try day("2026-12-27")))
        #expect(view.entries.count == 12)
        #expect(view.insights == nil)
        #expect(view.nights.isEmpty)
        guard case .planned(let swim) = view.entries[0] else {
            Issue.record("Not planned")
            return
        }
        #expect(swim.title == "Swim, Endurance")
        #expect(swim.status == .known(.completed))
        #expect(swim.sessionId == (try id("15316bba-1fe5-4c46-b29c-7600d3c45357")))
        let done = try #require(view.done[swim.id])
        #expect(done.garmin)
        #expect(done.distanceM == 3400)
        #expect(view.done[try #require(swim.sessionId)] == done)
    }

    @Test func month() throws {
        let view = try decodeFixture(CalendarViewData.self, "calendar-month")
        #expect(view.view == .known(.month))
        #expect(view.nights.count == 14)
        let insights = try #require(view.insights)
        #expect(insights.effort.days.count == 35)
        #expect(insights.effort.days[0].kind == .known(.scored))
        #expect(insights.effort.days[0].score == 45)
        #expect(insights.effort.days[2].score == nil)
        #expect(insights.effort.days[2].level == nil)
        #expect(!insights.consistency.weeks.isEmpty)
        // A fraction, not a percentage.
        let consistency = insights.consistency
        #expect(consistency.percent == Double(consistency.doneTotal) / Double(consistency.dueTotal))
        #expect(view.entries.contains { if case .milestone = $0 { true } else { false } })
        #expect(view.entries.contains { if case .session = $0 { true } else { false } })
        #expect(view.entries.allSatisfy { $0.date != nil })
    }

    @Test func missingValuesAreNil() throws {
        let data = try edited("calendar-week") { view in
            view["insights"] = nil
            editFirst(&view, "entries") { entry in
                entry["time"] = NSNull()
                entry["durationS"] = nil
                entry["sessionId"] = NSNull()
            }
            view["done"] = ["5f9a4015-9f81-42e9-8d53-1a6f5e48e59d": ["garmin": false]]
        }
        let view = try decoded(CalendarViewData.self, from: data)
        guard case .planned(let entry) = view.entries[0] else {
            Issue.record("Not planned")
            return
        }
        #expect(entry.time == nil)
        #expect(entry.durationS == nil)
        #expect(entry.sessionId == nil)
        let done = try #require(view.done[entry.id])
        #expect(done.durationS == nil)
        #expect(done.distanceM == nil)
        #expect(done.avgHrBpm == nil)
    }

    @Test func unknownEntryTypeDoesNotFailTheRest() throws {
        let data = try edited("calendar-week") { view in
            editFirst(&view, "entries") { entry in
                entry = ["type": "weigh_in", "date": "2026-12-21", "kg": 70]
            }
        }
        let view = try decoded(CalendarViewData.self, from: data)
        #expect(view.entries.count == 12)
        #expect(view.entries[0] == .unrecognized(type: "weigh_in", date: try day("2026-12-21")))
        #expect(view.entries[1].date != nil)
    }

    @Test func unknownStatusIsKept() throws {
        let data = try edited("calendar-week") { view in
            editFirst(&view, "entries") { $0["status"] = "postponed" }
        }
        guard case .planned(let entry) = try decoded(CalendarViewData.self, from: data).entries[0] else {
            Issue.record("Not planned")
            return
        }
        #expect(entry.status == .unknown("postponed"))
    }
}

@Suite struct PlanningDecodingTests {
    @Test func planning() throws {
        let view = try decodeFixture(PlanningViewData.self, "planning")
        #expect(view.units.weight == .kg)
        #expect(view.goals.count == 4)
        #expect(view.allGoals.count == 5)
        let squat = view.exercises[0]
        #expect(squat.name == "Back Squat")
        #expect(squat.defaultRestS == 180)
        #expect(squat.primaryMuscles == [.known(.quadriceps)])
        #expect(squat.archivedAt == nil)
        let fly = try #require(view.exercises.first { $0.name == "Parity Archived Fly" })
        #expect(fly.defaultRestS == nil)
        #expect(fly.primaryMuscles == nil)
        #expect(fly.catalogId == nil)
        #expect(fly.archivedAt != nil)
    }

    @Test func planningUnknownMuscle() throws {
        let data = try edited("planning") { view in
            editFirst(&view, "exercises") { $0["primary_muscles"] = ["tail"] }
        }
        #expect(try decoded(PlanningViewData.self, from: data).exercises[0].primaryMuscles == [.unknown("tail")])
    }

    @Test func catalog() throws {
        let view = try decodeFixture(CatalogViewData.self, "catalog")
        #expect(view.items.count == 40)
        #expect(view.items[0].name == "3/4 Sit-Up")
        #expect(view.items[0].category == .known(.core))
    }

    @Test func catalogMissingAndUnknown() throws {
        let data = try edited("catalog") { view in
            editFirst(&view, "items") {
                $0["equipment"] = NSNull()
                $0["category"] = "grip"
            }
        }
        let item = try decoded(CatalogViewData.self, from: data).items[0]
        #expect(item.equipment == nil)
        #expect(item.category == .unknown("grip"))
    }

    @Test func assignConflicts() throws {
        let view = try decodeFixture(AssignConflictsViewData.self, "assign-conflicts")
        #expect(view.days.map(\.date.description) == ["2026-12-22", "2026-12-23", "2026-12-24"])
        #expect(view.days[0].workouts.count == 2)
        #expect(view.days[0].workouts[0].scheduledTime == "06:30:00")
        #expect(view.days[0].workouts[0].sport == nil)
    }

    @Test func assignConflictsMissingAndUnknown() throws {
        let data = try edited("assign-conflicts") { view in
            editFirst(&view, "days") { day in
                editFirst(&day, "workouts") {
                    $0["scheduled_time"] = NSNull()
                    $0["sport"] = "row"
                }
            }
        }
        let workout = try decoded(AssignConflictsViewData.self, from: data).days[0].workouts[0]
        #expect(workout.scheduledTime == nil)
        #expect(workout.sport == .unknown("row"))
    }

    @Test func activeSessionNone() throws {
        #expect(try decodeFixture(ActiveSessionViewData.self, "active-session").session == nil)
    }

    /// The seed has no running session, so one is made here.
    @Test func activeSessionRunning() throws {
        let data = try edited("active-session") {
            $0["session"] = [
                "id": "5eed0000-0000-4000-8000-000000000099", "status": "paused", "kind": "cardio",
                "title": NSNull(), "sport": NSNull(),
                "events": [
                    ["event": "start", "at": "2026-12-22T10:00:00+00:00"],
                    ["event": "lap", "at": "2026-12-22T10:05:00.5Z"],
                ],
            ]
        }
        let session = try #require(try decoded(ActiveSessionViewData.self, from: data).session)
        #expect(session.status == .known(.paused))
        #expect(session.title == nil)
        #expect(session.sport == nil)
        #expect(session.events.map(\.event) == [.known(.start), .unknown("lap")])
    }
}

@Suite struct WorkoutDecodingTests {
    @Test func strength() throws {
        let view = try decodeFixture(WorkoutViewData.self, "workout-strength")
        let workout = view.workout
        #expect(workout.kind == .known(.strength))
        #expect(workout.sport == nil)
        #expect(workout.revision == 1)
        #expect(workout.plannedCardioSteps.isEmpty)
        #expect(workout.plannedExercises.count >= 4)
        #expect(workout.plannedExercises[0].plannedSets[0].targetWeightKg == 77.5)
        #expect(workout.plannedExercises[2].plannedSets[0].targetWeightKg == nil)
        #expect(view.exercises.count == 6)
        #expect(view.phaseName == .known(.build))
        #expect(view.linkedActivity == nil)
        #expect(view.activeSession == nil)
        #expect(view.templateTitle == nil)
        #expect(view.canStart)
        #expect(view.menuActions == [.known(.edit), .known(.reschedule), .known(.skip), .known(.delete)])
        #expect(view.deleteSummary.garmin.latestDate == nil)
    }

    @Test func cardioWithRepeat() throws {
        let workout = try decodeFixture(WorkoutViewData.self, "workout-cardio").workout
        #expect(workout.sport == .known(.run))
        let steps = workout.plannedCardioSteps
        let repeats = try #require(steps.first { $0.stepType == .known(.repeat) })
        #expect(repeats.repeatCount == 6)
        #expect(repeats.durationS == nil)
        #expect(repeats.distanceM == nil)
        #expect(steps.filter { $0.parentStepId == repeats.id }.map(\.position) == [0, 1])
        #expect(steps[0].distanceM == 2000)
        #expect(steps[0].durationS == nil)
        #expect(steps[0].targets == [CardioTarget(metric: .known(.hrZone), low: 2, high: 2)])
    }

    @Test func completedWithLinkedActivity() throws {
        let view = try decodeFixture(WorkoutViewData.self, "workout-completed")
        let linked = try #require(view.linkedActivity)
        #expect(linked.linkStatus == .known(.confirmed))
        #expect(linked.activity.sport == "lap_swimming")
        #expect(linked.activity.distanceM == 3400)
        #expect(view.sessions.map(\.source) == [.known(.logged)])
        #expect(view.deleteSummary.loggedCardio.latestDate == (try day("2026-12-21")))
        #expect(view.deleteSummary.linkedActivities == 1)
        #expect(!view.canStart)
    }

    /// The seed has no revisions or coach notes on these, so they are made here.
    @Test func revisionsRecommendationsAndUnknownValues() throws {
        let data = try edited("workout-completed") { view in
            view["revisions"] = [
                ["revision": 2, "created_at": "2026-12-20T10:00:00.123456+00:00", "change_source": "robot",
                    "reason": NSNull()]
            ]
            view["recommendations"] = [
                [
                    "id": "5eed0000-0000-4000-8000-0000000000aa",
                    "report_id": "5eed0000-0000-4000-8000-0000000000ab",
                    "planned_workout_id": NSNull(), "session_id": NSNull(), "date": NSNull(),
                    "severity": "urgent", "topic": "training", "title": "t", "body": "b",
                    "created_at": "2026-12-20T10:00:00Z",
                ]
            ]
            view["menuActions"] = ["delete", "share"]
            view["phaseName"] = NSNull()
            view["goal"] = NSNull()
            edit(&view, "linkedActivity") { link in
                edit(&link, "activity") {
                    $0["distance_m"] = NSNull()
                    $0["avg_hr_bpm"] = nil
                }
            }
        }
        let view = try decoded(WorkoutViewData.self, from: data)
        #expect(view.revisions[0].changeSource == .unknown("robot"))
        #expect(view.revisions[0].reason == nil)
        #expect(view.recommendations[0].severity == .unknown("urgent"))
        #expect(view.recommendations[0].date == nil)
        #expect(view.recommendations[0].plannedWorkoutId == nil)
        #expect(view.menuActions == [.known(.delete), .unknown("share")])
        #expect(view.phaseName == nil)
        #expect(view.goal == nil)
        #expect(view.linkedActivity?.activity.distanceM == nil)
        #expect(view.linkedActivity?.activity.avgHrBpm == nil)
    }
}

@Suite struct TemplateDecodingTests {
    @Test func list() throws {
        let view = try decodeFixture(TemplatesViewData.self, "templates")
        #expect(view.templates.count == 4)
        #expect(view.templates[0].archivedAt != nil)
        #expect(view.templates[3].archivedAt == nil)
        #expect(view.templates[3].sport == nil)
        #expect(view.templates[3].summary == "2 exercises")
    }

    @Test func listUnknownKindAndAbsentValues() throws {
        let data = try edited("templates") { view in
            editFirst(&view, "templates") {
                $0["kind"] = "yoga"
                $0["sport"] = nil
                $0["archived_at"] = nil
            }
        }
        let item = try decoded(TemplatesViewData.self, from: data).templates[0]
        #expect(item.kind == .unknown("yoga"))
        #expect(item.sport == nil)
        #expect(item.archivedAt == nil)
    }

    @Test func strengthDetail() throws {
        let view = try decodeFixture(TemplateDetailViewData.self, "template-strength")
        #expect(view.template.title == "Parity Push Day")
        let draft = view.template.payload
        #expect(draft.instructions == "Fictional template.")
        #expect(draft.plannedDurationS == nil)
        guard case .strength(let exercises) = draft.content else {
            Issue.record("Not strength")
            return
        }
        #expect(exercises.count == 2)
        #expect(exercises[0].restS == 150)
        #expect(exercises[1].restS == nil)
        #expect(exercises[0].sets[0].targetRepsMax == 8)
        #expect(exercises[0].sets[1].targetRpe == nil)
        #expect(exercises[1].sets[0].targetWeightKg == nil)
        #expect(view.exercises.map(\.name) == ["Bench Press", "Pull-ups"])
        #expect(view.upcoming[0].scheduledTime == "07:00:00")
        #expect(view.sessions[0].setCount == 3)
        #expect(view.sessions[0].distanceM == nil)
        #expect(view.nextCursor == nil)
        #expect(!view.hasActiveSession)
    }

    @Test func cardioDetail() throws {
        let view = try decodeFixture(TemplateDetailViewData.self, "template-cardio")
        guard case .cardio(let sport, let steps) = view.template.payload.content else {
            Issue.record("Not cardio")
            return
        }
        #expect(sport == .known(.run))
        #expect(steps.count == 3)
        #expect(steps[1].isRepeat)
        #expect(steps[1].repeatCount == 3)
        #expect(steps[1].children.count == 2)
        #expect(steps[1].children[1].targets.isEmpty)
        #expect(view.sessions[0].cardioDurationS == 1200)
        #expect(view.sessions[0].setCount == nil)
    }

    @Test func detailUnknownStepTypeSurvives() throws {
        let data = try edited("template-cardio") { view in
            edit(&view, "template") { template in
                edit(&template, "payload") { payload in
                    editFirst(&payload, "steps") { $0["step_type"] = "drill" }
                }
            }
        }
        let view = try decoded(TemplateDetailViewData.self, from: data)
        guard case .cardio(_, let steps) = view.template.payload.content else {
            Issue.record("Not cardio")
            return
        }
        #expect(steps[0].stepType == .unknown("drill"))
    }
}

/// Rule P34-2 and decision A2-4. `ViewCache` only accepts `CacheableView` types, so a type that does
/// not conform cannot be written to the device.
@Suite struct UncacheableViewTests {
    @Test func garminAndDetailViewsCannotBeStored() {
        let types: [Any.Type] = [
            CalendarViewData.self, GarminReviewViewData.self, WorkoutViewData.self, TemplateDetailViewData.self,
            ActiveSessionViewData.self,
        ]
        for type in types {
            #expect(!(type is any CacheableView.Type), "\(type) must not be cacheable")
        }
        // The check itself can see a conformance.
        let home: Any.Type = HomeViewData.self
        #expect(home is any CacheableView.Type)
    }
}
