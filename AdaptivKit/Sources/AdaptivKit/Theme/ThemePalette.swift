/// One colour value: `0xRRGGBB` and an opacity.
public struct ThemeValue: Sendable, Equatable {
    public let rgb: UInt32
    public let alpha: Double

    public init(_ rgb: UInt32, alpha: Double = 1) {
        self.rgb = rgb
        self.alpha = alpha
    }

    public var red: Double { Double((rgb >> 16) & 0xFF) / 255 }
    public var green: Double { Double((rgb >> 8) & 0xFF) / 255 }
    public var blue: Double { Double(rgb & 0xFF) / 255 }
}

/// The colour tokens of the web app's `globals.css`. The raw value is the CSS name without `--`.
/// Roles are in adaptiv `architecture.md` section 18.2.
public enum ThemeToken: String, CaseIterable, Sendable {
    case bg
    case homeTop = "home-top"
    case soft
    case soft2 = "soft-2"
    case sheet
    case text
    case muted
    case muted2 = "muted-2"
    case line
    case faint
    case cell
    case structure
    case structureText = "structure-text"
    case accent
    case accentText = "accent-text"
    case good
    case scrim
    case cLift = "c-lift"
    case cRun = "c-run"
    case cSwim = "c-swim"
    case cBike = "c-bike"
    case cOther = "c-other"
    case onWorkout = "on-workout"
    case danger
    case warn
    case info
    case mSleep = "m-sleep"
    case mHrv = "m-hrv"
    case mBattery = "m-battery"
    case mRhr = "m-rhr"
    case stDeep = "st-deep"
    case stLight = "st-light"
    case stRem = "st-rem"
    case stAwake = "st-awake"
    case primary
    case onPrimary = "on-primary"

    public var dark: ThemeValue { values.dark }
    public var light: ThemeValue { values.light }

    /// The one table of colour values.
    private var values: (dark: ThemeValue, light: ThemeValue) {
        switch self {
        case .bg: (ThemeValue(0x0A0C12), ThemeValue(0xFFFFFF))
        case .homeTop: (ThemeValue(0x0A0C12), ThemeValue(0xF2F3F6))
        case .soft: (ThemeValue(0x1A1E27), ThemeValue(0xF2F3F6))
        case .soft2: (ThemeValue(0x242A37), ThemeValue(0xE4E7EE))
        case .sheet: (ThemeValue(0x1A1E27), ThemeValue(0xFFFFFF))
        case .text: (ThemeValue(0xEEF1F6), ThemeValue(0x12151B))
        case .muted: (ThemeValue(0xA3ABBA), ThemeValue(0x5D6472))
        case .muted2: (ThemeValue(0x7F8899), ThemeValue(0x6B7280))
        case .line: (ThemeValue(0xFFFFFF, alpha: 0.1), ThemeValue(0x12151B, alpha: 0.1))
        case .faint: (ThemeValue(0xFFFFFF, alpha: 0.07), ThemeValue(0x12151B, alpha: 0.05))
        case .cell: (ThemeValue(0xFFFFFF, alpha: 0.08), ThemeValue(0x12151B, alpha: 0.05))
        case .structure: (ThemeValue(0x4F5FE0), ThemeValue(0x4F63D9))
        case .structureText: (ThemeValue(0x8492FF), ThemeValue(0x4357CC))
        case .accent: (ThemeValue(0xFF6A4D), ThemeValue(0xE0452B))
        case .accentText: (ThemeValue(0xFF8A70), ThemeValue(0xC43A22))
        case .good: (ThemeValue(0x2FD58A), ThemeValue(0x0A8550))
        case .scrim: (ThemeValue(0x000000, alpha: 0.7), ThemeValue(0x000000, alpha: 0.38))
        case .cLift: (ThemeValue(0x9D7BFF), ThemeValue(0x7A55E0))
        case .cRun: (ThemeValue(0x2FD58A), ThemeValue(0x16A06A))
        case .cSwim: (ThemeValue(0x22C3E6), ThemeValue(0x0F80B0))
        case .cBike: (ThemeValue(0xFFB020), ThemeValue(0xC48A10))
        case .cOther: (ThemeValue(0x9AA0A8), ThemeValue(0x7A808A))
        case .onWorkout: (ThemeValue(0x000000), ThemeValue(0xFFFFFF))
        case .danger: (ThemeValue(0xFF8A70), ThemeValue(0xC43A22))
        case .warn: (ThemeValue(0xFFB020), ThemeValue(0x8A5A00))
        case .info: (ThemeValue(0x8492FF), ThemeValue(0x4357CC))
        case .mSleep: (ThemeValue(0x6F80FF), ThemeValue(0x4F63D9))
        case .mHrv: (ThemeValue(0xFF5CA8), ThemeValue(0xC2418F))
        case .mBattery: (ThemeValue(0xFFC23A), ThemeValue(0xB8860B))
        case .mRhr: (ThemeValue(0x22C3E6), ThemeValue(0x0F80B0))
        case .stDeep: (ThemeValue(0x4F58E8), ThemeValue(0x3F49D6))
        case .stLight: (ThemeValue(0x22A9D0), ThemeValue(0x1590B5))
        case .stRem: (ThemeValue(0xB04AE6), ThemeValue(0x9B3FD0))
        case .stAwake: (ThemeValue(0xF2649F), ThemeValue(0xD94D8A))
        case .primary: (ThemeValue(0xFFFFFF), ThemeValue(0x12151B))
        case .onPrimary: (ThemeValue(0x0A0C12), ThemeValue(0xFFFFFF))
        }
    }
}
