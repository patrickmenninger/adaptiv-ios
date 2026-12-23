#if DEBUG
import Foundation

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
            case "update": return made(["updated_at": "2026-01-01T00:00:00.000001+00:00"])
            case "coach-auto-apply", "coach-weekly-review", "coach-nutrition":
                return made(["enabled": body["enabled"] as? Bool ?? false])
            default: return nil
            }
        case ("coach-tokens", 2) where route[1] == "create":
            return made([
                "id": "00000000-0000-4000-8000-00000000f004", "token": "ui-test-coach-token",
                "label": body["label"] as? String ?? "", "scopes": body["scopes"] as? [String] ?? [],
            ])
        case ("coach-tokens", 3) where route[2] == "revoke":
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
