import SwiftUI

/// The app's icon as a tile, light or dark with the app.
struct LogoMark: View {
    private let side: CGFloat = 84

    var body: some View {
        Image("Logo")
            .resizable()
            .frame(width: side, height: side)
            // The corners iOS gives an icon.
            .clipShape(RoundedRectangle(cornerRadius: side * 0.225, style: .continuous))
            .accessibilityLabel("adaptiv")
    }
}
