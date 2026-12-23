import Foundation

// Port of `domain/exercises/muscle-summary.ts` and the labels of `muscles.ts`.

/// Sets per muscle: primary counts 1, secondary 0.5. Calculated by the app.
public struct MuscleSummary: Sendable, Equatable {
    public struct Block: Sendable, Equatable {
        public let exerciseName: String
        /// Nil is unknown; empty is known to be none.
        public let primary: [Muscle]?
        public let secondary: [Muscle]?
        public let sets: Int

        public init(exerciseName: String, primary: [Muscle]?, secondary: [Muscle]?, sets: Int) {
            self.exerciseName = exerciseName
            self.primary = primary
            self.secondary = secondary
            self.sets = sets
        }
    }

    public struct Row: Sendable, Equatable {
        public let muscle: Muscle
        public let primarySets: Int
        public let secondarySets: Int

        public var weighted: Double { Double(primarySets) + Double(secondarySets) * 0.5 }

        /// "3 primary · 2 secondary · 4".
        public var detail: String {
            "\(primarySets) primary · \(secondarySets) secondary · \(JSNumber.string(weighted))"
        }
    }

    public let rows: [Row]
    /// Exercises whose muscles are not set.
    public let unknown: [String]
    /// There are no sets at all.
    public let isEmpty: Bool

    /// The share of the accent colour a muscle's region gets: 0 when not worked, else 0.3 to 1.
    public func shade(_ muscle: Muscle) -> Double {
        let weighted = rows.first { $0.muscle == muscle }?.weighted ?? 0
        let top = rows.map(\.weighted).max() ?? 0
        return weighted > 0 && top > 0 ? 0.3 + 0.7 * (weighted / top) : 0
    }

    public static func label(_ muscle: Muscle) -> String {
        switch muscle {
        case .lowerBack: "Lower back"
        case .middleBack: "Middle back"
        default: muscle.rawValue.prefix(1).uppercased() + muscle.rawValue.dropFirst()
        }
    }

    /// The server's sums of a finished workout; a muscle this build does not know is left out.
    public init(_ muscles: FinishedStrengthView.Muscles) {
        rows = muscles.rows.compactMap { row in
            row.muscle.value.map {
                Row(muscle: $0, primarySets: row.primarySets, secondarySets: row.secondarySets)
            }
        }
        unknown = muscles.unknown
        isEmpty = muscles.empty
    }

    public init(_ blocks: [Block]) {
        var primarySets: [Muscle: Int] = [:]
        var secondarySets: [Muscle: Int] = [:]
        var unknownNames: Set<String> = []
        var total = 0
        for block in blocks where block.sets > 0 {
            total += block.sets
            let primary = Set(block.primary ?? [])
            let secondary = Set(block.secondary ?? []).subtracting(primary)
            if primary.isEmpty && secondary.isEmpty && (block.primary == nil || block.secondary == nil) {
                unknownNames.insert(block.exerciseName)
            }
            for muscle in primary { primarySets[muscle, default: 0] += block.sets }
            for muscle in secondary { secondarySets[muscle, default: 0] += block.sets }
        }
        rows = Set(primarySets.keys).union(secondarySets.keys)
            .map { Row(muscle: $0, primarySets: primarySets[$0] ?? 0, secondarySets: secondarySets[$0] ?? 0) }
            .sorted {
                $0.weighted != $1.weighted ? $0.weighted > $1.weighted : Self.label($0.muscle) < Self.label($1.muscle)
            }
        unknown = unknownNames.sorted { lhs, rhs in
            let order = lhs.compare(rhs, options: .caseInsensitive)
            return order == .orderedSame ? lhs < rhs : order == .orderedAscending
        }
        isEmpty = total == 0
    }
}
