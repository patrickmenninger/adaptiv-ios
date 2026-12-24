import AdaptivKit
import SwiftUI

/// Which type a new general workout is.
struct NewTemplateScreen: View {
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Choose a type to build a reusable workout.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                WorkoutTypeGrid { type in
                    navigator.open(.newTemplateType(type))
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .navigationTitle("New workout")
        .navigationBarTitleDisplayMode(.inline)
    }
}
