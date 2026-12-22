import Foundation
import Testing

@testable import AdaptivKit

// Written by hand from api.md with made-up values. Each view is read once full and once with every
// nullable field null and every optional key absent.

private func read<T: Decodable>(_ type: T.Type, _ json: String) throws -> T {
    try decoded(type, from: Data(json.utf8))
}

private let id1 = "00000000-0000-4000-8000-000000000001"
private let id2 = "00000000-0000-4000-8000-000000000002"
private let uuid1 = UUID(uuidString: id1)!
private let uuid2 = UUID(uuidString: id2)!
private let at = "2026-03-04T06:30:00.123456+00:00"

private let activityFull = """
    {"id":"\(id1)","provider":"garmin","provider_activity_id":"123","raw_record_id":"\(id2)","sport":"running",
    "start_time":"\(at)","local_date":"2026-03-04","duration_s":1800.5,"moving_duration_s":1700,
    "distance_m":5000,"avg_hr_bpm":150,"max_hr_bpm":171,"avg_power_w":250,"normalized_power_w":260,
    "avg_cadence":170,"avg_speed_mps":2.8,"elevation_gain_m":40,"elevation_loss_m":38,"calories_kcal":300,
    "aerobic_te":3.1,"anaerobic_te":0,"training_load":80,
    "extra_metrics":{"activityName":"Made-up run","avg_cadence_field":"averageRunningCadenceInStepsPerMinute",
    "summarizedExerciseSets":[{"category":"SQUAT","reps":10,"sets":3,"volume":1},"odd",{"category":5,"reps":"x"}],
    "hrTimeInZone_1":10,"hrTimeInZone_5":0},
    "created_at":"\(at)","updated_at":"\(at)"}
    """

private let activityEmpty = """
    {"id":"\(id1)","provider":"garmin","provider_activity_id":"123","raw_record_id":"\(id2)","sport":null,
    "start_time":"\(at)","local_date":"2026-03-04","duration_s":null,"moving_duration_s":null,
    "distance_m":null,"avg_hr_bpm":null,"max_hr_bpm":null,"avg_power_w":null,"normalized_power_w":null,
    "avg_cadence":null,"avg_speed_mps":null,"elevation_gain_m":null,"elevation_loss_m":null,"calories_kcal":null,
    "aerobic_te":null,"anaerobic_te":null,"training_load":null,"extra_metrics":{},
    "created_at":"\(at)","updated_at":"\(at)"}
    """

private let samplesFull = """
    {"t_s":[0,1],"hr_bpm":[120,null],"power_w":[null,200],"cadence":[80,81],"speed_mps":[2.5,0],
    "altitude_m":[10,null],"lat":[1.5,null],"lon":[2.5,null],
    "laps":[{"index":0,"start":"\(at)","elapsedS":60,"timerS":59,"distanceM":200,"avgSpeedMps":3,
    "avgHrBpm":140,"maxHrBpm":150,"avgPowerW":200,"trigger":"manual","intensity":"active"},
    {"index":1,"start":null,"elapsedS":null,"timerS":null,"distanceM":null,"avgSpeedMps":null,"avgHrBpm":null,
    "maxHrBpm":null,"avgPowerW":null,"trigger":null,"intensity":null}]}
    """

@Suite struct HistoryDecodingTests {
    @Test func full() throws {
        let view = try read(
            HistoryViewData.self,
            """
            {"rows":[{"id":"\(id1)","kind":"cardio","status":"completed","source":"logged","started_at":"\(at)",
            "active_duration_s":600,"plan_title":"Made-up","sport":"run","set_count":0,"exercise_count":0,
            "deviation_count":2,"distance_m":1000.5,"duration_s":300}],
            "nextCursor":"abc","timezone":"UTC","distanceUnit":"km"}
            """)
        #expect(view.rows[0].id == uuid1)
        #expect(view.rows[0].distanceM == 1000.5)
        #expect(view.rows[0].deviationCount == 2)
        #expect(view.nextCursor == "abc")
    }

    @Test func missingValues() throws {
        let view = try read(
            HistoryViewData.self,
            """
            {"rows":[{"id":"\(id1)","kind":"strength","status":"abandoned","source":"garmin","started_at":"\(at)",
            "active_duration_s":null,"plan_title":null,"sport":null,"set_count":0,"exercise_count":0,
            "deviation_count":0,"distance_m":null,"duration_s":null}],
            "nextCursor":null,"timezone":"UTC","distanceUnit":"mi"}
            """)
        let row = view.rows[0]
        #expect(row.activeDurationS == nil && row.planTitle == nil && row.sport == nil)
        #expect(row.distanceM == nil && row.durationS == nil)
        #expect(view.nextCursor == nil)
    }

