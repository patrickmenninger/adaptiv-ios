#if DEBUG
import Foundation
import os

/// What the coach writes changed, so that a later read of the settings shows it, as the server would.
private struct CoachChanges: Sendable {
    struct Token: Sendable {
        let label: String
        let scopes: [String]
    }

    var switches: [String: Bool] = [:]
    var made: [Token] = []
    var revoked: Set<String> = []
}

private let coachChanges = OSAllocatedUnfairLock(initialState: CoachChanges())

/// The mock's answers for Settings, weight, integrations, export and the week summary.
extension UITestRouter {
    func settingsRead(_ route: [String]) -> Answer? {
        switch route {
        case ["settings", "weight"]: recorded("weight")
        case ["integrations"]: recorded("integrations")
        case ["export"]: recorded("export")
        case ["week-summary"]: recorded("week-summary")
        default: nil
        }
    }

    /// The recorded settings with what was written since the launch.
    func settingsWithChanges() -> Answer {
        let changes = coachChanges.withLock { $0 }
        guard var view = dictionary(fixture("settings")), var profile = view["profile"] as? [String: Any],
            var tokens = view["tokens"] as? [[String: Any]]
        else { fatalError("UI-test mock: the recorded settings cannot be read") }
        for (name, enabled) in changes.switches { profile[name] = enabled }
        // Each switch moves the stamp, as the database does.
        if !changes.switches.isEmpty { profile["updated_at"] = "2027-01-01T00:00:00.000002+00:00" }
        for index in tokens.indices where changes.revoked.contains(tokens[index]["id"] as? String ?? "") {
            tokens[index]["revoked_at"] = "2026-12-23T10:00:00+00:00"
        }
        for made in changes.made {
            tokens.insert(
                [
                    "id": "00000000-0000-4000-8000-00000000f004", "label": made.label, "scopes": made.scopes,
                    "created_at": "2026-12-23T10:00:00+00:00", "last_used_at": NSNull(), "revoked_at": NSNull(),
                ], at: 0)
        }
        view["profile"] = profile
        view["tokens"] = tokens
        return made(view)
    }

    /// A made-up file for a recorded dataset; nil for any other.
    func exportFile(_ route: [String]) -> Answer? {
        guard route.count == 1, let view = dictionary(fixture("export")),
            let datasets = view["datasets"] as? [[String: Any]],
            datasets.contains(where: { $0["key"] as? String == route[0] })
        else { return nil }
        return Answer(
            status: 200, body: Data("id,name\r\n1,Example\r\n".utf8),
            headers: [
                "Content-Type": "text/csv; charset=utf-8",
                "Content-Disposition": "attachment; filename=\"adaptiv-\(route[0])-2026-12-23.csv\"",
            ])
    }

    func settingsWrite(_ route: [String], body: [String: Any]) -> Answer? {
        switch (route.first, route.count) {
        case ("settings", 2):
            switch route[1] {
            case "update": return made(["updated_at": "2027-01-01T00:00:00.000001+00:00"])
            case "coach-auto-apply", "coach-weekly-review", "coach-nutrition":
                let enabled = body["enabled"] as? Bool ?? false
                // "coach-nutrition" is the profile's "coach_nutrition_enabled".
                let name = route[1].replacingOccurrences(of: "-", with: "_") + "_enabled"
                coachChanges.withLock { $0.switches[name] = enabled }
                return made(["enabled": enabled])
            default: return nil
            }
        case ("coach-tokens", 2) where route[1] == "create":
            let token = CoachChanges.Token(
                label: body["label"] as? String ?? "", scopes: body["scopes"] as? [String] ?? [])
            coachChanges.withLock { $0.made.append(token) }
            return made([
                "id": "00000000-0000-4000-8000-00000000f004", "token": "ui-test-coach-token",
                "label": body["label"] as? String ?? "", "scopes": body["scopes"] as? [String] ?? [],
            ])
        case ("coach-tokens", 3) where route[2] == "revoke":
            coachChanges.withLock { _ = $0.revoked.insert(route[1]) }
            return made(["id": route[1]])
        case ("integrations", 3) where route[1] == "garmin":
            switch route[2] {
            case "key-expiry": return made(["key_expires_on": body["key_expires_on"] ?? NSNull()])
            case "sync":
                return made([
                    "activities": "succeeded", "wellness": "succeeded", "files": "succeeded",
                    "summary": "Sync finished.",
                ])
            default: return nil
            }
        default: return nil
        }
    }

    private func recorded(_ name: String) -> Answer { Answer(status: 200, body: fixture(name)) }

    private func dictionary(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private func made(_ value: [String: Any]) -> Answer {
        do {
            return Answer(status: 200, body: try JSONSerialization.data(withJSONObject: value))
        } catch {
            fatalError("UI-test mock: no JSON could be made: \(error)")
        }
    }
}
#endif
