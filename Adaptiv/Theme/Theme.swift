import AdaptivKit
import SwiftUI
import UIKit

/// The web app's colour tokens as colours that follow the system appearance.
/// Values are in `ThemeToken` (AdaptivKit).
enum Theme {
    static let bg = color(.bg)
    static let homeTop = color(.homeTop)
    static let soft = color(.soft)
    static let soft2 = color(.soft2)
    static let sheet = color(.sheet)
    /// `--text`.
    static let foreground = color(.text)
    static let muted = color(.muted)
    static let muted2 = color(.muted2)
    static let line = color(.line)
    static let faint = color(.faint)
    static let cell = color(.cell)
    static let structure = color(.structure)
    static let structureText = color(.structureText)
    static let accent = color(.accent)
    static let accentText = color(.accentText)
    static let good = color(.good)
    static let scrim = color(.scrim)
    static let cLift = color(.cLift)
    static let cRun = color(.cRun)
    static let cSwim = color(.cSwim)
    static let cBike = color(.cBike)
    static let cOther = color(.cOther)
    static let onWorkout = color(.onWorkout)
    static let danger = color(.danger)
    static let warn = color(.warn)
    static let info = color(.info)
    static let mSleep = color(.mSleep)
    static let mHrv = color(.mHrv)
    static let mBattery = color(.mBattery)
    static let mRhr = color(.mRhr)
    static let stDeep = color(.stDeep)
    static let stLight = color(.stLight)
    static let stRem = color(.stRem)
    static let stAwake = color(.stAwake)
    static let primary = color(.primary)
    static let onPrimary = color(.onPrimary)

    private static func color(_ token: ThemeToken) -> Color {
        let dark = token.dark
        let light = token.light
        return Color(
            uiColor: UIColor { traits in
                let value = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
            })
    }
}
