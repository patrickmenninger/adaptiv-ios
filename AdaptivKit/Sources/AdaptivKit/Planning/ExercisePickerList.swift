import Foundation

// Port of `domain/exercises/picker.ts`: the library and the exercise database as one list, and what
// is ticked in it.

public struct PickerItem: Sendable, Equatable, Identifiable {
    public enum Source: String, Sendable {
        case library, catalog
    }

    public let source: Source
    /// The library exercise's id, or the catalog entry's.
    public let itemId: UUID
    public let name: String
    public let category: String
    public let equipment: String?
    public let primaryMuscles: [Muscle]

    /// "library:<id>" or "catalog:<id>".
    public var id: String { "\(source.rawValue):\(itemId.uuidString.lowercased())" }

    public init(
        source: Source, itemId: UUID, name: String, category: String, equipment: String? = nil,
        primaryMuscles: [Muscle] = []
    ) {
        self.source = source
        self.itemId = itemId
        self.name = name
        self.category = category
        self.equipment = equipment
        self.primaryMuscles = primaryMuscles
    }

    /// "Chest, barbell".
    public var words: String {
        ExerciseText.detail(muscles: primaryMuscles.map { .known($0) }, equipment: equipment)
    }

    /// "barbell · Chest, Triceps", or "No details".
    public var detail: String {
        let muscles = primaryMuscles.map(MuscleSummary.label).joined(separator: ", ")
        let parts = [equipment ?? "", muscles].filter { !$0.isEmpty }
        return parts.isEmpty ? "No details" : parts.joined(separator: " · ")
    }
}

public enum ExercisePickerList {
    public static let maxShown = 100
    public static let maxQuantity = 9

    /// The categories in the filter's order, with their names.
    public static let categories: [(category: ExerciseCategory, label: String)] = [
        (.upperPush, "Upper push"), (.upperPull, "Upper pull"), (.lower, "Lower body"), (.core, "Core"),
        (.fullBody, "Full body"), (.olympic, "Olympic lifts"), (.conditioning, "Conditioning"),
        (.mobility, "Mobility"), (.other, "Other"),
    ]

    /// Without accents, in lower case.
    static func normalized(_ text: String) -> String {
        var scalars = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .nonspacingMark, .spacingMark, .enclosingMark: continue
            default: scalars.append(scalar)
            }
        }
        return jsTrim(String(scalars).lowercased())
    }

    /// The library first, without archived rows; a catalog entry linked to or named like a library
    /// row is hidden.
    public static func merge(library: [PickerExercise], catalog: [CatalogViewData.Item]) -> [PickerItem] {
        let live = library.filter { $0.archivedAt == nil }
        let linked = Set(live.compactMap(\.catalogId))
        let names = Set(live.map { normalized($0.name) })
        let own = live.map {
            PickerItem(
                source: .library, itemId: $0.id, name: $0.name, category: $0.category.rawValue,
                equipment: $0.equipment, primaryMuscles: ($0.primaryMuscles ?? []).compactMap(\.value))
        }
        let other = catalog.filter { !linked.contains($0.id) && !names.contains(normalized($0.name)) }.map {
            PickerItem(
                source: .catalog, itemId: $0.id, name: $0.name, category: $0.category.rawValue,
                equipment: $0.equipment, primaryMuscles: $0.primaryMuscles.compactMap(\.value))
        }
        return own + other
    }

    /// Every word must be in the name or the equipment. Library first, then names starting with the
    /// search, then by name. At most `maxShown`, with the number that matched.
    public static func filter(
        _ items: [PickerItem], query: String, category: ExerciseCategory?
    ) -> (items: [PickerItem], total: Int) {
        let search = normalized(query)
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init)
        let matched = items.filter { item in
            if let category, item.category != category.rawValue { return false }
            let text = normalized("\(item.name) \(item.equipment ?? "")")
            // `contains` of Foundation: an empty word never reaches here.
            return words.allSatisfy { text.range(of: $0, options: .literal) != nil }
        }
        let locale = Locale(identifier: "en_US")
        let ranked = matched.map { item in
            let starts = !search.isEmpty && normalized(item.name).hasPrefix(search)
            return (rank: (item.source == .library ? 0 : 2) + (starts ? 0 : 1), item: item)
        }
        let sorted = ranked.sorted {
            if $0.rank != $1.rank { return $0.rank < $1.rank }
            return $0.item.name.compare($1.item.name, locale: locale) == .orderedAscending
        }
        return (sorted.prefix(maxShown).map(\.item), matched.count)
    }
}

/// What is ticked in the picker, in the order it was picked.
public struct PickerSelection: Sendable, Equatable {
    public struct Pick: Sendable, Equatable {
        public var id: String
        public var quantity: Int

        public init(id: String, quantity: Int) {
            self.id = id
            self.quantity = quantity
        }
    }

    public private(set) var picks: [Pick]

    public init(_ picks: [Pick] = []) {
        self.picks = picks
    }

    public var total: Int { picks.reduce(0) { $0 + $1.quantity } }

    public func quantity(of id: String) -> Int {
        picks.first { $0.id == id }?.quantity ?? 0
    }

    public mutating func toggle(_ id: String) {
        if quantity(of: id) > 0 {
            picks.removeAll { $0.id == id }
        } else {
            picks.append(Pick(id: id, quantity: 1))
        }
    }

    /// Clamps to 1-9; 0 or less removes. An item that is not ticked is ignored.
    public mutating func setQuantity(_ id: String, _ quantity: Int) {
        if quantity <= 0 {
            picks.removeAll { $0.id == id }
        } else if let index = picks.firstIndex(where: { $0.id == id }) {
            picks[index].quantity = min(ExercisePickerList.maxQuantity, quantity)
        }
    }

    /// One pick only (replacing an exercise): the excluded item is never picked, the picked one is
    /// cleared by a second tap.
    public mutating func pickOne(_ id: String, excluding: String? = nil) {
        if id == excluding || (picks.count == 1 && picks[0].id == id) {
            picks = []
        } else {
            picks = [Pick(id: id, quantity: 1)]
        }
    }

    /// Pick order, each item as often as its quantity; items no longer listed are dropped.
    public func expanded(_ items: [PickerItem]) -> [PickerItem] {
        let byId = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return picks.flatMap { pick in
            byId[pick.id].map { Array(repeating: $0, count: pick.quantity) } ?? []
        }
    }

    /// The catalog entries to add to the library first, each once.
    public static func catalogIds(_ picked: [PickerItem]) -> [UUID] {
        var seen: Set<UUID> = []
        return picked.filter { $0.source == .catalog && seen.insert($0.itemId).inserted }.map(\.itemId)
    }

    /// The library rows for the picked items, in pick order.
    /// - Parameter added: What adding `catalogIds` answered: one row per id, in that order.
    public static func rows(
        _ picked: [PickerItem], library: [PickerExercise], added: [PickerExercise]
    ) -> [PickerExercise] {
        let byCatalogId = Dictionary(zip(catalogIds(picked), added), uniquingKeysWith: { first, _ in first })
        let byId = Dictionary(library.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return picked.compactMap { $0.source == .library ? byId[$0.itemId] : byCatalogId[$0.itemId] }
    }
}
