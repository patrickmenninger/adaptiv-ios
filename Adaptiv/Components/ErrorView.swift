import SwiftUI

/// A failed load: what happened and, when it can help, "Try again".
struct ErrorView: View {
    let title: String
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.app(.title3, .bold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            if let retry {
                Button("Try again", action: retry)
                    .buttonStyle(AccentButtonStyle())
                    .padding(.top, 8)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
        .multilineTextAlignment(.center)
        .padding(20)
        .frame(maxWidth: .infinity)
        .card()
    }
}
