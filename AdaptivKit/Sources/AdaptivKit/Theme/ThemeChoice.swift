/// The theme chosen on this device: the web app's `lib/theme.ts`.
public enum ThemeChoice: String, Sendable, CaseIterable {
    case system, dark, light

    public static let defaultsKey = "adaptiv.theme"

    /// Nothing stored, or a value this build does not know, is the system's.
    public init(stored: String?) {
        self = stored.flatMap(ThemeChoice.init(rawValue:)) ?? .system
    }

    public var label: String { self == .system ? "Match iPhone" : rawValue.capitalized }
}
