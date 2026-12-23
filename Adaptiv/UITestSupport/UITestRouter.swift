#if DEBUG
import Foundation

/// The mocked API: the recorded answers for the reads and made-up ones for the writes.
struct UITestRouter: Sendable {
    struct Answer: Sendable {
        var status: Int
        var body: Data
    }

    /// The directory of the recorded answers.
    let fixtures: URL

    /// Ids of what a write "creates".
    private static let newId = "00000000-0000-4000-8000-00000000f001"
    private static let newSessionId = "00000000-0000-4000-8000-00000000f002"
    private static let newWorkoutId = "00000000-0000-4000-8000-00000000f003"

    static func matches(_ pattern: String, method: String, path: [String]) -> Bool {
        let parts = pattern.split(separator: " ")
        guard parts.count == 2, parts[0] == method else { return false }
        let segments = parts[1].split(separator: "/").map(String.init)
        return segments.count == path.count && zip(segments, path).allSatisfy { $0 == "*" || $0 == $1 }
    }

    func fixture(_ name: String) -> Data {
        let file = fixtures.appending(path: "\(name).json", directoryHint: .notDirectory)
        do {
            return try Data(contentsOf: file)
        } catch {
            fatalError("UI-test mock: the fixture \(name) cannot be read: \(error)")
        }
    }

    /// Nil for a request the mock does not know, which must fail the test.
    func answer(method: String, path: [String], query: [String: String], body: Data) -> Answer? {
        guard path.first == "v1" else { return nil }
        let route = Array(path.dropFirst())
        switch method {
        case "GET" where route.first == "views": return read(Array(route.dropFirst()), query: query)
        case "POST": return write(route, body: object(body))
        default: return nil
        }
    }

    // MARK: - Reads

    private func read(_ route: [String], query: [String: String]) -> Answer? {
        switch (route.first, route.count) {
        case ("home", 1): return ok(fixture("home"))
        case ("home", 2) where route[1] == "garmin-review": return ok(fixture("garmin-review"))
        case ("settings", 1): return ok(fixture("settings"))
        case ("calendar", 1):
            return ok(fixture(query["view"] == "month" ? "calendar-month" : "calendar-week"))
        case ("planning", 1): return ok(fixture("planning"))
        case ("catalog", 1): return ok(fixture("catalog"))
        case ("assign-conflicts", 1): return ok(fixture("assign-conflicts"))
        case ("active-session", 1): return ok(fixture("active-session"))
        case ("templates", 1): return templates(archived: query["archived"] == "1")
        case ("templates", 2):
            return detail(route[1], key: "template", of: ["template-strength", "template-cardio"])
        case ("workouts", 2):
            return detail(route[1], key: "workout", of: ["workout-strength", "workout-cardio", "workout-completed"])
        case ("history", 1): return page("history", list: "rows", query: query)
        case ("history", 2) where route[1] == "garmin": return ok(fixture("history-garmin"))
        case ("activities", 1): return page("activities", list: "rows", query: query)
        case ("activities", 2):
            return detail(route[1], key: "activity", of: ["activity-gps", "activity-no-gps", "activity-no-hr"])
        case ("exercises", 1): return exercises(archived: query["archived"] == "1")
        case ("exercises", 2): return exercise(route[1], query: query)
        case ("records", 1): return ok(fixture("records"))
        case ("performance", 1): return ok(fixture("performance"))
        case ("sessions", 2):
            let names = [
                "session-strength", "session-cardio", "session-garmin", "session-live-strength",
                "session-live-cardio",
            ]
            return detail(route[1], key: "session", of: names)
        default: return nil
        }
    }

    /// The recorded page, or for an older one an empty page without a further cursor.
    private func page(_ name: String, list: String, query: [String: String]) -> Answer {
        guard query["before"] != nil else { return ok(fixture(name)) }
        return ok(emptied(object(fixture(name)), list: list))
    }

    private func emptied(_ view: [String: Any], list: String) -> Data {
        var older = view
        older[list] = [Any]()
        older["nextCursor"] = NSNull()
        return json(older)
    }

    private func exercises(archived: Bool) -> Answer {
        var view = object(fixture("exercises"))
        if !archived {
            let all = view["exercises"] as? [[String: Any]] ?? []
            view["exercises"] = all.filter { ($0["archived"] as? Bool) != true }
        }
        return ok(json(view))
    }

    private func exercise(_ id: String, query: [String: String]) -> Answer? {
        guard let answer = detail(id, key: "exercise", of: ["exercise"]) else { return nil }
        guard query["before"] != nil else { return answer }
        return ok(emptied(object(answer.body), list: "history"))
    }

    private func templates(archived: Bool) -> Answer {
        var view = object(fixture("templates"))
        if !archived {
            let all = view["templates"] as? [[String: Any]] ?? []
            view["templates"] = all.filter { $0["archived_at"] is NSNull }
        }
        return ok(json(view))
    }

