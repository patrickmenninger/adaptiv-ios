import SwiftUI

/// A screen that is not built yet, and says so.
struct PlaceholderView: View {
    let title: String
    var message = "This screen comes in a later update."

    var body: some View {
        ScrollView {
            EmptyCard(title: message, hint: "Until then, use the web app.")
                .padding(16)
        }
        .screenBackground()
        .navigationTitle(title)
    }
}