    @Test func garminLinks() throws {
        let view = try read(
            HistoryGarminViewData.self,
            """
            {"links":{"\(id1)":{"link_status":"confirmed","activity":{"id":"\(id2)","sport":"running",
            "start_time":"\(at)","duration_s":100,"distance_m":400,"avg_hr_bpm":130}},
            "\(id2)":{"link_status":"suggested","activity":{"id":"\(id1)","sport":null,"start_time":"\(at)",
            "duration_s":null,"distance_m":null,"avg_hr_bpm":null}}}}
            """)
        #expect(view.links[uuid1]?.activity.distanceM == 400)
        #expect(view.links[uuid2]?.activity.distanceM == nil)
        #expect(try read(HistoryGarminViewData.self, #"{"links":{}}"#).links.isEmpty)
    }

    @Test func aMalformedKeyFails() {
        #expect(throws: DecodingError.self) {
            _ = try read(
                HistoryGarminViewData.self,
                """
                {"links":{"not-an-id":{"link_status":"confirmed","activity":{"id":"\(id2)","sport":null,
                "start_time":"\(at)","duration_s":null,"distance_m":null,"avg_hr_bpm":null}}}}
                """)
        }
    }
}

@Suite struct ActivityDecodingTests {
    @Test func list() throws {
        let view = try read(
            ActivitiesViewData.self,
            """
            {"rows":[{"id":"\(id1)","start_time":"\(at)","sport":"running","duration_s":10,"distance_m":0,
            "avg_hr_bpm":100,"name":"Made-up"},
            {"id":"\(id2)","start_time":"\(at)","sport":null,"duration_s":null,"distance_m":null,
            "avg_hr_bpm":null,"name":null}],"nextCursor":null,"timezone":"UTC","distanceUnit":"km"}
            """)
        #expect(view.rows[0].distanceM == 0)
        #expect(view.rows[1].distanceM == nil && view.rows[1].name == nil && view.rows[1].sport == nil)
    }

    @Test func full() throws {
        let view = try read(
            ActivityViewData.self,
            """
            {"timezone":"UTC","units":{"distance":"km","pace":"mi"},"name":"Made-up run",
            "activity":\(activityFull),"samples":\(samplesFull),
            "link":{"id":"\(id1)","status":"suggested","link_source":"auto","match_score":0.5,"linked_by_sync":false,
            "session":{"id":"\(id2)","started_at":"\(at)","title":"S","source":"garmin"},
            "plan":{"id":"\(id1)","title":"P","scheduled_date":"2026-03-04","origin":"coach"}},
            "candidates":{"sessions":[{"id":"\(id1)","kind":"cardio","sport":"run","title":"S",
            "started_at":"\(at)","ended_at":"\(at)","local_date":"2026-03-04","planned_workout_id":"\(id2)"}],
            "plans":[{"id":"\(id2)","kind":"cardio","sport":"run","title":"P","scheduled_date":"2026-03-04",
            "scheduled_time":"06:30:00"}]},
            "replaceOptions":[{"id":"\(id1)","title":"R","kind":"strength","sport":null,"time":null}],
            "dismissed":false,"newRecords":[{"key":"run_5k","value":1300,"previous":1400}]}
            """)
        #expect(view.units.pace == .mi)
        #expect(view.activity.anaerobicTe == 0)
        #expect(view.activity.extraMetrics.hrTimeInZones == [10, nil, nil, nil, 0])
        let sets = try #require(view.activity.extraMetrics.summarizedExerciseSets)
        #expect(sets.count == 3)
        #expect(sets[0].category == "SQUAT" && sets[0].reps == 10 && sets[0].sets == 3)
        #expect(sets[1].category == nil && sets[2].category == nil && sets[2].reps == nil)
        let samples = try #require(view.samples)
        #expect(samples.hrBpm == [120, nil])
        #expect(samples.lat == [1.5, nil])
        #expect(samples.laps?.count == 2)
        #expect(samples.laps?[1].distanceM == nil)
        #expect(view.link?.session?.source == .known(.garmin))
        #expect(view.candidates.plans[0].scheduledTime == "06:30:00")
        #expect(view.newRecords?.first?.previous == 1400)
    }

