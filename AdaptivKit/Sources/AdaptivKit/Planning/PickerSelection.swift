import Foundation

/// What is ticked in the picker, in the order it was picked.
public struct PickerSelection: Sendable, Equatable {
    public private(set) var ids: [UUID] = []

    public init() {}

    public func contains(_ id: UUID) -> Bool { ids.contains(id) }

    public mutating func toggle(_ id: UUID) {
        if let index = ids.firstIndex(of: id) { ids.remove(at: index) } else { ids.append(id) }
    }

    /// The picked rows, in pick order.
    public func rows(_ library: [PickerExercise]) -> [PickerExercise] {
        ids.compactMap { id in library.first { $0.id == id } }
    }
}

extension Array where Element == PickerExercise {
    /// Adds the rows, in place of the ones that are there already: a restored exercise is no longer archived.
    public func adding(_ rows: [PickerExercise]) -> [PickerExercise] {
        var all = self
        for row in rows {
            if let index = all.firstIndex(where: { $0.id == row.id }) { all[index] = row } else { all.append(row) }
        }
        return all
    }
}
