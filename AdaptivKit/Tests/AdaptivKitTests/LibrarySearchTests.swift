import Foundation
import Testing

@testable import AdaptivKit

struct LibrarySearchTests {
    private func views() throws -> (TemplatesViewData, ExercisesViewData) {
        (
            try decoded(TemplatesViewData.self, from: fixture("templates")),
            try decoded(ExercisesViewData.self, from: fixture("exercises"))
        )
    }

    @Test func filtersAndSearch() throws {
        let (workouts, exercises) = try views()
        var search = LibrarySearch()
        let live = workouts.templates.filter { $0.archivedAt == nil }
        #expect(search.workouts(workouts).count == live.count)
        search.workoutFilter = .archived
        #expect(search.workouts(workouts).count == workouts.templates.count - live.count)
        search.workoutFilter = .run
        #expect(search.workouts(workouts).map(\.title) == ["Parity Tempo Run"])
        #expect(search.workouts(workouts)[0].length == "50 min")
        #expect(search.workouts(workouts)[0].detail == "6 × 800 m at 4:10–4:20 /km")
        search.query = "run TEMPO"
        #expect(search.workouts(workouts).count == 1)
        search.query = "bench"
        #expect(search.workouts(workouts).isEmpty)
        #expect(search.elsewhere(workouts, exercises)?.text == "1 match in Exercises")

        search.tab = .exercises
        #expect(search.exercises(exercises).map(\.name) == ["Bench Press"])
        search.exerciseFilter = .muscle(.quadriceps)
        search.equipment = .barbell
        #expect(search.exercises(exercises).isEmpty)
        let place = try #require(search.elsewhere(workouts, exercises))
        #expect(place.text == "1 match in All")
        search.open(place)
        #expect(search.exercises(exercises).count == 1 && search.equipment == nil)
        #expect(search.exerciseFilters(exercises).prefix(3) == [.all, .muscle(.chest), .muscle(.shoulders)])
        #expect(search.exerciseFilters(exercises).last == .archived && search.exerciseFilters(nil) == [.all])
        #expect(search.equipmentFilters(exercises) == [.barbell, .dumbbell, .cable, .machine, .bodyweight])
        #expect(search.equipmentFilters(nil).isEmpty)

        search.query = "archived"
        let old = try #require(search.elsewhere(workouts, exercises))
        #expect(old.text == "2 matches in Archived" && old.isArchived)
        search.query = "nothing like this"
        #expect(search.elsewhere(workouts, exercises) == nil)
    }

    @Test func lastSet() throws {
        let (_, exercises) = try views()
        func last(_ name: String) -> LastSet? { exercises.exercises.first { $0.name == name }?.last }
        #expect(last("Bench Press")?.text(.kg) == "80 kg × 6")
        #expect(last("Pull-ups")?.text(.kg) == "9 reps")
        #expect(last("Parity Archived Fly") == nil)
    }

    @Test func shape() {
        func step(_ type: String, _ time: Double? = nil, _ distance: Double? = nil, _ targets: [PlanTarget] = [])
            -> StructureChart.Step
        { StructureChart.Step(stepType: type, durationS: time, distanceM: distance, targets: targets) }
        let zone = PlanTarget(metric: .hrZone, low: 2, high: 2)
        let tempo = WorkoutShape(
            [step("warmup", 600, nil, [zone]), step("active", 600), step("recovery", 120), step("active", 600)],
            sport: .run, unit: .km)
        #expect(tempo.efforts == 2 && tempo.effortLength == "10 min")
        #expect(tempo.seconds == 1920 && !tempo.isAbout && tempo.distanceM == nil)
        #expect(tempo.bars.map(\.tone) == [.easy, .effort, .easy, .effort])
        #expect(abs(tempo.bars.map(\.width).reduce(0, +) - 1) < 1e-9)
        #expect(abs(tempo.bars[0].height - 0.47) < 1e-9)

        #expect(
            tempo.bars.map(\.reading) == ["Warm up, 10 min, Zone 2", "Active 1 of 2, 10 min", "Recovery, 2 min", "Active 2 of 2, 10 min"])
        let pace = PlanTarget(metric: .paceSPerKm, low: 290, high: 300)
        #expect(
            WorkoutShape([step("active", nil, 800, [pace])], sport: .run, unit: .km).bars[0].reading
                == "Active, 800 m, 4:50–5:00 /km")

        let swim = WorkoutShape(
            [step("active", nil, 100), step("rest", 20), step("active", nil, 100), step("rest", 20)],
            sport: .swim, unit: .km)
        #expect(swim.distanceM == 200 && swim.seconds == nil && swim.isAbout && swim.effortLength == "100 m")
        #expect(WorkoutShape.length(45) == "45 sec" && WorkoutShape.length(90) == "1:30")
        #expect(WorkoutShape([], sport: .run, unit: .km).seconds == nil)
    }
}