    @Test func missingValues() throws {
        let view = try read(
            ActivityViewData.self,
            """
            {"timezone":"UTC","units":{"distance":"km","pace":"km"},"name":null,"activity":\(activityEmpty),
            "samples":null,"link":null,"candidates":{"sessions":[],"plans":[]},"replaceOptions":[],
            "dismissed":true,"newRecords":null}
            """)
        #expect(view.name == nil && view.samples == nil && view.link == nil && view.newRecords == nil)
        let activity = view.activity
        #expect(activity.distanceM == nil && activity.avgHrBpm == nil && activity.trainingLoad == nil)
        #expect(activity.extraMetrics.activityName == nil && activity.extraMetrics.summarizedExerciseSets == nil)
        #expect(activity.extraMetrics.hrTimeInZones == [nil, nil, nil, nil, nil])
    }

    @Test func samplesWithoutTrackOrLaps() throws {
        let samples = try read(
            ActivitySamples.self,
            """
            {"t_s":[0],"hr_bpm":[null],"power_w":[null],"cadence":[null],"speed_mps":[null],"altitude_m":[null],
            "laps":null}
            """)
        #expect(samples.lat == nil && samples.lon == nil && samples.laps == nil)
        #expect(RouteGeo(samples: samples) == nil)
    }
}

@Suite struct ExerciseAndRecordDecodingTests {
    private func exercise(_ full: Bool) -> String {
        full
            ? """
            {"id":"\(id1)","name":"Made-up press","category":"upper_push","equipment":"barbell",
            "default_rest_s":90,"instructions":"Press","archived":false,"fromCatalog":true,
            "primary_muscles":["chest"],"secondary_muscles":["triceps"]}
            """
            : """
            {"id":"\(id1)","name":"Made-up press","category":"other","equipment":null,"default_rest_s":null,
            "instructions":null,"archived":true,"fromCatalog":false,"primary_muscles":null,
            "secondary_muscles":null}
            """
    }

    @Test func exercises() throws {
        let view = try read(ExercisesViewData.self, "{\"exercises\":[\(exercise(true)),\(exercise(false))]}")
        #expect(view.exercises[0].primaryMuscles == [.known(.chest)])
        #expect(view.exercises[0].fromCatalog)
        #expect(view.exercises[1].primaryMuscles == nil && view.exercises[1].defaultRestS == nil)
        #expect(view.exercises[1].archived)
    }

    @Test func detail() throws {
        let view = try read(
            ExerciseDetailViewData.self,
            """
            {"exercise":\(exercise(true)),"unit":"lb","timezone":"UTC","history":[{"sessionId":"\(id2)",
            "startedAt":"\(at)","title":"Push","status":"completed",
            "sets":[{"reps":5,"weight_kg":60,"rpe":8}],"topSet":{"reps":5,"weight_kg":60,"rpe":8},
            "notes":["Good"]}],"nextCursor":"c","records":[{"exerciseId":"\(id1)","kind":"one_rep_max",
            "weightKg":100,"reps":1,"sessionId":"\(id2)","startedAt":"\(at)"}]}
            """)
        #expect(view.history[0].topSet == PlainSet(reps: 5, weightKg: 60, rpe: 8))
        #expect(view.records?.first?.kind == .known(.oneRepMax))
    }

    @Test func detailMissingValues() throws {
        let view = try read(
            ExerciseDetailViewData.self,
            """
            {"exercise":\(exercise(false)),"unit":"kg","timezone":"UTC","history":[{"sessionId":"\(id2)",
            "startedAt":"\(at)","title":"Push","status":"incomplete",
            "sets":[{"reps":0,"weight_kg":null,"rpe":null}],"topSet":null,"notes":[]}],
            "nextCursor":null,"records":null}
            """)
        #expect(view.history[0].sets[0].weightKg == nil)
        #expect(view.history[0].topSet == nil && view.records == nil && view.nextCursor == nil)
    }

