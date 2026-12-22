import Foundation
import Testing

@testable import AdaptivKit

@Suite struct HomeDecodingTests {
    @Test func recordedHome() throws {
        let home = try decodeHome(fixture("home"))
        #expect(home.today == CalendarDate("2026-12-22"))
        #expect(home.timezone == "America/New_York")
        #expect(home.weekStart == .monday)
        #expect(home.distanceUnit == .km)
        #expect(home.displayName == "Alex")
        #expect(home.keyNotice == nil)
        guard case .ok(let reading) = home.recovery else {
            Issue.record("Expected an ok recovery card")
            return
        }
        #expect(reading.sleepScore == .init(value: 75, qualifier: "fair"))
        #expect(reading.sleepDurationS == 26_220)
        #expect(reading.hrvMs == 63)
        #expect(reading.bodyBatteryAtWake == 47)
        #expect(reading.changes.hrv == -1.5625)
        #expect(home.night?.sleep?.times?.bed == "10:19 PM")
        #expect(home.night?.sleep?.stages.awakeS == 1740)
        #expect(home.night?.series.hrv == [58, nil, 57, 65, 65, 64, 63])
        #expect(home.night?.hrvBaseline == .init(low: 55, high: 71))
        #expect(home.night?.stress?.value == 34)
        #expect(home.garminSyncedAt == Instant("2026-12-22T16:08:44.272137+00:00"))
        #expect(home.underway == 0)
        #expect(home.todays.count == 2)
        let lift = try #require(home.todays.first)
        #expect(lift.id == UUID(uuidString: "40de002f-f8b4-4901-9dbc-ba43e5992124"))
        #expect(lift.scheduledTime == "06:30:00")
        #expect(lift.kind == .known(.strength))
        #expect(lift.sport == nil)
        #expect(lift.status == .known(.planned))
        #expect(lift.exerciseCount == 6)
        #expect(lift.exerciseNames?.first == "Bench Press")
        #expect(lift.strip == nil)
        let run = try #require(home.todays.last)
        #expect(run.sport == .known(.run))
        #expect(run.strip == [.init(kind: .known(.work), seconds: 3300)])
        #expect(run.plannedDistanceM == nil)
        #expect(home.replaceable.count == 2)
        #expect(home.generalNote == .init(count: 2, top: .known(.caution)))
        #expect(home.volume.swim.distanceM == 3400)
        // A real zero stays a zero, and a null stays nil.
        #expect(home.volume.run.distanceM == 0)
        #expect(home.volumePlannedM == .init(run: nil, bike: nil, swim: 3500))
        let goal = try #require(home.goal)
        #expect(goal.goalType == .known(.halfIronman))
        #expect(goal.priority == .known(.primary))
        #expect(goal.progress.daysToTarget == 68)
        #expect(goal.milestones.count == 4)
        #expect(goal.milestones.last?.kind == .known(.event))
        #expect(goal.distanceLabel == nil)
        #expect(goal.image.src == "/goals/half-ironman-default-v1.webp")
        #expect(goal.phases?.maxHours == 12.75)
        #expect(goal.phases?.groups.count == 5)
        #expect(goal.phases?.groups.last?.weeks.first?.hours == nil)
        #expect(goal.phases?.groups.first?.weeks.first?.state == .known(.past))
        #expect(home.otherGoals == 3)
    }

    /// Null and absent are both nil, never zero.
    @Test(arguments: [true, false]) func missingBlocks(sendNull: Bool) throws {
        let keys = [
            "displayName", "keyNotice", "recovery", "night", "garminSyncedAt", "underway",
            "generalNote", "activeSessionId", "volumePlannedM", "goal",
        ]
        let data = try edited("home") { object in
            for key in keys {
                if sendNull { object[key] = NSNull() } else { object[key] = nil }
            }
        }
        let home = try decodeHome(data)
        #expect(home.displayName == nil)
        #expect(home.keyNotice == nil)
        #expect(home.recovery == nil)
        #expect(home.night == nil)
        #expect(home.garminSyncedAt == nil)
        #expect(home.underway == nil)
        #expect(home.generalNote == nil)
        #expect(home.activeSessionId == nil)
        #expect(home.volumePlannedM == nil)
        #expect(home.goal == nil)
    }

