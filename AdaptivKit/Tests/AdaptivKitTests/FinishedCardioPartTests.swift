import Foundation
import Testing

@testable import AdaptivKit

/// Plan against actual: the cases of the web app's `completedCardioStats` tests, with the actual values
/// as the server picks them.
@Suite struct CompletedCardioStatsTests {
    private func actuals(
        distance: (Double, String)? = nil, time: (Double, String)? = nil, hr: (Double, String)? = nil
    ) throws -> FinishedCardioView.Actuals {
        func value(_ picked: (Double, String)?) -> Any {
            picked.map { ["value": $0.0, "from": $0.1] as [String: Any] } ?? NSNull()
        }
        let object: [String: Any] = [
            "distance": value(distance), "time": value(time), "hr": value(hr), "pace": NSNull(),
        ]
        return try decoded(
            FinishedCardioView.Actuals.self, from: JSONSerialization.data(withJSONObject: object))
    }

    private func done(
        _ actuals: FinishedCardioView.Actuals, planDistance: String? = "10 km", planDuration: String? = "55:00"
    ) -> (stats: [DoneStat], caption: String?) {
        SessionText.completedCardioStats(
            sport: "run", actuals: actuals, planDistance: planDistance, planDuration: planDuration,
            distanceUnit: .km)
    }

    @Test func garminValuesOverThePlan() throws {
        let result = done(
            try actuals(distance: (10200, "Garmin"), time: (3288, "Garmin"), hr: (152.2, "Garmin")))
        #expect(
            result.stats == [
                DoneStat(label: "Distance", value: "10.2", unit: "km", sub: "plan 10"),
                DoneStat(label: "Time", value: "54:48", unit: "", sub: "plan 55:00"),
                DoneStat(label: "Avg HR", value: "152", unit: "", sub: "bpm · Garmin"),
            ])
        #expect(result.caption == "Actual values are from the linked Garmin activity.")
    }

    @Test func mixedSourcesAreNamed() throws {
        let result = done(
            try actuals(distance: (9500, "logged"), time: (3000, "Garmin"), hr: (150, "logged")),
            planDistance: nil, planDuration: nil)
        #expect(result.stats.map(\.value) == ["9.5", "50:00", "150"])
        #expect(result.stats.map(\.sub) == ["logged", "Garmin", "bpm · logged"])
        #expect(result.caption == "Actual values: distance logged, time Garmin, avg HR logged.")
        let logged = done(try actuals(time: (1800, "logged")))
        #expect(logged.stats[1] == DoneStat(label: "Time", value: "30:00", unit: "", sub: "plan 55:00"))
        #expect(logged.caption == "Actual values are as logged by you.")
    }

    @Test func missingIsADashNeverZero() throws {
        let result = done(try actuals(), planDistance: nil, planDuration: nil)
        #expect(result.stats.map(\.value) == ["—", "—", "—"])
        #expect(result.stats.map(\.sub) == ["not recorded", "not recorded", "not recorded"])
        #expect(result.caption == nil)
    }

    @Test func aPlanInAnotherUnitKeepsIt() throws {
        let result = done(try actuals(distance: (10200, "Garmin")), planDistance: "800 m")
        #expect(result.stats[0].sub == "plan 800 m")
    }
}

/// The words for a change to a cardio step: the cases of the web app's `describeStepChange` tests.
@Suite struct StepChangeTextTests {
    private func describe(_ json: String, _ unit: DistanceUnit = .km, sport: String = "run") throws -> String? {
        let details = try decoded(DeviationDetails.self, from: Data(json.utf8))
        return SessionText.describeStepChange(
            details, distanceUnit: unit, paceUnit: unit == .mi ? .mi : .km, sport: sport)
    }