    @Test func records() throws {
        let view = try read(
            RecordsViewData.self,
            """
            {"timezone":"UTC","weightUnit":"kg","recordsSince":"\(at)",
            "cardio":[{"key":"run_5k","value":1300,"activityId":"\(id1)","sessionId":null,"startedAt":"\(at)"},
            {"key":"row_2k","value":400,"activityId":null,"sessionId":"\(id2)","startedAt":"\(at)"}],
            "strength":[{"id":"\(id1)","name":"Made-up press","bests":[{"exerciseId":"\(id1)",
            "kind":"set_volume","weightKg":50,"reps":10,"sessionId":"\(id2)","startedAt":"\(at)"}]}]}
            """)
        #expect(view.cardio[0].sessionId == nil)
        #expect(view.cardio[1].key == .unknown("row_2k"))
        #expect(view.strength[0].bests[0].reps == 10)
        let empty = try read(
            RecordsViewData.self,
            #"{"timezone":"UTC","weightUnit":"lb","recordsSince":null,"cardio":[],"strength":[]}"#)
        #expect(empty.recordsSince == nil && empty.cardio.isEmpty)
    }
}

@Suite struct SessionDecodingTests {
    private func info(full: Bool, kind: String) -> String {
        full
            ? """
            {"id":"\(id1)","planned_workout_id":"\(id2)","kind":"\(kind)","source":"logged","status":"completed",
            "status_reason":"r","started_at":"\(at)","ended_at":"\(at)","active_duration_s":600,
            "plan_revision_used":2,"perceived_effort_rpe":7.5,"feeling":4,"fatigue":3,"pain_level":0,"notes":"n"}
            """
            : """
            {"id":"\(id1)","planned_workout_id":null,"kind":"\(kind)","source":"garmin","status":"incomplete",
            "status_reason":null,"started_at":"\(at)","ended_at":null,"active_duration_s":null,
            "plan_revision_used":null,"perceived_effort_rpe":null,"feeling":null,"fatigue":null,
            "pain_level":null,"notes":null}
            """
    }

    private let common = """
        "timezone":"UTC","units":{"weight":"kg","distance":"km","pace":"km"}
        """

    private let step = """
        {"id":"added-1","parent_step_id":null,"position":0,"step_type":"active","repeat_count":null,
        "duration_s":300,"distance_m":null,"targets":[{"metric":"rpe","low":5,"high":6}],"notes":null,
        "exercise_id":null}
        """

    private let planStep = """
        {"id":"\(id2)","parent_step_id":"\(id1)","step_type":"rest","repeat_count":null,"duration_s":null,
        "distance_m":100,"targets":[],"notes":"easy","exercise_id":"\(id1)"}
        """

    @Test func finishedStrength() throws {
        let view = try read(
            SessionViewData.self,
            """
            {"mode":"finished_strength",\(common),
            "deviations":[{"id":"\(id1)","kind":"removed_exercise","planned_exercise_id":"\(id2)",
            "planned_set_id":null,"planned_cardio_step_id":null,"reason":"sore",
            "details":{"replaced_by_exercise_id":"\(id1)","replacement_block_id":"\(id2)","other":[1]}}],
            "session":\(info(full: true, kind: "strength")),
            "plan":{"id":"\(id2)","title":"Push","sport":null,"template_id":"\(id1)",
            "planned_exercises":[{"id":"\(id1)","exercise_id":"\(id2)","planned_sets":[{"id":"\(id1)"}]}]},
            "planAt":{"source":"snapshot","workout":{"revision":1,"planned_duration_s":3600,
            "exercises":[{"id":"\(id1)","exercise_id":"\(id2)","rest_s":60,
            "sets":[{"id":"\(id1)","reps":5,"reps_max":8,"weight_kg":50,"rpe":7}]}],"steps":[]}},
            "exercises":[{"id":"\(id2)","name":"Made-up","category":"core","equipment":null,
            "primary_muscles":["abdominals"],"secondary_muscles":null}],
            "linkStatus":"confirmed","activity":\(activityFull),"samples":\(samplesFull),
            "recommendations":[],
            "blocks":[{"id":"\(id1)","exercise_id":"\(id2)","planned_exercise_id":"\(id1)","position":0,
            "superset_id":"\(id2)","notes":"n"}],
            "sets":[{"id":"\(id1)","session_exercise_id":"\(id1)","exercise_id":"\(id2)",
            "planned_exercise_id":"\(id1)","planned_set_id":"\(id1)","position":0,"reps":5,"weight_kg":50,"rpe":7,
            "completed_at":"\(at)"}],
            "comparison":{"cards":[{"key":"k","exercise_id":"\(id2)","planned_exercise_id":"\(id1)","planned":true,
            "removed":false,"removed_reason":"x","replaced_by":"\(id1)","replaces":"\(id2)",
            "rows":[{"planned":{"reps":5,"reps_max":8,"weight_kg":50,"rpe":7},
            "actual":{"reps":5,"weight_kg":50,"rpe":7},"status":"done","reason":"ok"}]}]},
            "totals":{"exercises_done":1,"volume_kg":250,
            "by_exercise":[{"exercise_id":"\(id2)","sets":1,"reps":5,"volume_kg":250}]},
            "muscles":{"rows":[{"muscle":"abdominals","primarySets":1,"secondarySets":0,"weighted":1}],
            "unknown":["Other"],"empty":false},
            "newRecords":[{"exerciseId":"\(id2)","kind":"set_volume","weightKg":50,"reps":5,
            "previous":{"weightKg":45,"reps":5}}]}
            """)
        guard case .finishedStrength(let finished) = view else {
            Issue.record("Not finished strength")
            return
        }
        #expect(finished.deviations[0].details.replacedByExerciseId == uuid1)
        #expect(finished.session.perceivedEffortRpe == 7.5)
        #expect(finished.planAt?.workout.exercises[0].sets[0].repsMax == 8)
        #expect(finished.comparison?.cards[0].rows[0].status == .known(.done))
        #expect(finished.totals?.byExercise[0].volumeKg == 250)
        #expect(finished.muscles.rows[0].muscle == .known(.abdominals))
        #expect(finished.newRecords?[0].previous == Lift(weightKg: 45, reps: 5))
        #expect(finished.sets[0].weightKg == 50)
    }