    @Test(arguments: [true, false]) func missingValuesInsideBlocks(sendNull: Bool) throws {
        func drop(_ object: inout [String: Any], _ keys: [String]) {
            for key in keys {
                if sendNull { object[key] = NSNull() } else { object[key] = nil }
            }
        }
        let data = try edited("home") { object in
            edit(&object, "recovery") {
                drop(&$0, ["sleepScore", "hrvStatus", "sleepDuration_s", "hrv_ms", "bodyBatteryAtWake"])
                edit(&$0, "changes") { drop(&$0, ["sleep", "hrv", "bodyBattery"]) }
            }
            edit(&object, "night") {
                drop(&$0, ["sleep", "hrvBaseline", "batteryHigh", "rhrAvg7", "stress"])
            }
            editEach(&object, "todays") {
                drop(&$0, [
                    "scheduledTime", "plannedDurationS", "sport", "exerciseCount", "plannedDistanceM",
                    "exerciseNames", "startedAt", "exercisesDone", "strip",
                ])
            }
            edit(&object, "volume") { edit(&$0, "swim") { drop(&$0, ["distanceM"]) } }
            edit(&object, "goal") {
                drop(&$0, ["targetDate", "distanceLabel", "phases"])
                edit(&$0, "progress") { drop(&$0, ["daysToTarget"]) }
            }
        }
        let home = try decodeHome(data)
        guard case .ok(let reading) = home.recovery else {
            Issue.record("Expected an ok recovery card")
            return
        }
        #expect(reading.sleepScore == nil)
        #expect(reading.hrvStatus == nil)
        #expect(reading.sleepDurationS == nil)
        #expect(reading.hrvMs == nil)
        #expect(reading.bodyBatteryAtWake == nil)
        #expect(reading.changes == .init(sleep: nil, hrv: nil, bodyBattery: nil))
        #expect(home.night?.sleep == nil)
        #expect(home.night?.hrvBaseline == nil)
        #expect(home.night?.batteryHigh == nil)
        #expect(home.night?.rhrAvg7 == nil)
        #expect(home.night?.stress == nil)
        for workout in home.todays {
            #expect(workout.scheduledTime == nil)
            #expect(workout.plannedDurationS == nil)
            #expect(workout.sport == nil)
            #expect(workout.exerciseCount == nil)
            #expect(workout.plannedDistanceM == nil)
            #expect(workout.exerciseNames == nil)
            #expect(workout.startedAt == nil)
            #expect(workout.exercisesDone == nil)
            #expect(workout.strip == nil)
        }
        #expect(home.volume.swim.distanceM == nil)
        #expect(home.goal?.targetDate == nil)
        #expect(home.goal?.phases == nil)
        #expect(home.goal?.progress.daysToTarget == nil)
    }

    @Test func recoveryStatesStayApart() throws {
        func card(_ recovery: Any) throws -> RecoveryCard? {
            try decodeHome(edited("home") { $0["recovery"] = recovery }).recovery
        }
        #expect(try card(NSNull()) == nil)
        #expect(try card(["state": "no_data"]) == .noData)
        #expect(try card(["state": "calibrating"]) == .unrecognized("calibrating"))
        let stale = try card([
            "state": "stale", "wakeDate": "2026-12-19", "lastDataDate": "2026-12-19",
            "sleepScore": NSNull(), "hrvStatus": NSNull(), "sleepDuration_s": NSNull(),
            "hrv_ms": NSNull(), "bodyBatteryAtWake": NSNull(),
            "changes": ["sleep": NSNull(), "hrv": NSNull(), "bodyBattery": NSNull()],
        ])
        guard case .stale(let reading) = stale else {
            Issue.record("Expected a stale card")
            return
        }
        #expect(reading.hrvMs == nil)
        #expect(reading.lastDataDate == CalendarDate("2026-12-19"))
    }

    @Test func unknownEnumValuesKeepTheScreen() throws {
        let data = try edited("home") { object in
            object["keyNotice"] = ["state": "rotating", "message": "A notice"]
            editEach(&object, "todays") {
                $0["sport"] = "row"
                $0["kind"] = "mobility"
                $0["status"] = "moved"
                $0["strip"] = [["kind": "drill", "seconds": 60]]
            }
            edit(&object, "generalNote") { $0["top"] = "urgent" }
            edit(&object, "goal") {
                $0["goalType"] = "ultra"
                $0["priority"] = "tertiary"
                editEach(&$0, "milestones") { $0["kind"] = "camp" }
                edit(&$0, "phases") {
                    editEach(&$0, "groups") { editEach(&$0, "weeks") { $0["state"] = "skipped" } }
                }
            }
        }
        let home = try decodeHome(data)
        #expect(home.keyNotice?.state == .unknown("rotating"))
        #expect(home.todays.first?.sport == .unknown("row"))
        #expect(home.todays.first?.kind == .unknown("mobility"))
        #expect(home.todays.first?.status == .unknown("moved"))
        #expect(home.todays.first?.status.value == nil)
        #expect(home.todays.first?.strip?.first?.kind.rawValue == "drill")
        #expect(home.generalNote?.top == .unknown("urgent"))
        #expect(home.goal?.goalType == .unknown("ultra"))
        #expect(home.goal?.priority == .unknown("tertiary"))
        #expect(home.goal?.milestones.first?.kind == .unknown("camp"))
        #expect(home.goal?.phases?.groups.first?.weeks.first?.state == .unknown("skipped"))
    }

    @Test func unknownKeysAreIgnored() throws {
        let data = try edited("home") { object in
            object["added"] = ["later": true]
            editEach(&object, "todays") { $0["added"] = 1 }
            edit(&object, "recovery") { $0["added"] = "x" }
        }
        #expect(try decodeHome(data) == decodeHome(fixture("home")))
    }
}

