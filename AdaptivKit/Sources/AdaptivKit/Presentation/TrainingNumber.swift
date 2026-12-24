import Foundation

/// A number of the Training numbers page: its words, its field and how it reads.
public enum TrainingNumber: String, Sendable, Hashable, CaseIterable {
    case maxHr, ftp, css, thresholdPace

    public var title: String {
        switch self {
        case .maxHr: "Max heart rate"
        case .ftp: "Bike FTP"
        case .css: "Swim CSS"
        case .thresholdPace: "Run threshold"
        }
    }

    public var field: SettingsField {
        switch self {
        case .maxHr: .maxHr
        case .ftp: .ftp
        case .css: .css
        case .thresholdPace: .thresholdPace
        }
    }

    public var path: any WritableKeyPath<SettingsFields, String> & Sendable {
        switch self {
        case .maxHr: \SettingsFields.maxHr
        case .ftp: \SettingsFields.ftp
        case .css: \SettingsFields.css
        case .thresholdPace: \SettingsFields.thresholdPace
        }
    }

    /// Times need a colon, which the number pad lacks.
    public var isTime: Bool { self == .css || self == .thresholdPace }

    /// - Parameter pace: The saved pace unit, which the threshold is shown and typed in.
    public func unit(_ pace: PaceUnit) -> String {
        switch self {
        case .maxHr: "bpm"
        case .ftp: "W"
        case .css: "/100 m"
        case .thresholdPace: "/\(pace.rawValue)"
        }
    }

    public func placeholder(_ pace: PaceUnit) -> String {
        switch self {
        case .maxHr: "bpm"
        case .ftp: "watts"
        case .css: "1:45"
        case .thresholdPace: pace == .mi ? "7:30" : "4:40"
        }
    }

    public func help(_ pace: PaceUnit) -> String {
        switch self {
        case .maxHr: SettingsText.maxHrHelp
        case .ftp: "Watts. Also feeds the app's effort estimate."
        case .css: "Critical swim speed, as m:ss per 100 m."
        case .thresholdPace: "Running lactate threshold pace, as m:ss per \(pace.rawValue)."
        }
    }

    /// "188 bpm", "1:45 /100 m" or "Not set".
    public func display(_ draft: SettingsDraft, fields: SettingsFields) -> String {
        let text = fields[keyPath: path]
        return text.isEmpty ? SettingsText.notSet : "\(text) \(unit(draft.thresholdUnit))"
    }
}