    @Test func finishedStrengthMissingValues() throws {
        let view = try read(
            SessionViewData.self,
            """
            {"mode":"finished_strength",\(common),
            "deviations":[{"id":"\(id1)","kind":"other","planned_exercise_id":null,"planned_set_id":null,
            "planned_cardio_step_id":null,"reason":null,"details":{}}],
            "session":\(info(full: false, kind: "strength")),"plan":null,"planAt":null,"exercises":[],
            "linkStatus":null,"activity":null,"samples":null,"recommendations":[],"blocks":[],
            "sets":[{"id":"\(id1)","session_exercise_id":"\(id1)","exercise_id":"\(id2)",
            "planned_exercise_id":null,"planned_set_id":null,"position":0,"reps":0,"weight_kg":null,"rpe":null,
            "completed_at":"\(at)"}],
            "comparison":{"cards":[{"key":"k","exercise_id":"\(id2)","planned_exercise_id":null,"planned":false,
            "removed":false,"removed_reason":null,"replaced_by":null,"replaces":null,
            "rows":[{"status":"extra"}]}]},
            "totals":null,"muscles":{"rows":[],"unknown":[],"empty":true},"newRecords":null}
            """)
        guard case .finishedStrength(let finished) = view else {
            Issue.record("Not finished strength")
            return
        }
        #expect(finished.plan == nil && finished.planAt == nil && finished.activity == nil)
        #expect(finished.totals == nil && finished.newRecords == nil && finished.linkStatus == nil)
        #expect(finished.session.endedAt == nil && finished.session.painLevel == nil)
        #expect(finished.sets[0].weightKg == nil)
        #expect(finished.deviations[0].details == DeviationDetails())
        let row = finished.comparison?.cards[0].rows[0]
        #expect(row?.planned == nil && row?.actual == nil && row?.reason == nil)
    }

    private func cardio(reps: String, full: Bool) -> String {
        """
        {"mode":"finished_cardio",\(common),"deviations":[],"session":\(info(full: full, kind: "cardio")),
        "plan":null,
        "planAt":\(full ? "{\"source\":\"current\",\"workout\":{\"revision\":1,\"exercises\":[],\"steps\":[\(planStep)]}}" : "null"),
        "exercises":[],"linkStatus":null,"activity":null,"samples":null,"recommendations":[],
        "results":\(full
            ? #"{"duration_s":600,"distance_m":2000,"avg_hr_bpm":140,"max_hr_bpm":160,"avg_power_w":200,"avg_cadence":85,"elevation_gain_m":12,"notes":"n"}"#
            : "null"),
        "doneSteps":{"steps":[\(full ? step : "")],"edited":\(full)},
        "actuals":\(full
            ? #"{"distance":{"value":2000,"from":"Garmin"},"time":{"value":600,"from":"logged"},"hr":{"value":140,"from":"Garmin"},"pace":{"seconds":300,"per":"km"}}"#
            : #"{"distance":null,"time":null,"hr":null,"pace":null}"#),
        "paceLine":\(full ? #"[{"t":0,"y":0.5}]"# : "null"),
        "paceFlag":\(full ? "null" : "\"not_linked\""),"reps":\(reps),"newRecords":\(full ? "[]" : "null")}
        """
    }