@Suite struct SettingsDecodingTests {
    @Test func recordedSettings() throws {
        let settings = try decodeSettings(fixture("settings"))
        let profile = settings.profile
        #expect(profile.displayName == "Alex")
        #expect(profile.timezone == "America/New_York")
        #expect(profile.weightUnit == .kg)
        #expect(profile.distanceUnit == .km)
        #expect(profile.paceUnit == .km)
        #expect(profile.weekStart == .monday)
        #expect(profile.maxHrBpm == nil)
        #expect(profile.ftpW == nil)
        #expect(profile.cssSPer100m == nil)
        #expect(profile.runThresholdPaceSPerKm == nil)
        #expect(!profile.coachAutoApplyEnabled)
        #expect(profile.updatedAt == Instant("2026-12-22T16:22:44.446206+00:00"))
        #expect(settings.coachScopes.count == 4)
        #expect(settings.coachScopes.first == .known(.plansRequests))
        #expect(settings.tokens.count == 2)
        #expect(settings.tokens.first?.revokedAt == nil)
        #expect(settings.tokens.last?.lastUsedAt == nil)
        #expect(settings.weight.state == .known(.ok))
        #expect(settings.weight.latest == .init(date: CalendarDate("2026-12-22")!, kg: 77.3))
    }

    @Test func filledOptionalsAndUnknownValues() throws {
        let data = try edited("settings") { object in
            edit(&object, "profile") {
                $0["max_hr_bpm"] = 188
                $0["ftp_w"] = 240
                $0["css_s_per_100m"] = 101.5
                $0["run_threshold_pace_s_per_km"] = 285
                $0["added"] = true
            }
            object["coachScopes"] = ["plans:delete"]
            edit(&object, "weight") { $0["state"] = "syncing" }
        }
        let settings = try decodeSettings(data)
        #expect(settings.profile.maxHrBpm == 188)
        #expect(settings.profile.ftpW == 240)
        #expect(settings.profile.cssSPer100m == 101.5)
        #expect(settings.profile.runThresholdPaceSPerKm == 285)
        #expect(settings.coachScopes == [.unknown("plans:delete")])
        #expect(settings.weight.state == .unknown("syncing"))
    }

    @Test(arguments: [true, false]) func missingValues(sendNull: Bool) throws {
        let data = try edited("settings") { object in
            edit(&object, "profile") {
                for key in [
                    "display_name", "max_hr_bpm", "ftp_w", "css_s_per_100m", "run_threshold_pace_s_per_km",
                ] {
                    if sendNull { $0[key] = NSNull() } else { $0[key] = nil }
                }
            }
            edit(&object, "weight") {
                $0["state"] = "unavailable"
                if sendNull { $0["latest"] = NSNull() } else { $0["latest"] = nil }
            }
            object["tokens"] = [Any]()
        }
        let settings = try decodeSettings(data)
        #expect(settings.profile.displayName == nil)
        #expect(settings.profile.maxHrBpm == nil)
        #expect(settings.profile.ftpW == nil)
        #expect(settings.profile.cssSPer100m == nil)
        #expect(settings.profile.runThresholdPaceSPerKm == nil)
        #expect(settings.weight.state == .known(.unavailable))
        #expect(settings.weight.latest == nil)
        #expect(settings.tokens.isEmpty)
    }

    /// Guessing a unit would show wrong numbers, so it fails instead.
    @Test func unknownUnitFails() throws {
        let data = try edited("settings") { object in
            edit(&object, "profile") { $0["weight_unit"] = "stone" }
        }
        #expect(throws: DecodingError.self) { try decodeSettings(data) }
    }

    @Test func profileSummary() throws {
        let profile = try decodeSettings(fixture("settings")).profile
        let summary = ProfileSummary(profile: profile, email: "dev@adaptiv.test")
        #expect(summary.name == "Alex")
        #expect(summary.email == "dev@adaptiv.test")
        #expect(summary.unitsAndTimezone == "kg · km · America/New_York")

        let unnamed = try decodeSettings(
            edited("settings") { object in edit(&object, "profile") { $0["display_name"] = NSNull() } })
        let fallback = ProfileSummary(profile: unnamed.profile, email: "dev@adaptiv.test")
        #expect(fallback.name == "dev@adaptiv.test")
        #expect(fallback.email == nil)
    }

    @Test func typedEndpoints() async throws {
        let body = try fixture("settings")
        let home = try fixture("home")
        let harness = Harness { request in
            HTTPResponse(status: 200, data: request.url!.path.hasSuffix("/home") ? home : body)
        }
        #expect(try await harness.api.settings().profile.displayName == "Alex")
        #expect(try await harness.api.home().displayName == "Alex")
        let paths = await harness.transport.apiRequests.map { $0.url!.path }
        #expect(paths == ["/functions/v1/api/v1/views/settings", "/functions/v1/api/v1/views/home"])
    }
}
