#if DEBUG
import Foundation

/// The mocked API: the recorded answers for the reads and made-up ones for the writes.
struct UITestRouter: Sendable {
    struct Answer: Sendable {
        var status: Int
        var body: Data
        /// Over the usual `Content-Type` of JSON.
        var headers: [String: String] = [:]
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
        case "GET" where route.first == "export": return exportFile(Array(route.dropFirst()))
        case "GET" where route == ["usage"]: return ok(fixture("usage"))
        case "POST": return write(route, body: object(body))
        default: return nil
        }
    }

    // MARK: - Reads

    private func read(_ route: [String], query: [String: String]) -> Answer? {
        switch (route.first, route.count) {
        case ("home", 1): return ok(fixture("home"))
        case ("home", 2) where route[1] == "garmin-review": return ok(fixture("garmin-review"))
        case ("settings", 1): return settingsWithChanges()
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
        case ("recovery", 1): return recovery("recovery", query: query)
        case ("recovery", 2) where route[1] == "garmin": return recovery("recovery-garmin", query: query)
        case ("goals", 1): return ok(fixture("goals"))
        // A new goal shows as a recorded one with its id.
        case ("goals", 2) where route[1] == Self.newId: return newGoal()
        case ("goals", 2):
            return detail(route[1], key: "goal", of: ["goal-with-plan", "goal-with-request", "goal-with-review"])
        case ("goals", 3) where route[2] == "plan":
            return detail(route[1], key: "goal", of: ["plan-request-form", "plan-request-open"])
        case ("goals", 4) where route[2] == "plan":
            return detail(route[3], key: "proposal", of: ["plan-review", "plan-review-stale", "plan-review-unreadable"])
        case ("coach", 1): return ok(fixture("coach"))
        case ("coach", 2) where route[1] == "reports": return reports(query: query)
        case ("coach", 2) where route[1] == "memory": return ok(fixture("coach-memory"))
        case ("coach", 3) where route[1] == "reports":
            return detail(route[2], key: "report", of: ["coach-report"])
        case ("coach", 3) where route[1] == "proposals": return proposal(route[2])
        case ("sessions", 2):
            let names = [
                "session-strength", "session-cardio", "session-garmin", "session-live-strength",
                "session-live-cardio",
            ]
            return detail(route[1], key: "session", of: names)
        default: return settingsRead(route)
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

    /// The 7-day recording for a week, else the 30-day one, saying the range that was asked for. Training
    /// load is recorded for 30 days only, and cut for a week.
    private func recovery(_ name: String, query: [String: String]) -> Answer {
        let range = query["range"].flatMap(Int.init) ?? 30
        let recorded = name == "recovery" && range == 7 ? 7 : 30
        var view = object(fixture("\(name)-\(recorded)"))
        view["range"] = range
        if let days = view["load"] as? [[String: Any]] {
            let kept = Array(days.suffix(range))
            view["load"] = kept
            view["from"] = kept.first?["date"]
        }
        return ok(json(view))
    }

    /// The recorded reviews, or nothing older.
    private func reports(query: [String: String]) -> Answer {
        guard query["before"] != nil else { return ok(fixture("coach-reports")) }
        var view = object(emptied(object(fixture("coach-reports")), list: "rows"))
        view["older"] = true
        return ok(json(view))
    }

    private func proposal(_ id: String) -> Answer? {
        let pointer = fixture("proposal-plan")
        if object(pointer)["proposalId"] as? String == id { return ok(pointer) }
        return detail(
            id, key: "proposal",
            of: [
                "proposal-revise", "proposal-edit", "proposal-remove", "proposal-create", "proposal-blocked",
                "proposal-decided",
            ])
    }

    private func newGoal() -> Answer {
        var view = object(fixture("goal-with-request"))
        var goal = view["goal"] as? [String: Any] ?? [:]
        goal["id"] = Self.newId
        view["goal"] = goal
        return ok(json(view))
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
        case ("goals", _): return goalWrite(route, body: body)
        case ("plan-requests", 3):
            switch route[2] {
            case "cancel": return ok(["id": route[1]])
            case "retry": return ok(coachStarted(route[1]))
            default: return nil
            }
        case ("plans", 3) where route[2] == "cancel":
            return ok([
                "id": route[1], "skipped_workouts": 2, "phases_trimmed": 1, "phases_deleted": 1,
                "proposals_expired": 0, "requests_cancelled": 0,
            ])
        case ("plan-proposals", 3):
            switch route[2] {
            case "apply": return applied(route[1], body: body)
            case "reject": return ok(["id": route[1]])
            case "request-changes": return ok(coachStarted(Self.newId))
            default: return nil
            }
        case ("coach", 4) where route[1] == "proposals":
            switch route[3] {
            case "approve": return approved(route[2])
            case "reject": return ok(["id": route[2]])
            default: return nil
            }
        case ("coach", 4) where route[1] == "memory" && route[3] == "delete":
            return ok(["id": route[2]])
        default: return settingsWrite(route, body: body)
        }
    }

    /// What the recorded proposal would change: its workouts revised, or new ones added.
    private func approved(_ id: String) -> Answer {
        let view = proposal(id).map { object($0.body) } ?? [:]
        let diff = view["diff"] as? [String: Any]
        let targets = view["targets"] as? [String] ?? []
        let type = diff?["type"] as? String
        let revised: [[String: Any]] = type == "revise" ? targets.map { ["workout_id": $0, "revision": 2] } : []
        return ok([
            "id": id, "applied_revision": revised.isEmpty ? NSNull() as Any : 2, "revised": revised,
            "created": type == "create" ? [Self.newWorkoutId] : [], "skipped": type == "remove" ? targets : [],
        ])
    }

    private func goalWrite(_ route: [String], body: [String: Any]) -> Answer? {
        switch route.count {
        case 2 where route[1] == "create": return ok(["id": Self.newId])
        case 3:
            let id = route[1]
            switch route[2] {
            case "update": return ok(["id": id, "updated_at": "2026-01-01T00:00:00.000001+00:00"])
            case "status": return ok(["id": id, "status": body["status"] as? String ?? "active"])
            case "make-primary": return ok(["id": id, "starts_later": NSNull()])
            default: return nil
            }
        case 4 where route[2] == "milestones" && route[3] == "create": return ok(["id": Self.newId])
        case 4 where route[2] == "plan-requests" && route[3] == "create": return ok(coachStarted(Self.newId))
        case 5 where route[2] == "milestones" && (route[4] == "update" || route[4] == "delete"):
            return ok(["id": route[3]])
        default: return nil
        }
    }

    private func coachStarted(_ id: String) -> [String: Any] {
        ["id": id, "start": ["outcome": "fired", "error": NSNull()] as [String: Any]]
    }

    /// The counts of the recorded reviewable plan, less what was turned down.
    private func applied(_ id: String, body: [String: Any]) -> Answer {
        let review = object(fixture("plan-review"))
        let plan = review["plan"] as? [String: Any]
        let goal = review["goal"] as? [String: Any]
        let milestones = body["milestones"] as? [[String: Any]] ?? []
        let conflicts = body["conflicts"] as? [[String: Any]] ?? []
        return ok([
            "id": id, "goal_id": goal?["id"] as? String ?? "",
            "phases": (plan?["phases"] as? [Any])?.count ?? 0,
            "milestones": milestones.filter { $0["keep"] as? Bool == true }.count,
            "workouts": (plan?["workouts"] as? [Any])?.count ?? 0,
            "replaced": conflicts.filter { $0["action"] as? String == "replace" }.count,
        ])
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