    private func finishedCardio(_ json: String) throws -> FinishedCardioView {
        guard case .finishedCardio(let finished) = try read(SessionViewData.self, json) else {
            throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "Not finished cardio"))
        }
        return finished
    }

    @Test func finishedCardioFull() throws {
        let matched = """
            {"status":"matched","how":"intensity","reps":[{"n":1,"lapIndex":2,"paceSPerKm":300,"hrBpm":150,
            "target":{"low":290,"high":310},"miss":false},{"n":2,"lapIndex":4,"paceSPerKm":null,"hrBpm":null,
            "target":null,"miss":null}],"targetLabel":{"low":290,"high":310},"fastestPace":300}
            """
        let view = try finishedCardio(cardio(reps: matched, full: true))
        #expect(view.results?.avgCadence == 85)
        #expect(view.doneSteps.steps[0].id == "added-1")
        #expect(view.planAt?.workout.steps[0].position == nil)
        #expect(view.planAt?.workout.plannedDurationS == nil)
        #expect(view.actuals.distance?.from == .known(.garmin))
        #expect(view.actuals.pace?.per == "km")
        #expect(view.paceLine?.count == 1)
        guard case .matched(let reps) = view.reps else {
            Issue.record("Not matched")
            return
        }
        #expect(reps.how == .known(.intensity))
        #expect(reps.reps[1].paceSPerKm == nil && reps.reps[1].miss == nil)
        #expect(reps.fastestPace == 300)
    }

    @Test func finishedCardioMissingValues() throws {
        let view = try finishedCardio(cardio(reps: #"{"status":"none"}"#, full: false))
        #expect(view.results == nil && view.planAt == nil && view.paceLine == nil && view.newRecords == nil)
        #expect(view.paceFlag == .known(.notLinked))
        #expect(view.actuals.distance == nil && view.actuals.pace == nil)
        #expect(view.reps == .nothing)
    }

    @Test(arguments: zip(["not-read", "no-match", "later"], [RepsResult.notRead, .noMatch, .unknown("later")]))
    func repsStatuses(status: String, expected: RepsResult) throws {
        #expect(try finishedCardio(cardio(reps: "{\"status\":\"\(status)\"}", full: false)).reps == expected)
    }

    @Test func stepChangeDetails() throws {
        let details = try read(
            DeviationDetails.self,
            """
            {"change":"edited_step","step":{"step_type":"active","duration_s":300,"distance_m":null},
            "fields":{"duration_s":{"from":300,"to":480},"notes":{"from":null,"to":"x"},
            "targets":{"from":[],"to":[{"metric":"rpe","low":5,"high":6}]},"odd":{"from":true,"to":{}}},
            "from_position":1,"to_position":"two"}
            """)
        #expect(details.change == .known(.editedStep))
        #expect(details.step?.durationS == 300 && details.step?.distanceM == nil)
        #expect(details.fields?["duration_s"]?.to == .number(480))
        #expect(details.fields?["notes"]?.from == .empty)
        #expect(details.fields?["notes"]?.to == .text("x"))
        #expect(details.fields?["targets"]?.from == .targets([]))
        #expect(details.fields?["odd"]?.from == .unreadable)
        #expect(details.fromPosition == 1 && details.toPosition == nil)
    }

    @Test(arguments: ["live_strength", "live_cardio"])
    func live(mode: String) throws {
        let json = """
            {"mode":"\(mode)","session":{"id":"\(id1)","kind":"cardio","status":"paused"},
            "plan":{"id":"\(id2)","title":"Made-up"}}
            """
        guard case .live(let summary) = try read(SessionViewData.self, json) else {
            Issue.record("Not live")
            return
        }
        #expect(summary.id == uuid1 && summary.status == .known(.paused) && summary.planTitle == "Made-up")
        let bare = """
            {"mode":"\(mode)","session":{"id":"\(id1)","kind":"cardio","status":"in_progress"},"plan":null}
            """
        guard case .live(let unplanned) = try read(SessionViewData.self, bare) else {
            Issue.record("Not live")
            return
        }
        #expect(unplanned.planTitle == nil)
    }

    @Test func unknownModeFails() {
        #expect(throws: DecodingError.self) { _ = try read(SessionViewData.self, #"{"mode":"live_yoga"}"#) }
    }
}
