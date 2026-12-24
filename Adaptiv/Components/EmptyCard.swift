import SwiftUI

struct EmptyCard: View {
    let title: String
    var hint: String?

    var body: some View {
        VStack(spacing: 4) {
            Text(title)
                .fontWeight(.medium)
                .foregroundStyle(Theme.foreground)
            if let hint {
                Text(hint)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 20)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
        .card()
        .accessibilityElement(children: .combine)
    }
}
