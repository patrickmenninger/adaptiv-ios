import SwiftUI

/// A screen that is not built yet, and says so.
struct PlaceholderView: View {
    let title: String
    var message = "This screen comes in a later update."
    var hint = "Until then, use the web app."

    var body: some View {
        ScrollView {
            EmptyCard(title: message, hint: hint)
                .padding(16)
        }
        .screenBackground()
        .navigationTitle(title)
    }
}
