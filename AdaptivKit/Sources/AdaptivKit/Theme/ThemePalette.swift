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

/// The colours of the design, in the dark and the light mode. The sports are the same in both.
public enum ThemeToken: String, CaseIterable, Sendable {
    case bg
    case homeTop
    case soft
    case soft2
    case sheet
    case text
    case muted
    case muted2
    case line
    case faint
    case cell
    case structure
    case structureText
    case accent
    case accentText
    case good
    case scrim
    case cLift
    case cRun
    case cSwim
    case cBike
    case cOther
    case onWorkout
    case danger
    case warn
    case info
    case mSleep
    case mHrv
    case mBattery
    case mRhr
    case stDeep
    case stLight
    case stRem
    case stAwake
    case primary
    case onPrimary
    case pill
    case nav
    case navActive
    case skyTop
    case skyBottom
    case skyGlow
    case skyEdge
    case skyText
    case skyLow
    case handle
    case panelTop
    case panelBottom
    case planBar
    case doneBar
    case dashed
    case heat0
    case heat1
    case heat2
    case heat3
    case heat4

    public var dark: ThemeValue { values.dark }
    public var light: ThemeValue { values.light }

    /// The one table of colour values.
    private var values: (dark: ThemeValue, light: ThemeValue) {
        switch self {
        case .bg: (ThemeValue(0x0A0D13), ThemeValue(0xFFFFFF))
        case .homeTop: (ThemeValue(0x07142F), ThemeValue(0x1A5FB8))
        case .soft: (ThemeValue(0x1A212D), ThemeValue(0xEEF1F5))
        case .soft2: (ThemeValue(0x232A37), ThemeValue(0xE3E8F0))
        case .sheet: (ThemeValue(0x181F2C), ThemeValue(0xFFFFFF))
        case .text: (ThemeValue(0xF1F5FB), ThemeValue(0x1B1E24))
        case .muted: (ThemeValue(0x99A5B8), ThemeValue(0x6A717D))
        case .muted2: (ThemeValue(0x99A5B8), ThemeValue(0x6A717D))
        case .line: (ThemeValue(0x1F2530), ThemeValue(0xE6E9EF))
        case .faint: (ThemeValue(0x171D28), ThemeValue(0xEDF0F5))
        case .cell: (ThemeValue(0x171D28), ThemeValue(0xEDF0F5))
        case .structure: (ThemeValue(0x2468C2), ThemeValue(0x1A5FB8))
        case .structureText: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .accent: (ThemeValue(0x2468C2), ThemeValue(0x1A5FB8))
        case .accentText: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .good: (ThemeValue(0x5FBF95), ThemeValue(0x2F7D5A))
        case .scrim: (ThemeValue(0x000000, alpha: 0.62), ThemeValue(0x0A101C, alpha: 0.5))
        case .cLift: (ThemeValue(0x7868B4), ThemeValue(0x7868B4))
        case .cRun: (ThemeValue(0x3D8F6A), ThemeValue(0x3D8F6A))
        case .cSwim: (ThemeValue(0x358BA6), ThemeValue(0x358BA6))
        case .cBike: (ThemeValue(0xC4613A), ThemeValue(0xC4613A))
        case .cOther: (ThemeValue(0x7D8694), ThemeValue(0x737B88))
        case .onWorkout: (ThemeValue(0xFFFFFF), ThemeValue(0xFFFFFF))
        case .danger: (ThemeValue(0xFF9B8E), ThemeValue(0xB3372B))
        case .warn: (ThemeValue(0xFFC27A), ThemeValue(0x8A5A00))
        case .info: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .mSleep: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .mHrv: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .mBattery: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .mRhr: (ThemeValue(0x8AB8F7), ThemeValue(0x1A5FB8))
        case .stDeep: (ThemeValue(0x2F6BE0), ThemeValue(0x051538))
        case .stLight: (ThemeValue(0x8FC6FF), ThemeValue(0xB5DBFF))
        case .stRem: (ThemeValue(0xD65FE0), ThemeValue(0xF58BE2))
        case .stAwake: (ThemeValue(0xFFC9EA), ThemeValue(0xFFE9F5))
        case .primary: (ThemeValue(0x2468C2), ThemeValue(0x1A5FB8))
        case .onPrimary: (ThemeValue(0xFFFFFF), ThemeValue(0xFFFFFF))
        case .pill: (ThemeValue(0x17294A), ThemeValue(0xE4EEFB))
        case .nav: (ThemeValue(0x232B3A), ThemeValue(0x1B1E24))
        case .navActive: (ThemeValue(0x8AB8F7), ThemeValue(0x8AB8F7))
        case .skyTop: (ThemeValue(0x07142F), ThemeValue(0x1A5FB8))
        case .skyBottom: (ThemeValue(0x091A3A), ThemeValue(0x2465BC))
        case .skyGlow: (ThemeValue(0x122850), ThemeValue(0x5E9CE8))
        case .skyEdge: (ThemeValue(0x245BAF), ThemeValue(0x2465BC))
        case .skyText: (ThemeValue(0xDCE9FA), ThemeValue(0xDCE9FA))
        case .skyLow: (ThemeValue(0xFFC27A), ThemeValue(0xFFC27A))
        case .handle: (ThemeValue(0x465062), ThemeValue(0xCCD2DB))
        case .panelTop: (ThemeValue(0x2F6FCB), ThemeValue(0x4B87D6))
        case .panelBottom: (ThemeValue(0x1B4A95), ThemeValue(0x1A5FB8))
        case .planBar: (ThemeValue(0x1F3F73), ThemeValue(0xCFE0F7))
        case .doneBar: (ThemeValue(0x5F9CEC), ThemeValue(0x1A5FB8))
        case .dashed: (ThemeValue(0x4A5A76), ThemeValue(0xAAB6C6))
        case .heat0: (ThemeValue(0x171D28), ThemeValue(0xEDF0F5))
        case .heat1: (ThemeValue(0x17376B), ThemeValue(0xC3DAF7))
        case .heat2: (ThemeValue(0x2459A6), ThemeValue(0x86B3EC))
        case .heat3: (ThemeValue(0x4C8BE0), ThemeValue(0x3F7FD2))
        case .heat4: (ThemeValue(0xA9CDFF), ThemeValue(0x164C98))
        }
    }
}
