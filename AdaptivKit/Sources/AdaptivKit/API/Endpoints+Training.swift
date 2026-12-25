import Foundation

// History, activities, exercises, records and finished sessions: their reads and writes.

extension ViewRequest where Response == HistoryViewData {
    /// - Parameter before: `nextCursor` of the page before, for older sessions.
    public static func history(before: String? = nil) -> Self {
        Self(path: "v1/views/history", query: cursorQuery(before))
    }
}

extension ViewRequest where Response == HistoryGarminViewData {
    /// 1 to 50 session ids.
    public static func historyGarmin(sessionIDs: [UUID]) -> Self {
        Self(
            path: "v1/views/history/garmin",
            query: [URLQueryItem(name: "ids", value: sessionIDs.map(\.wire).joined(separator: ","))])
    }
}

extension ViewRequest where Response == ActivitiesViewData {
    public static func activities(before: String? = nil) -> Self {
        Self(path: "v1/views/activities", query: cursorQuery(before))
    }
}

extension ViewRequest where Response == ActivityViewData {
    public static func activity(_ id: UUID) -> Self {
        Self(path: "v1/views/activities/\(id.wire)")
    }
}

extension ViewRequest where Response == ExercisesViewData {
    public static func exercises(includeArchived: Bool = false) -> Self {
        Self(
            path: "v1/views/exercises",
            query: includeArchived ? [URLQueryItem(name: "archived", value: "1")] : [])
    }
}

extension ViewRequest where Response == ExerciseDetailViewData {
    /// - Parameter before: `nextCursor` of the page before, for older history.
    public static func exercise(_ id: UUID, before: String? = nil) -> Self {
        Self(path: "v1/views/exercises/\(id.wire)", query: cursorQuery(before))
    }
}

extension ViewRequest where Response == RecordsViewData {
    public static var records: Self { Self(path: "v1/views/records") }
}

extension ViewRequest where Response == SessionViewData {
    public static func session(_ id: UUID) -> Self {
        Self(path: "v1/views/sessions/\(id.wire)")
    }
}

extension ViewRequest where Response == PerformanceViewData {
    /// Earlier sets of exercises added during a workout. `exercises` is 1 to 50 ids (more are cut off);
    /// `session` is the running one, left out of the answer.
    public static func performance(session: UUID, exercises: [UUID]) -> Self {
        Self(
            path: "v1/views/performance",
            query: [
                URLQueryItem(name: "session", value: session.wire),
                URLQueryItem(name: "exercises", value: exercises.prefix(50).map(\.wire).joined(separator: ",")),
            ])
    }
}

private func cursorQuery(_ before: String?) -> [URLQueryItem] {
    before.map { [URLQueryItem(name: "before", value: $0)] } ?? []
}

/// What `activities/:id/link` links to; one of `ActivityViewData.candidates`.
public enum ActivityLinkTarget: Sendable, Hashable {
    case session(UUID)
    case plan(UUID)
}

public struct LinkActivityBody: Sendable, Equatable, Encodable {
    public var target: ActivityLinkTarget

    public init(target: ActivityLinkTarget) {
        self.target = target
    }

    private enum CodingKeys: String, CodingKey {
        case target
    }

    private enum TargetKeys: String, CodingKey {
        case type, id
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        var nested = values.nestedContainer(keyedBy: TargetKeys.self, forKey: .target)
        switch target {
        case .session(let id):
            try nested.encode("session", forKey: .type)
            try nested.encodeID(id, forKey: .id)
        case .plan(let id):
            try nested.encode("plan", forKey: .type)
            try nested.encodeID(id, forKey: .id)
        }
    }
}

/// `exercises/create` and `exercises/:id/update`. Every field is sent, nil as `null`, so that leaving
/// one out can never clear a stored value.
public struct ExerciseBody: Sendable, Equatable, Encodable {
    /// 1 to 120 characters, without the equipment; unique together with it, ignoring case.
    public var name: String
    public var category: ServerValue<ExerciseCategory>
    public var equipment: String?
    /// 0 to 3600.
    public var defaultRestS: Int?
    public var instructions: String?
    public var primaryMuscles: [ServerValue<Muscle>]?
    public var secondaryMuscles: [ServerValue<Muscle>]?

    public init(
        name: String, category: ServerValue<ExerciseCategory>, equipment: String? = nil, defaultRestS: Int? = nil,
        instructions: String? = nil, primaryMuscles: [ServerValue<Muscle>]? = nil,
        secondaryMuscles: [ServerValue<Muscle>]? = nil
    ) {
        self.name = name
        self.category = category
        self.equipment = equipment
        self.defaultRestS = defaultRestS
        self.instructions = instructions
        self.primaryMuscles = primaryMuscles
        self.secondaryMuscles = secondaryMuscles
    }

    private enum CodingKeys: String, CodingKey {
        case name, category, equipment, instructions
        case defaultRestS = "default_rest_s"
        case primaryMuscles = "primary_muscles"
        case secondaryMuscles = "secondary_muscles"
    }

    public func encode(to encoder: any Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(name, forKey: .name)
        try values.encode(category, forKey: .category)
        try values.encode(equipment, forKey: .equipment)
        try values.encode(defaultRestS, forKey: .defaultRestS)
        try values.encode(instructions, forKey: .instructions)
        try values.encode(primaryMuscles, forKey: .primaryMuscles)
        try values.encode(secondaryMuscles, forKey: .secondaryMuscles)
    }
}

extension APIClient {
    // MARK: - Garmin activity links

    /// Accepts a suggested match.
    public func confirmActivityLink(_ activityId: UUID) async throws(WriteFailure) -> ActivityWritten {
        try await write("v1/activities/\(activityId.wire)/confirm-link", body: EmptyBody())
    }

    public func rejectActivityLink(_ activityId: UUID) async throws(WriteFailure) -> ActivityWritten {
        try await write("v1/activities/\(activityId.wire)/reject-link", body: EmptyBody())
    }

    /// Also removes a "not a workout" mark.
    public func unlinkActivity(_ activityId: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/activities/\(activityId.wire)/unlink", body: EmptyBody())
    }

    public func linkActivity(
        _ activityId: UUID, to target: ActivityLinkTarget
    ) async throws(WriteFailure) -> ActivityWritten {
        try await write("v1/activities/\(activityId.wire)/link", body: LinkActivityBody(target: target))
    }

    // MARK: - Exercises

    /// A conflict may name an archived exercise with that name (`WriteFailure.conflict`).
    public func createExercise(_ body: ExerciseBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/exercises/create", body: body)
    }

    public func updateExercise(_ id: UUID, _ body: ExerciseBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/exercises/\(id.wire)/update", body: body)
    }

    public func archiveExercise(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/exercises/\(id.wire)/archive", body: EmptyBody())
    }

    public func restoreExercise(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/exercises/\(id.wire)/restore", body: EmptyBody())
    }
}
