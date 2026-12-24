import Foundation

/// The settings screen's words, and how a refused save is shown.
public enum SettingsText {
    public static let subtitle = "Profile, units and coach access."
    public static let themeHelp = "Match iPhone follows your device. Saved on this device only."
    public static let weekStartHelp =
        "Calendar weeks, Home's week, weekly totals and your coach's weeks start on this day. Nothing you planned moves."
    public static let maxHrHelp = "Used for the app's effort estimate and by your coach."
    public static let thresholdHelp =
        "Your coach uses these to set targets in your workouts. FTP also feeds the app's effort estimate. Leave blank what you don't know."

    public static let saved = "Settings saved."
    public static let fixFields = "Please fix the highlighted fields."
    public static let conflict =
        "Your settings changed on another device since you opened this screen. Reload to see the latest settings."
    /// A change that met a conflict, after the latest settings were read.
    public static let conflictReloaded =
        "Your settings changed on another device, so this change was not saved. The latest settings are shown now."
    public static let notSaved = "Your settings were not saved. Try again."
    public static let unsure = "Not sure your settings were saved. Check before trying again."

    public static let notSet = "Not set"

    /// The place of an IANA name: "America/New_York" is "New York".
    public static func place(_ timezone: String) -> String {
        (timezone.split(separator: "/").last.map(String.init) ?? timezone).replacingOccurrences(of: "_", with: " ")
    }

    public static func weekday(_ day: WeekStart) -> String {
        day.name.capitalized
    }

    public static func weightUnit(_ unit: WeightUnit) -> String {
        unit == .kg ? "Kilograms (kg)" : "Pounds (lb)"
    }

    public static func distanceUnit(_ unit: DistanceUnit) -> String {
        unit == .km ? "Kilometres (km)" : "Miles (mi)"
    }

    public static func paceUnit(_ unit: PaceUnit) -> String {
        unit == .km ? "Per kilometre (/km)" : "Per mile (/mi)"
    }

    /// The server's refusal: its sentences go under their fields where that can be told, else they stay
    /// with the message. `details` holds one sentence per field, in the order of `issues`.
    public static func refusal(
        message: String?, details: [String], issues: [APIIssue]
    ) -> (problems: SettingsProblems, message: String, details: [String]) {
        var keys: [String] = []
        for issue in issues {
            if case .key(let key) = issue.path.first, !keys.contains(key) { keys.append(key) }
        }
        let fields = keys.compactMap(SettingsField.init(rawValue:))
        let text = message ?? notSaved
        guard !fields.isEmpty, fields.count == keys.count, fields.count == details.count else {
            return (SettingsProblems(), text, details)
        }
        return (SettingsProblems(Dictionary(uniqueKeysWithValues: zip(fields, details))), text, [])
    }
}

/// The timezone names the picker offers.
public enum TimezoneChoices {
    /// The names the device knows, "UTC", and `extra`: a stored name the device may not know.
    public static func list(known: [String], extra: [String]) -> [String] {
        Set(known + ["UTC"] + extra.filter { !$0.isEmpty }).sorted()
    }

    /// A space finds an underscore, so that "new york" finds America/New_York.
    public static func matching(_ query: String, in names: [String]) -> [String] {
        func plain(_ text: String) -> String {
            text.replacingOccurrences(of: "_", with: " ").lowercased()
        }
        let wanted = plain(query.trimmingCharacters(in: .whitespacesAndNewlines))
        return wanted.isEmpty ? names : names.filter { plain($0).contains(wanted) }
    }
}