    private func edited(_ type: String, _ fields: String, _ unit: DistanceUnit = .km) throws -> String? {
        try describe(#"{"change":"edited_step","step":{"step_type":"\#(type)"},"fields":\#(fields)}"#, unit)
    }

    @Test func removedAddedAndMoved() throws {
        func change(_ change: String, _ type: String, _ seconds: Int) throws -> String? {
            try describe(
                #"{"change":"\#(change)","step":{"step_type":"\#(type)","duration_s":\#(seconds),"distance_m":null}}"#)
        }
        #expect(try change("removed_step", "cooldown", 300) == "Removed Cool-down 5:00")
        #expect(try change("added_step", "cooldown", 600) == "Added Cool-down 10:00")
        #expect(try change("moved_step", "cooldown", 300) == "Moved Cool-down 5:00")
        #expect(try change("removed_step", "recovery", 90) == "Removed Recovery 1:30")
    }

    @Test func durationsDistancesAndRepeats() throws {
        #expect(try edited("active", #"{"duration_s":{"from":300,"to":480}}"#) == "Active: 5:00 → 8:00")
        #expect(try edited("active", #"{"distance_m":{"from":1200,"to":1500}}"#) == "Active: 1.2 km → 1.5 km")
        #expect(try edited("repeat", #"{"repeat_count":{"from":3,"to":4}}"#) == "Repeat: 3× → 4×")
        #expect(try edited("warmup", #"{"notes":{"from":"easy","to":"hard"}}"#) == "Warm-up: Notes changed")
        #expect(
            try edited("warmup", #"{"step_type":{"from":"warmup","to":"active"}}"#)
                == "Warm-up: Type Warm-up → Active")
        #expect(try edited("active", #"{"duration_s":{"from":null,"to":60}}"#) == "Active: none → 1:00")
    }

    // The database's order of the keys: shorter first.
    @Test func severalFields() throws {
        #expect(
            try edited("active", #"{"duration_s":{"from":60,"to":90},"notes":{"from":null,"to":"x"}}"#)
                == "Active: Notes changed; 1:00 → 1:30")
    }

    @Test func targetsUseThePaceUnit() throws {
        let zone = #"{"metric":"hr_zone","low":2,"high":3}"#
        let pace = #"{"metric":"pace_s_per_km","low":240,"high":255}"#
        let text = try edited("active", #"{"targets":{"from":[\#(pace)],"to":[\#(zone)]}}"#, .mi)
        #expect(text?.hasPrefix("Active: Targets Pace ") == true)
        #expect(text?.hasSuffix(" /mi → HR Zone 2–3") == true)
        let added = try edited("active", #"{"targets":{"from":[],"to":[\#(zone)]}}"#)
        #expect(added == "Active: Targets none → HR Zone 2–3")
    }

    @Test func milesAndSwims() throws {
        #expect(
            try edited("active", #"{"distance_m":{"from":1200,"to":1609.3}}"#, .mi) == "Active: 0.75 mi → 1.00 mi")
        let details = #"{"change":"removed_step","step":{"step_type":"active","duration_s":null,"distance_m":400}}"#
        #expect(try describe(details, .mi, sport: "swim") == "Removed Active 400 m")
        #expect(try describe(details, .mi) == "Removed Active 0.25 mi")
    }

    @Test(arguments: [
        "null", #""x""#, "{}", #"{"change":"removed_step"}"#, #"{"change":"removed_step","step":{}}"#,
        #"{"change":"nope","step":{"step_type":"active"}}"#,
        #"{"change":"edited_step","step":{"step_type":"active"}}"#,
        #"{"change":"edited_step","step":{"step_type":"active"},"fields":{"duration_s":5}}"#,
        #"{"change":"edited_step","step":{"step_type":"active"},"fields":{"bogus":{"from":1,"to":2}}}"#,
        #"{"change":"edited_step","step":{"step_type":"active"},"fields":{}}"#,
        #"{"change":"edited_step","step":{"step_type":"active"},"fields":{"targets":{"from":1,"to":[]}}}"#,
    ])
    func malformedDetailsGiveNil(_ json: String) throws {
        let deviation = #"{"id":"00000000-0000-4000-8000-00000000d001","kind":"other","details":\#(json)}"#
        let details = try decoded(Deviation.self, from: Data(deviation.utf8)).details
        #expect(SessionText.describeStepChange(details, distanceUnit: .km, paceUnit: .km, sport: "run") == nil)
    }
}

/// The cardio summary, chart and steps, and the muscles, built from the recorded sessions.
@Suite struct FinishedWorkoutPartTests {
    private func workout(_ data: Data) throws -> FinishedWorkout {
        guard case .finished(let workout) = FinishedWorkoutPage(try decoded(SessionViewData.self, from: data))
        else {
            Issue.record("Not finished")
            throw CancellationError()
        }
        return workout
    }

    private func cardio(_ data: Data) throws -> FinishedCardio {
        guard case .cardio(let part) = try workout(data).content else {
            Issue.record("Not cardio")
            throw CancellationError()
        }
        return part
    }

    @Test func recordedCardio() throws {
        let part = try cardio(try fixture("session-cardio"))
        #expect(part.summary.map(\.value) == ["10.35", "46:50", "148"])
        #expect(part.summary.map(\.sub) == ["Garmin", "plan 1:00:00", "bpm · Garmin"])
        #expect(part.summaryCaption == "Actual values are from the linked Garmin activity.")
        let structure = try #require(part.structure)
        #expect(structure.aside == "bars = plan · line = Garmin pace")
        #expect(structure.layout.bars.count == 14)
        #expect(structure.layout.height == 104)
        #expect(structure.line.count > 100)
        #expect(structure.line.allSatisfy { (0...structure.layout.width).contains($0.x) })
        #expect(structure.line.allSatisfy { (StructureChart.topPad...structure.layout.height).contains($0.y) })
        #expect(structure.lineLabel == "Line: Garmin pace, higher is faster.")
        #expect(structure.flag == nil)
        let steps = try #require(part.steps)
        #expect(steps.tree.map(\.stepType) == ["warmup", "repeat", "cooldown"])
        #expect(steps.tree[1].children.count == 2)
    }

    @Test(arguments: [
        ("not_linked", "Not linked to a Garmin activity"),
        ("not_confirmed", "Garmin activity match not confirmed yet"),
        ("no_samples", "No Garmin pace samples for this activity"),
    ])
    func paceFlags(_ flag: String, _ text: String) throws {
        let data = try edited("session-cardio") {
            $0["paceLine"] = NSNull()
            $0["paceFlag"] = flag
        }
        let structure = try #require(try cardio(data).structure)
        #expect(structure.flag == text)
        #expect(structure.aside == "bars = plan")
        #expect(structure.line.isEmpty)
        #expect(structure.lineLabel == nil)
        // A ride has no pace line to miss.
        let ride = try edited("session-cardio") {
            $0["paceLine"] = NSNull()
            $0["paceFlag"] = flag
            edit(&$0, "plan") { $0["sport"] = "bike" }
        }
        #expect(try cardio(ride).structure?.flag == nil)
    }

    @Test func editedStepsReplaceThePlans() throws {
        let data = try edited("session-cardio") {
            $0["doneSteps"] = [
                "edited": true,
                "steps": [
                    ["id": "added-2", "parent_step_id": "added-1", "position": 0, "step_type": "active",
                        "duration_s": 60, "targets": [Any]()],
                    ["id": "added-1", "position": 1, "step_type": "repeat", "repeat_count": 2, "targets": [Any]()],
                    ["id": "added-0", "position": 0, "step_type": "warmup", "duration_s": 300, "targets": [Any]()],
                ],
            ]
        }
        let part = try cardio(data)
        let structure = try #require(part.structure)
        #expect(structure.aside == "bars = your steps · line = Garmin pace")
        #expect(structure.layout.bars.count == 3)
        #expect(structure.layout.fromTotalCount == 0)
        #expect(part.steps?.tree.map(\.stepType) == ["warmup", "repeat"])
        #expect(part.steps?.tree.last?.children.count == 1)
        // The plan's figure stays the plan's.
        #expect(part.summary[1].sub == "plan 1:00:00")
    }

    @Test func withoutThePlan() throws {
        let data = try edited("session-cardio") {
            $0["planAt"] = NSNull()
            $0["doneSteps"] = ["edited": false, "steps": [Any]()]
        }
        let part = try cardio(data)
        #expect(part.summary.map(\.sub) == ["Garmin", "Garmin", "bpm · Garmin"])
        #expect(part.structure == nil)
        #expect(part.steps == nil)
    }

    @Test func stepChangesAndThePlansLink() throws {
        let data = try edited("session-cardio") {
            $0["deviations"] = [
                [
                    "id": "00000000-0000-4000-8000-00000000d001", "kind": "other",
                    "details": [
                        "change": "edited_step", "step": ["step_type": "recovery", "duration_s": 90],
                        "fields": ["duration_s": ["from": 90, "to": 120]],
                    ],
                ],
                ["id": "00000000-0000-4000-8000-00000000d002", "kind": "shortened_duration", "details": [:]],
            ]
        }
        let page = try workout(data)
        #expect(page.changes.map(\.label) == ["Recovery: 1:30 → 2:00", "Shortened duration"])
        #expect(page.plan?.linkLabel == "View planned workout")
        let general = try edited("session-cardio") {
            edit(&$0, "plan") { $0["template_id"] = "00000000-0000-4000-8000-00000000bbbb" }
        }
        #expect(try workout(general).plan?.linkLabel == "View general workout")
    }

    @Test func musclesWorked() throws {
        func muscles(_ data: Data) throws -> MuscleSummary {
            guard case .strength(let part) = try workout(data).content else {
                Issue.record("Not strength")
                throw CancellationError()
            }
            return part.muscles
        }
        let recorded = try muscles(try fixture("session-strength"))
        #expect(!recorded.isEmpty)
        #expect(recorded.rows.map(\.muscle) == [.calves, .quadriceps, .hamstrings, .glutes, .lowerBack])
        #expect(recorded.rows[0].detail == "3 primary · 10 secondary · 8")
        let none = try muscles(
            try edited("session-strength") {
                $0["muscles"] = ["rows": [Any](), "unknown": [Any](), "empty": true]
            })
        #expect(none.isEmpty)
        #expect(none.rows.isEmpty)
        let unknown = try muscles(
            try edited("session-strength") {
                $0["muscles"] = [
                    "rows": [["muscle": "wings", "primarySets": 1, "secondarySets": 0, "weighted": 1]],
                    "unknown": ["Sled Push"], "empty": false,
                ]
            })
        #expect(unknown.rows.isEmpty)
        #expect(unknown.unknown == ["Sled Push"])
    }
}
