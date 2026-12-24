import AdaptivKit
import SwiftUI
import UIKit

/// The design's colours, following the light or dark mode.
/// Values are in `ThemeToken` (AdaptivKit).
enum Theme {
    static let bg = color(.bg)
    static let homeTop = color(.homeTop)
    static let soft = color(.soft)
    static let soft2 = color(.soft2)
    static let sheet = color(.sheet)
    static let foreground = color(.text)
    static let muted = color(.muted)
    static let muted2 = color(.muted2)
    /// What stands in an empty field.
    static let placeholder = color(.muted).opacity(0.6)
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
    static let pill = color(.pill)
    static let nav = color(.nav)
    static let navActive = color(.navActive)
    static let skyTop = color(.skyTop)
    static let skyBottom = color(.skyBottom)
    static let skyGlow = color(.skyGlow)
    static let skyEdge = color(.skyEdge)
    static let skyText = color(.skyText)
    static let skyLow = color(.skyLow)
    static let handle = color(.handle)
    static let panelTop = color(.panelTop)
    static let panelBottom = color(.panelBottom)
    static let planBar = color(.planBar)
    static let doneBar = color(.doneBar)
    static let dashed = color(.dashed)
    static let heat0 = color(.heat0)
    static let heat1 = color(.heat1)
    static let heat2 = color(.heat2)
    static let heat3 = color(.heat3)
    static let heat4 = color(.heat4)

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
