import Foundation

// The paths of the reads are written here and in this file only; those of the writes are in
// Endpoints+Writes.swift.

/// A `GET /v1/views/...` answer with a fixed path and no query.
///
/// Conforming does not allow a view to be written to the device: that needs `CacheableView`.
public protocol APIView: Decodable, Sendable {
    static var path: String { get }
}

extension HomeViewData: APIView {
    public static var path: String { "v1/views/home" }
}

extension SettingsViewData: APIView {
    public static var path: String { "v1/views/settings" }
}

extension GarminReviewViewData: APIView {
    public static var path: String { "v1/views/home/garmin-review" }
}

extension PlanningViewData: APIView {
    public static var path: String { "v1/views/planning" }
}

extension CatalogViewData: APIView {
    public static var path: String { "v1/views/catalog" }
}

extension ActiveSessionViewData: APIView {
    public static var path: String { "v1/views/active-session" }
}

/// A view whose path or query depends on what is asked for.
public struct ViewRequest<Response: Decodable & Sendable>: Sendable {
    public let path: String
    public let query: [URLQueryItem]

    init(path: String, query: [URLQueryItem] = []) {
        self.path = path
        self.query = query
    }
}

extension ViewRequest where Response == CalendarViewData {
    /// - Parameter date: Any day of the wanted week or month; nil for today.
    public static func calendar(_ mode: CalendarViewData.Mode = .week, date: CalendarDate? = nil) -> Self {
        var query = [URLQueryItem(name: "view", value: mode.rawValue)]
        if let date { query.append(URLQueryItem(name: "date", value: date.description)) }
        return Self(path: "v1/views/calendar", query: query)
    }
}

extension ViewRequest where Response == WorkoutViewData {
    public static func workout(_ id: UUID) -> Self {
        Self(path: "v1/views/workouts/\(id.wire)")
    }
}

extension ViewRequest where Response == TemplatesViewData {
    public static func templates(includeArchived: Bool = false) -> Self {
        Self(
            path: "v1/views/templates",
            query: includeArchived ? [URLQueryItem(name: "archived", value: "1")] : [])
    }
}

extension ViewRequest where Response == TemplateDetailViewData {
    /// - Parameter before: `nextCursor` of the page before, for older sessions.
    public static func template(_ id: UUID, before: String? = nil) -> Self {
        Self(
            path: "v1/views/templates/\(id.wire)",
            query: before.map { [URLQueryItem(name: "before", value: $0)] } ?? [])
    }
}

extension ViewRequest where Response == AssignConflictsViewData {
    /// 1 to 60 different dates.
    public static func assignConflicts(dates: [CalendarDate]) -> Self {
        Self(
            path: "v1/views/assign-conflicts",
            query: [URLQueryItem(name: "dates", value: dates.map(\.description).joined(separator: ","))])
    }
}

extension APIClient {
    public func home() async throws -> HomeViewData {
        try await fetch(HomeViewData.self).value
    }

    public func settings() async throws -> SettingsViewData {
        try await fetch(SettingsViewData.self).value
    }

    public func garminReview() async throws -> GarminReviewViewData {
        try await fetch(GarminReviewViewData.self).value
    }

    public func planning() async throws -> PlanningViewData {
        try await fetch(PlanningViewData.self).value
    }

    public func catalog() async throws -> CatalogViewData {
        try await fetch(CatalogViewData.self).value
    }

    public func activeSession() async throws -> ActiveSessionViewData {
        try await fetch(ActiveSessionViewData.self).value
    }

    public func goals() async throws -> GoalsViewData {
        try await fetch(GoalsViewData.self).value
    }

    public func coach() async throws -> CoachViewData {
        try await fetch(CoachViewData.self).value
    }

    public func read<Response>(_ request: ViewRequest<Response>) async throws -> Response {
        try await get(request.path, query: request.query)
    }
}
