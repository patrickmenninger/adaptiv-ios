import Foundation
import Testing

@testable import AdaptivKit

/// Muscles and equipment are categories: not in the name, and found by the search all the same.
struct ExerciseSearchTests {
    private static func id(_ number: Int) -> UUID {
        UUID(uuidString: "c0000000-0000-4000-8000-\(String(format: "%012d", number))") ?? UUID()
    }

    private static func exercise(
        _ number: Int, _ name: String, _ equipment: String? = nil, _ muscles: [String]? = nil, archived: Bool = false
    ) -> PickerExercise {
        PickerExercise(
            id: id(number), name: name, category: .known(.other), equipment: equipment, defaultRestS: nil,
            primaryMuscles: muscles.map { $0.map { ServerValue<Muscle>($0) } }, secondaryMuscles: nil,
            archivedAt: archived ? Instant("2026-01-01T00:00:00Z") : nil)
    }

    private let library = [
        exercise(1, "Bench press", "dumbbell", ["chest"]), exercise(2, "Bench press", "barbell", ["chest"]),
        exercise(3, "Incline bench press", "barbell", ["chest", "shoulders"]),
        exercise(4, "Café curl", "dumbbell", ["biceps"]), exercise(5, "Pull-up", "body only", ["lats"]),
        exercise(6, "Leg press", "machine", ["quadriceps"]), exercise(7, "Curl", "e-z curl bar", ["biceps"]),
        exercise(8, "Mystery"),
    ]

    private func found(_ query: String, _ muscle: Muscle? = nil, _ equipment: Equipment? = nil) -> [String] {
        ExerciseSearch(query: query, muscle: muscle, equipment: equipment).results(library).map {
            [$0.name, Equipment(stored: $0.equipment)?.rawValue].compactMap { $0 }.joined(separator: "/")
        }
    }

    @Test func theEquipmentTellsTwoOfOneNameApart() {
        #expect(found("barbell bench press") == ["Bench press/barbell", "Incline bench press/barbell"])
        #expect(found("Dumbbell bench press") == ["Bench press/dumbbell"])
        #expect(found("bench press") == ["Bench press/barbell", "Bench press/dumbbell", "Incline bench press/barbell"])
        #expect(found("Dumbbell") == ["Bench press/dumbbell", "Café curl/dumbbell"])
    }

    @Test func everyWordInAnyOrderWithoutCaseAccentsOrPlural() {
        #expect(found("PRESS chest dumbbells") == ["Bench press/dumbbell"])
        #expect(found("cafe") == ["Café curl/dumbbell"])
        #expect(found("bodyweight") == ["Pull-up/bodyweight"])
        #expect(found("quads") == ["Leg press/machine"])
        #expect(found("bench cable").isEmpty)
        #expect(found("").count == library.count)
    }

    @Test func filtersAloneAndTogether() {
        #expect(found("", .biceps) == ["Café curl/dumbbell", "Curl/other"])
        #expect(found("", .chest, .dumbbell) == ["Bench press/dumbbell"])
        #expect(found("incline", nil, .machine).isEmpty)
        #expect(ExerciseSearch.muscles(of: library) == [.chest, .shoulders, .lats, .biceps, .quadriceps])
        #expect(ExerciseSearch.equipment(of: library) == [.barbell, .dumbbell, .machine, .bodyweight, .other])
    }

    @Test func equipmentFromStoredWords() {
        #expect(Equipment(stored: " Kettlebells ") == .kettlebell)
        #expect(Equipment(stored: "  ") == nil && Equipment(stored: nil) == nil)
        #expect(Equipment.label("body only") == "Bodyweight")
        #expect(Equipment.label("e-z curl bar") == "E-z curl bar")
        #expect(Equipment.allCases.map(\.title).prefix(5) == ["Barbell", "Dumbbell", "Cable", "Machine", "Kettlebell"])
    }

    @Test func aSharedNameSaysItsEquipment() {
        let names = ExerciseNames.distinct(library.prefix(3).map { (id: $0.id, name: $0.name, equipment: $0.equipment) })
        #expect(names[Self.id(1)] == "Bench press (dumbbell)")
        #expect(names[Self.id(2)] == "Bench press (barbell)")
        #expect(names[Self.id(3)] == "Incline bench press")
        // The same exercise twice is not two exercises.
        let twice = [library[0], library[0]].map { (id: $0.id, name: $0.name, equipment: $0.equipment) }
        #expect(ExerciseNames.distinct(twice)[Self.id(1)] == "Bench press")
    }

    @Test func picksKeepTheirOrder() {
        var picked = PickerSelection()
        for number in [3, 1, 2, 1] { picked.toggle(Self.id(number)) }
        #expect(picked.contains(Self.id(3)) && !picked.contains(Self.id(1)))
        #expect(picked.rows(library).map(\.id) == [Self.id(3), Self.id(2)])
    }

