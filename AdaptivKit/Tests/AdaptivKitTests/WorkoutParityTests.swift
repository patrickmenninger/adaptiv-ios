import Foundation
import Testing

@testable import AdaptivKit

/// The workout screen on the three recorded workouts says what the web app's own code says about them
/// (`workout-expected.json`, see the fixtures README).
struct WorkoutParityTests {
    private struct Row: Decodable, Equatable {
        let left: String
        let right: String
        let children: [Row]
    }

    private struct Stat: Decodable {
        let label: String
        let value: String
        let unit: String
        let note: String?
    }

    private struct Chart: Decodable {
        let summary: String
        let caption: String
    }

    private struct Axis: Decodable {
        let start: String?
        let mid: String?
        let end: String?
    }

    private struct Linked: Decodable {
        let sport: String
        let line: String
    }

    private struct Common: Decodable {
        let subtitle: String
        let revisionLine: String
        let sessions: [String]
        let history: [String]
        let deleteWarning: [String]
        let linked: Linked?
    }

    private struct Strength: Decodable {
        struct Stats: Decodable {
            let exercises: Int
            let sets: Int
            let volume: String
        }
        let stats: Stats
        let sets: [[String]]
        let rest: [String?]
        let muscles: [String]
        let unknownMuscles: [String]
    }

    private struct Cardio: Decodable {
        let stats: [Stat]
        let rows: [Row]
        let intervals: [String]
        /// x, width and height of each bar.
        let bars: [[Double]]
        let chart: Chart
        let axis: Axis
        let overlayNote: String
    }

    private func expected<T: Decodable>(_ type: T.Type, _ name: String) throws -> T {
        let all = try #require(
            try JSONSerialization.jsonObject(with: fixture("workout-expected")) as? [String: Any])
        let one = try #require(all[name])
        return try decoded(type, from: JSONSerialization.data(withJSONObject: one))
    }

    private func detail(_ name: String) throws -> WorkoutDetail {
        WorkoutDetail(try decodeFixture(WorkoutViewData.self, name))
    }

    @Test(arguments: ["workout-strength", "workout-cardio", "workout-completed"])
    func headerHistoryAndCards(name: String) throws {
        let want = try expected(Common.self, name)
        let got = try detail(name)
        #expect(got.subtitle == want.subtitle)
        #expect(got.revisionLine == want.revisionLine)
        #expect(got.sessions.map(\.date) == want.sessions)
        #expect(got.history == want.history)
        #expect(got.deleteWarning == want.deleteWarning)
        #expect(got.linked?.sport == want.linked?.sport)
        #expect(got.linked?.line == want.linked?.line)
    }

    @Test func strengthPlan() throws {
        let want = try expected(Strength.self, "workout-strength")
        let got = try detail("workout-strength")
        guard case .strength(let plan) = got.plan else {
            Issue.record("Not a strength plan")
            return
        }
        #expect(plan.stats.exercises == want.stats.exercises)
        #expect(plan.stats.sets == want.stats.sets)
        #expect(plan.stats.volume == want.stats.volume)
        #expect(plan.exercises.map(\.sets) == want.sets)
        #expect(plan.exercises.map(\.rest) == want.rest)
        #expect(plan.muscles.rows.map { "\(MuscleSummary.label($0.muscle)): \($0.detail)" } == want.muscles)
        #expect(plan.muscles.unknown == want.unknownMuscles)
    }

    @Test(arguments: ["workout-cardio", "workout-completed"])
    func cardioPlan(name: String) throws {
        let want = try expected(Cardio.self, name)
        let got = try detail(name)
        guard case .cardio(let plan) = got.plan else {
            Issue.record("Not a cardio plan")
            return
        }
        #expect(plan.stats.map(\.label) == want.stats.map(\.label))
        #expect(plan.stats.map(\.value) == want.stats.map(\.value))
        #expect(plan.stats.map(\.unit) == want.stats.map(\.unit))
        #expect(plan.stats.map(\.note) == want.stats.map(\.note))

        func row(_ step: StepNode) -> Row {
            if step.stepType == "repeat" {
                return Row(left: "Repeat × \(step.repeatCount ?? 0)", right: "", children: step.children.map(row))
            }
            let text = CardioPlan.rowText(
                step, sport: got.sport, distanceUnit: plan.distanceUnit, paceUnit: plan.paceUnit)
            return Row(left: text.left, right: text.right, children: [])
        }
        #expect(plan.tree.map(row) == want.rows)

        let view = try decodeFixture(WorkoutViewData.self, name)
        #expect(CardioPlan.intervals(view.workout.plannedCardioSteps).map(\.stepType) == want.intervals)
        #expect(plan.chart.bars.count == want.bars.count)
        for (bar, values) in zip(plan.chart.bars, want.bars) {
            #expect(abs(bar.x - values[0]) < 0.001)
            #expect(abs(bar.width - values[1]) < 0.001)
            #expect(abs(bar.height - values[2]) < 0.001)
        }
        #expect(StructureChart.summary(plan.chart) == want.chart.summary)
        #expect(StructureChart.caption(plan.chart) == want.chart.caption)
        #expect(plan.labels == .init(start: want.axis.start, middle: want.axis.mid, end: want.axis.end))
        #expect(plan.overlayNote == want.overlayNote)
    }

    @Test func statusAndActionsOfTheRecordedWorkouts() throws {
        let strength = try detail("workout-strength")
        #expect(strength.statusLabel == "Planned")
        #expect(strength.canStart)
        #expect(strength.actions == [.edit, .reschedule, .skip, .delete])
        let completed = try detail("workout-completed")
        #expect(completed.statusLabel == "Completed")
        #expect(!completed.canStart)
        #expect(completed.actions == [.delete])
        #expect(completed.sessions.map(\.status) == ["Completed"])
        #expect(completed.linked?.badge == "Confirmed")
    }
}
