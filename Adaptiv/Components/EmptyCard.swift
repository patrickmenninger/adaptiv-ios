import SwiftUI

/// Nothing to show: a few calm words in the middle.
struct EmptyCard: View {
    let title: String
    var hint: String?

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.dm(17, .semibold))
                .foregroundStyle(Theme.foreground)
            if let hint {
                Text(hint)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
