import Foundation
import Testing

@testable import AdaptivKit

struct FinishedGraphsTests {
    private func finished(_ name: String) throws -> FinishedWorkout {
        guard case .finished(let workout) = FinishedWorkoutPage(try decodeFixture(SessionViewData.self, name)) else {
            throw CocoaError(.coderInvalidValue)
        }
        return workout
    }

    @Test func liftingAgainstTheLastTimes() throws {
        guard case .strength(let strength) = try finished("session-strength").content else {
            return #expect(Bool(false))
        }
        let volume = try #require(strength.insights.volume)
        #expect(volume.period == "last 6 times" && volume.columns.count == 6)
        #expect(volume.change?.hasSuffix("less than last time") == true)
        #expect(volume.columns.map(\.height).max() == 1 && volume.columns.last?.isLast == true)
        #expect(strength.insights.byExercise.first?.part == 1)
        let first = try #require(strength.units.first?.exercises.first)
        #expect(first.rows.first?.cell != nil && first.rows.first?.actualLines.isEmpty == false)
    }

    @Test func cardioAgainstTheLastTimes() throws {
        guard case .cardio(let cardio) = try finished("session-cardio").content else { return #expect(Bool(false)) }
        let efforts = try #require(cardio.graphs.efforts)
        #expect(efforts.value == "4:18" && efforts.unit == "/km" && efforts.change == "3 s faster than last time")
        // Faster is higher.
        #expect(efforts.isLine && efforts.columns.last?.height == 1 && efforts.columns.first?.height == 0)
        #expect(cardio.graphs.best.map(\.isNew) == [true, false])
        #expect(cardio.graphs.distance?.columns.last?.label == "Now")
    }

    @Test func recordsWithAScreenOfTheirOwn() throws {
        let bench = UUID()
        func lift(_ kind: StrengthKind, _ kg: Double, _ before: Double?) -> NewStrengthRecord {
            NewStrengthRecord(
                exerciseId: bench, kind: .known(kind), weightKg: kg, reps: 1,
                previous: before.map { Lift(weightKg: $0, reps: 1) })
        }
        let lifts = RecordMoment.all(
            [lift(.oneRepMax, 102.5, 100), lift(.setVolume, 80, 75)], nameOf: { _ in "Bench press" }, unit: .kg)
        #expect(lifts.count == 1)
        #expect(lifts[0].gain == "2.5 kg more" && lifts[0].previous == "Your best was 100 kg")
        #expect(lifts[0].text(101.24) == "101 kg" && lifts[0].text(lifts[0].to) == "102.5 kg")

        let runs = RecordMoment.all([
            NewCardioRecord(key: .known(.run5k), value: 1532, previous: 1570),
            NewCardioRecord(key: .known(.run10k), value: 3214, previous: nil),
        ])
        #expect(runs[0].gain == "38 seconds faster" && runs[0].text(1532) == "25:32")
        #expect(runs[1].gain.hasPrefix("Your first") && runs[1].previous == nil && runs[1].from == runs[1].to)
    }

    @Test func timeLeftAndShortNames() {
        let step = Interval(
            key: "a:2", stepType: "active", durationS: 600, distanceM: nil, notes: nil,
            targets: [PlanTarget(metric: .paceSPerKm, low: 290, high: 300)], round: 2, rounds: 3, movement: nil)
        #expect(LiveSteps.shortName(step) == "Active 2")
        #expect(LiveSteps.shortDetail(step, unit: .km, paceUnit: .km, sport: "run") == "10 min, 4:50–5:00")
    }
}
