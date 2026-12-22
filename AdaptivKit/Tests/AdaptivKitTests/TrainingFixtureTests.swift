import Foundation
import Testing
@testable import AdaptivKit

/// The recorded answers of the history, activity, exercise, record and session views.
@Suite struct TrainingFixtureTests {
    private func activity(_ name: String) throws -> ActivityViewData {
        try decodeFixture(ActivityViewData.self, name)
    }

    @Test func historyAndItsGarminLinks() throws {
        let history = try decodeFixture(HistoryViewData.self, "history")
        #expect(history.rows.count == 20)
        #expect(history.nextCursor != nil)
        #expect(history.rows == history.rows.sorted { $0.startedAt > $1.startedAt })
        let garmin = try decodeFixture(HistoryGarminViewData.self, "history-garmin")
        #expect(garmin.links.count == 12)
        #expect(Set(garmin.links.keys).isSubset(of: Set(history.rows.map(\.id))))
    }

    @Test func activityWithTrackAndLaps() throws {
        let view = try activity("activity-gps")
        let samples = try #require(view.samples)
        let count = samples.t.count
        #expect(count > 500)
        #expect([samples.hrBpm.count, samples.powerW.count, samples.cadence.count].allSatisfy { $0 == count })
        #expect([samples.speedMps.count, samples.altitudeM.count].allSatisfy { $0 == count })
        // The route has exactly the stored track's points.
        let stored = zip(try #require(samples.lat), try #require(samples.lon)).filter { $0 != nil && $1 != nil }
        #expect(RouteGeo(samples: samples)?.pointCount == stored.count)
        #expect(samples.laps?.count == 14)
        #expect(ActivityChart.series(t: samples.t, values: samples.powerW) == nil)
    }

    @Test func missingValuesStayMissing() throws {
        let noTrack = try activity("activity-no-gps")
        #expect(noTrack.samples == nil)
        #expect(noTrack.activity.avgHrBpm != nil)
        let noHeartRate = try activity("activity-no-hr")
        #expect(noHeartRate.activity.avgHrBpm == nil)
        #expect(noHeartRate.activity.distanceM == nil)
        #expect(noHeartRate.activity.extraMetrics.hrTimeInZones == [nil, nil, nil, nil, nil])
    }

    @Test func listsAndRecords() throws {
        let activities = try decodeFixture(ActivitiesViewData.self, "activities")
        #expect(activities.rows.count == 20)
        let library = try decodeFixture(ExercisesViewData.self, "exercises")
        #expect(library.exercises.contains { $0.archived })
        #expect(ExerciseText.sections(library.exercises).flatMap(\.exercises).count == library.exercises.count)
        let exercise = try decodeFixture(ExerciseDetailViewData.self, "exercise")
        #expect(!exercise.history.isEmpty)
        #expect(exercise.records?.isEmpty == false)
        let records = try decodeFixture(RecordsViewData.self, "records")
        #expect(!records.cardio.isEmpty)
        #expect(!records.strength.isEmpty)
    }

    @Test func finishedSessions() throws {
        func session(_ name: String) throws -> SessionViewData {
            try decodeFixture(SessionViewData.self, name)
        }
        guard case .finishedStrength(let strength) = try session("session-strength") else {
            Issue.record("not a finished strength session")
            return
        }
        #expect(strength.sets.count == 13)
        let cards = try #require(strength.comparison?.cards)
        #expect(!cards.isEmpty)
        // Each card is about one block of the session.
        #expect(Set(cards.compactMap { UUID(uuidString: $0.key) }) == Set(strength.blocks.map(\.id)))
        guard case .finishedCardio(let cardio) = try session("session-cardio"),
            case .matched(let matched) = cardio.reps
        else {
            Issue.record("not a finished cardio session with matched reps")
            return
        }
        #expect(matched.reps.count == 6)
        #expect(cardio.paceLine?.isEmpty == false)
        guard case .finishedCardio(let garmin) = try session("session-garmin") else {
            Issue.record("not a finished Garmin session")
            return
        }
        #expect(garmin.session.source == .known(.garmin))
        #expect(garmin.paceLine == nil)
        #expect(garmin.paceFlag == .known(.noSamples))
    }
}
