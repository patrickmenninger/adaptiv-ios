import Foundation
import Testing

@testable import AdaptivKit

/// Port of `picker.test.ts`, and what adding picked items needs.
struct ExercisePickerListTests {
    private static func uuid(_ number: Int) -> UUID {
        UUID(uuidString: "c0000000-0000-4000-8000-\(String(format: "%012d", number))") ?? UUID()
    }

    private static func library(
        _ number: Int, _ name: String, category: String = "other", muscles: [String]? = nil,
        catalog: Int? = nil, archived: Bool = false
    ) -> PickerExercise {
        PickerExercise(
            id: uuid(number), name: name, category: ServerValue(category), equipment: nil, defaultRestS: nil,
            primaryMuscles: muscles.map { $0.map { ServerValue<Muscle>($0) } }, secondaryMuscles: nil,
            catalogId: catalog.map(uuid),
            archivedAt: archived ? Instant("2026-01-01T00:00:00Z") : nil)
    }

    private static func entry(
        _ number: Int, _ name: String, category: String = "upper_push", equipment: String? = nil
    ) -> CatalogViewData.Item {
        CatalogViewData.Item(
            id: uuid(number), name: name, category: ServerValue(category), equipment: equipment,
            primaryMuscles: [])
    }

    private var items: [PickerItem] {
        ExercisePickerList.merge(
            library: [Self.library(1, "Zercher Squat", category: "lower")],
            catalog: [
                Self.entry(11, "Incline Bench Press", equipment: "barbell"),
                Self.entry(12, "Bench Press", equipment: "barbell"),
                Self.entry(13, "Café Curl", category: "upper_pull", equipment: "dumbbell"),
            ])
    }

    private func names(_ query: String, _ category: ExerciseCategory? = nil) -> [String] {
        ExercisePickerList.filter(items, query: query, category: category).items.map(\.name)
    }

    @Test func libraryComesFirstAndHidesItsTwins() {
        let merged = ExercisePickerList.merge(
            library: [
                Self.library(1, "Bench Press", catalog: 11), Self.library(2, " squat "),
                Self.library(3, "Old", archived: true),
            ],
            catalog: [
                Self.entry(11, "Barbell Bench"), Self.entry(12, "Squat"), Self.entry(13, "Old"),
                Self.entry(14, "Row"),
            ])
        #expect(merged.map(\.itemId) == [1, 2, 13, 14].map(Self.uuid))
        #expect(merged.map(\.source) == [.library, .library, .catalog, .catalog])
    }

    @Test func unknownMusclesAreDropped() {
        let merged = ExercisePickerList.merge(
            library: [Self.library(1, "A", muscles: ["chest", "nope"])], catalog: [])
        #expect(merged.first?.primaryMuscles == [.chest])
        #expect(merged.first?.detail == "Chest")
        #expect(items.last?.detail == "dumbbell")
        #expect(items.first?.detail == "No details")
    }

    @Test func everyWordMustMatchNameOrEquipment() {
        #expect(names("BENCH barbell") == ["Bench Press", "Incline Bench Press"])
        #expect(names("cafe") == ["Café Curl"])
        #expect(names("bench dumbbell").isEmpty)
    }

    @Test func libraryThenPrefixThenName() {
        #expect(names("") == ["Zercher Squat", "Bench Press", "Café Curl", "Incline Bench Press"])
        #expect(names("bench") == ["Bench Press", "Incline Bench Press"])
    }

    @Test func categoryFiltersAloneOrWithASearch() {
        #expect(names("", .upperPull) == ["Café Curl"])
        #expect(names("bench", .upperPull).isEmpty)
        #expect(ExercisePickerList.categories.map(\.label) == [
            "Upper push", "Upper pull", "Lower body", "Core", "Full body", "Olympic lifts", "Conditioning",
            "Mobility", "Other",
        ])
    }

    @Test func atMost100AreShownWithTheTotal() {
        let many = (0..<150).map {
            PickerItem(source: .catalog, itemId: Self.uuid($0), name: "E\($0)", category: "other")
        }
        let result = ExercisePickerList.filter(many, query: "", category: nil)
        #expect(result.items.count == 100 && result.total == 150)
    }

    @Test func selectionKeepsPickOrderAndClampsQuantity() {
        var selection = PickerSelection()
        selection.toggle("a")
        selection.toggle("b")
        selection.setQuantity("a", 2)
        #expect(selection.picks == [.init(id: "a", quantity: 2), .init(id: "b", quantity: 1)])
        #expect(selection.total == 3)
        var clamped = selection
        clamped.setQuantity("a", 99)
        #expect(clamped.quantity(of: "a") == 9)
        var removed = selection
        removed.setQuantity("a", 0)
        #expect(removed.picks == [.init(id: "b", quantity: 1)])
        selection.setQuantity("zz", 3)
        selection.toggle("a")
        #expect(selection.picks == [.init(id: "b", quantity: 1)])
    }

    @Test func expandingHonoursQuantity() {
        let both = ExercisePickerList.merge(
            library: [Self.library(1, "A"), Self.library(2, "B")], catalog: [])
        var selection = PickerSelection()
        selection.toggle(both[0].id)
        selection.toggle(both[1].id)
        selection.setQuantity(both[0].id, 2)
        #expect(selection.expanded(both).map(\.name) == ["A", "A", "B"])
    }

    @Test func onePickMovesAndClears() {
        var selection = PickerSelection()
        selection.pickOne("library:a")
        #expect(selection.picks == [.init(id: "library:a", quantity: 1)])
        var moved = selection
        moved.pickOne("catalog:b")
        #expect(moved.picks == [.init(id: "catalog:b", quantity: 1)])
        selection.pickOne("library:a")
        #expect(selection.picks.isEmpty)
    }

    @Test func theExcludedItemIsNeverPicked() {
        var selection = PickerSelection()
        selection.pickOne("library:x", excluding: "library:x")
        #expect(selection.picks.isEmpty)
        selection = PickerSelection([.init(id: "library:a", quantity: 1)])
        selection.pickOne("library:x", excluding: "library:x")
        #expect(selection.picks.isEmpty)
        selection.pickOne("library:a", excluding: "library:x")
        #expect(selection.picks == [.init(id: "library:a", quantity: 1)])
    }

    @Test func catalogPicksBecomeTheRowsTheServerAdded() {
        let library = [Self.library(1, "Own")]
        let merged = ExercisePickerList.merge(
            library: library, catalog: [Self.entry(11, "Row"), Self.entry(12, "Curl")])
        let own = merged[0]
        let row = merged[1]
        let curl = merged[2]
        let picked = [curl, own, row, curl]
        #expect(PickerSelection.catalogIds(picked) == [curl.itemId, row.itemId])
        let added = [Self.library(21, "Curl"), Self.library(22, "Row")]
        #expect(PickerSelection.rows(picked, library: library, added: added).map(\.name) == [
            "Curl", "Own", "Row", "Curl",
        ])
    }
}