    @Test func aRestoredExerciseReplacesItsArchivedRow() {
        let archived = Self.exercise(9, "Row", "cable", archived: true)
        let all = [archived].adding([archived.restored, library[0]])
        #expect(all.map(\.id) == [Self.id(9), Self.id(1)])
        #expect(all[0].archivedAt == nil)
    }
}

/// The page of one exercise.
struct ExercisePageTests {
    private let now = Date(timeIntervalSince1970: 1_797_955_200)  // 2026-12-22 16:00 UTC

    private func page(_ edit: (inout [String: Any]) -> Void = { _ in }) throws -> ExercisePage {
        ExercisePage(try decoded(ExerciseDetailViewData.self, from: edited("exercise", edit)), now: now)
    }

    private func sets(_ sets: [(Int, Double?)]) -> [[String: Any]] {
        sets.map { ["reps": $0.0, "weight_kg": $0.1 as Any? ?? NSNull(), "rpe": NSNull()] }
    }

    @Test func recorded() throws {
        let page = try page()
        #expect(page.name == "Back Squat" && page.detail == "Barbell")
        #expect(page.bests.map(\.value) == ["100"] && page.bests.map(\.unit) == ["kg × 6"])
        #expect(page.strength(.quadriceps) == 1 && page.strength(.glutes) == 0.58 && page.strength(.chest) == 0.2)
        #expect(page.spokenMuscles == "Main: quadriceps. Helping: lower back, hamstrings, glutes and calves.")
        #expect(page.times.count == 11)
        #expect(page.times[0].day == "Thu 17 Dec" && page.times[0].total == "2,300 kg")
        #expect(page.times[0].cells[0].lines == ["100 kg × 6", "RPE 8.5"])
        #expect(page.times.map(\.records).prefix(3) == [nil, "New record", nil])
        let graph = try #require(page.graph)
        #expect(graph.title == "Volume" && graph.unit == "kg" && graph.period == "last 11 times")
        #expect(graph.points.last?.day == "17 Dec" && graph.points.last?.value == "2,300")
        #expect(graph.lines.count == 3 && graph.points.allSatisfy { (0...1).contains($0.height) })
    }

    @Test func pounds() throws {
        let page = try page {
            $0["unit"] = "lb"
            $0["history"] = [($0["history"] as? [[String: Any]] ?? [])[0]]
        }
        #expect(page.times[0].total == "5,071 lb")
        #expect(page.graph?.points.map(\.value) == ["5,071"] && page.graph?.period == "first time")
    }

    @Test func bodyWeightCountsReps() throws {
        let page = try page { view in
            var history = view["history"] as? [[String: Any]] ?? []
            for index in history.indices { history[index]["sets"] = sets([(8, nil), (7 + index, nil)]) }
            view["history"] = history
            view["records"] = [Any]()
        }
        #expect(page.times[0].total == "15 reps" && page.times[0].cells[0].weight == "Body")
        #expect(page.graph?.title == "Reps" && page.graph?.unit == "reps")
        #expect(page.graph?.points.last?.value == "15")
        #expect(page.bests.isEmpty && !page.recordsFailed)
    }

    @Test func aTimeWithoutAWeightIsNotAVolumeOfZero() throws {
        let page = try page { view in
            var history = view["history"] as? [[String: Any]] ?? []
            history[0]["sets"] = sets([(8, nil)])
            view["history"] = history
        }
        #expect(page.graph?.points.count == 10)
        #expect(page.times[0].total == "8 reps")
    }

    @Test func nothingLoggedYet() throws {
        let page = try page {
            $0["history"] = [Any]()
            $0["records"] = NSNull()
            var exercise = $0["exercise"] as? [String: Any] ?? [:]
            exercise["archived"] = true
            exercise["primary_muscles"] = NSNull()
            $0["exercise"] = exercise
        }
        #expect(page.graph == nil && page.times.isEmpty && page.recordsFailed)
        #expect(page.detail == "Barbell, Archived" && page.spokenMuscles == "Muscles not set.")
    }

    @Test func linesAreRoundNumbersAroundTheValues() {
        func lines(_ low: Double, _ high: Double) -> [Double] {
            let (first, step) = ExerciseGraph.scale(low: low, high: high)
            return [first, first + step, first + 2 * step]
        }
        #expect(lines(1588, 1920) == [1500, 1750, 2000])
        #expect(lines(15, 18) == [14, 16, 18])
        #expect(lines(0, 0) == [0, 1, 2])
        #expect(lines(2000, 2000) == [2000, 2100, 2200])
    }
}