    /// The recorded answer about that id, if there is one.
    private func detail(_ id: String, key: String, of names: [String]) -> Answer? {
        for name in names {
            let data = fixture(name)
            if (object(data)[key] as? [String: Any])?["id"] as? String == id { return ok(data) }
        }
        return nil
    }

    // MARK: - Writes

    private func write(_ route: [String], body: [String: Any]) -> Answer? {
        let created: [String: Any] = ["session_id": Self.newSessionId, "planned_workout_id": Self.newWorkoutId]
        switch (route.first, route.count) {
        case ("workouts", 2) where route[1] == "create":
            let workout = body["workout"] as? [String: Any]
            let dates = body["dates"] as? [String] ?? [workout?["scheduled_date"] as? String ?? ""]
            return ok(["ids": newIds(dates.count), "dates": dates.sorted()])
        case ("workouts", 2) where route[1] == "start-adhoc":
            return ok(created)
        case ("workouts", 3):
            let id = route[1]
            switch route[2] {
            case "revise", "reschedule":
                return ok(["id": id, "revision": (body["expected_revision"] as? Int ?? 0) + 1])
            case "delete": return ok(["id": id])
            case "skip": return ok(["id": id, "status": "skipped"])
            case "unskip": return ok(["id": id, "status": "planned"])
            default: return nil
            }
        case ("sessions", 2) where route[1] == "start":
            return ok(["session_id": Self.newSessionId])
        case ("sessions", 3):
            switch route[2] {
            case "discard", "notes", "times", "cardio-results": return ok(["id": route[1]])
            case "finish":
                let status = body["outcome"] as? String == "incomplete" ? "incomplete" : "completed"
                return ok(["id": route[1], "status": status])
            case "copy": return ok(created)
            default: return nil
            }
        case ("templates", 2) where route[1] == "create":
            return ok(["id": Self.newId])
        case ("templates", 3):
            switch route[2] {
            case "update", "archive", "restore": return ok(["id": route[1]])
            case "assign":
                let dates = body["dates"] as? [String] ?? []
                let replaced = (body["replace_ids"] as? [String])?.count ?? 0
                return ok(["ids": newIds(dates.count), "dates": dates.sorted(), "replaced": replaced])
            case "start": return ok(created)
            default: return nil
            }
        case ("exercises", 2) where route[1] == "add-from-catalog":
            return addFromCatalog(body["catalog_ids"] as? [String] ?? [])
        case ("exercises", 2) where route[1] == "create":
            return ok(["id": Self.newId])
        case ("exercises", 3):
            switch route[2] {
            case "update", "archive", "restore": return ok(["id": route[1]])
            default: return nil
            }
        case ("activities", 3):
            let id = route[1]
            switch route[2] {
            case "confirm-link", "reject-link", "unlink": return ok(["id": id])
            case "link":
                // Only linking to a plan makes a session.
                let target = body["target"] as? [String: Any]
                if target?["type"] as? String == "plan" {
                    return ok(["id": id, "session_id": Self.newSessionId])
                }
                return ok(["id": id])
            case "complete": return ok(["id": id, "session_id": Self.newSessionId])
            case "add-workout", "replace":
                return ok(created.merging(["id": id]) { _, new in new })
            case "dismiss": return ok(["id": id])
            default: return nil
            }
        default: return nil
        }
    }

    private func addFromCatalog(_ ids: [String]) -> Answer {
        let items = object(fixture("catalog"))["items"] as? [[String: Any]] ?? []
        var rows: [[String: Any]] = []
        for id in ids {
            guard var row = items.first(where: { $0["id"] as? String == id }) else {
                return Answer(
                    status: 409, body: json(["error": "conflict", "message": "That exercise is not in the catalog."]))
            }
            row["catalog_id"] = id
            row["default_rest_s"] = NSNull()
            row["secondary_muscles"] = NSNull()
            rows.append(row)
        }
        return ok(["rows": rows])
    }

    private func newIds(_ count: Int) -> [String] {
        (0..<count).map { "00000000-0000-4000-8000-0000000\(String(format: "%05d", $0 + 1))" }
    }

    // MARK: - JSON

    private func object(_ data: Data) -> [String: Any] {
        guard let value = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            fatalError("UI-test mock: not a JSON object")
        }
        return value
    }

    private func json(_ value: [String: Any]) -> Data {
        do {
            return try JSONSerialization.data(withJSONObject: value)
        } catch {
            fatalError("UI-test mock: no JSON could be made: \(error)")
        }
    }

    private func ok(_ data: Data) -> Answer { Answer(status: 200, body: data) }

    private func ok(_ value: [String: Any]) -> Answer { ok(json(value)) }
}
#endif
