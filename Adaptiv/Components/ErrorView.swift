import SwiftUI

/// A failed load: what happened and, when it can help, "Try again".
struct ErrorView: View {
    let title: String
    let message: String
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.dm(20, .bold))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Text(message)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
            if let retry {
                Button("Try again", action: retry)
                    .buttonStyle(.pill())
                    .padding(.top, 10)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }
}
