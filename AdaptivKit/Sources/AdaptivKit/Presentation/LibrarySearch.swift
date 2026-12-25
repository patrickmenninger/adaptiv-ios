import Foundation

/// The Workouts page: its two lists, their filters and one search over both. Archived things show only
/// under their own filter.
public struct LibrarySearch: Sendable, Equatable {
    public enum Tab: Sendable, Hashable, CaseIterable {
        case workouts, exercises

        public var title: String { self == .workouts ? "Workouts" : "Exercises" }
    }

    public enum WorkoutFilter: Sendable, Hashable, CaseIterable {
        case all, lifting, run, bike, swim, other, archived

        public var title: String {
            switch self {
            case .all: "All"
            case .lifting: "Lifting"
            case .run: "Run"
            case .bike: "Bike"
            case .swim: "Swim"
            case .other: "Other"
            case .archived: "Archived"
            }
        }

        fileprivate func shows(_ type: String) -> Bool {
            switch self {
            case .all, .archived: true
            case .lifting: type == "strength"
            case .run: type == "run"
            case .bike: type == "bike"
            case .swim: type == "swim"
            // Also a sport this version does not know.
            case .other: !["strength", "run", "bike", "swim"].contains(type)
            }
        }
    }

    public enum ExerciseFilter: Sendable, Hashable {
        case all, muscle(Muscle), archived
    }

    public struct WorkoutRow: Sendable, Equatable, Identifiable {
        public let id: UUID
        /// "strength", the cardio sport, or "other".
        public let type: String
        public let title: String
        public let detail: String
        /// "45 min".
        public let length: String?
    }

    /// Where a search that finds nothing here does find something.
    public struct Elsewhere: Sendable, Equatable {
        public let tab: Tab
        public let isArchived: Bool
        /// "1 match in Archived", "3 matches in Exercises".
        public let text: String
    }

    public var tab = Tab.workouts
    public var query = ""
    public var workoutFilter = WorkoutFilter.all
    public var exerciseFilter = ExerciseFilter.all
    /// Beside the muscle: "Dumbbell" with "Chest".
    public var equipment: Equipment?

    public init(tab: Tab = .workouts) {
        self.tab = tab
    }

    public func workouts(_ view: TemplatesViewData) -> [WorkoutRow] {
        found(view, isArchived: workoutFilter == .archived).filter { workoutFilter.shows($0.type) }
    }

    public func exercises(_ view: ExercisesViewData) -> [ExerciseItem] {
        var search = ExerciseSearch(query: query, equipment: equipment)
        if case .muscle(let muscle) = exerciseFilter { search.muscle = muscle }
        return search.results(view.exercises.filter { $0.archived == (exerciseFilter == .archived) })
    }

    /// Only what some exercise has, so that no filter is empty. "Archived" only when something is.
    public func exerciseFilters(_ view: ExercisesViewData?) -> [ExerciseFilter] {
        let all = view?.exercises ?? []
        let muscles = ExerciseSearch.muscles(of: all.filter { !$0.archived }).map(ExerciseFilter.muscle)
        return [.all] + muscles + (all.contains(where: \.archived) || exerciseFilter == .archived ? [.archived] : [])
    }

    /// Empty when there is nothing to choose between.
    public func equipmentFilters(_ view: ExercisesViewData?) -> [Equipment] {
        let shown = (view?.exercises ?? []).filter { $0.archived == (exerciseFilter == .archived) }
        let equipment = ExerciseSearch.equipment(of: shown)
        return equipment.count > 1 || self.equipment != nil ? equipment : []
    }

    private func found(_ view: TemplatesViewData, isArchived: Bool) -> [WorkoutRow] {
        view.templates.filter { ($0.archivedAt != nil) == isArchived }.compactMap { item in
            let type = TemplateList.type(kind: item.kind, sport: item.sport)
            let detail = item.detail ?? item.summary
            guard matches("\(item.title) \(detail) \(type == "strength" ? "lifting" : type)") else { return nil }
            return WorkoutRow(
                id: item.id, type: type, title: item.title, detail: detail,
                length: item.plannedDurationS.map { WorkoutShape.minutes($0) })
        }
    }

    private func found(_ view: ExercisesViewData, isArchived: Bool) -> [ExerciseItem] {
        view.exercises.filter { $0.archived == isArchived && ExerciseSearch.matches(query, $0) }
    }

    /// Every word, in any order, without accents.
    private func matches(_ text: String) -> Bool {
        ExerciseSearch.matches(query, text: ExerciseSearch.normalized(text))
    }

    /// For an empty list: the same tab first, its archive, then the other tab. Nil when nothing matches.
    public func elsewhere(_ workouts: TemplatesViewData?, _ exercises: ExercisesViewData?) -> Elsewhere? {
        func count(_ tab: Tab, _ isArchived: Bool) -> Int {
            switch tab {
            case .workouts: workouts.map { found($0, isArchived: isArchived).count } ?? 0
            case .exercises: exercises.map { found($0, isArchived: isArchived).count } ?? 0
            }
        }
        let other = tab == .workouts ? Tab.exercises : .workouts
        for (place, isArchived) in [(tab, false), (tab, true), (other, false), (other, true)] {
            let number = count(place, isArchived)
            guard number > 0 else { continue }
            let name = isArchived ? "Archived" : place == tab ? "All" : place.title
            return Elsewhere(
                tab: place, isArchived: isArchived, text: "\(number) \(number == 1 ? "match" : "matches") in \(name)")
        }
        return nil
    }

    public mutating func open(_ place: Elsewhere) {
        tab = place.tab
        switch place.tab {
        case .workouts: workoutFilter = place.isArchived ? .archived : .all
        case .exercises:
            exerciseFilter = place.isArchived ? .archived : .all
            equipment = nil
        }
    }
}

extension WorkoutShape {
    /// "45 min".
    static func minutes(_ seconds: Int) -> String { "\(max(1, Int((Double(seconds) / 60).rounded()))) min" }
}
