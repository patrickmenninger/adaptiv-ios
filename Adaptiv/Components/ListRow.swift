import SwiftUI

/// The web app's list row: icon, title, muted lines and a chevron. At accessibility text sizes the
/// text goes below the symbol. For use as the label of a link.
struct ListRow<Meta: View>: View {
    let icon: Icon
    let color: Color
    let title: String
    @ViewBuilder let meta: () -> Meta
    // Not private, or the memberwise initializer would be.
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var symbolWidth: CGFloat = 36

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        iconView
                        Spacer()
                        chevron
                    }
                    text
                }
            } else {
                HStack(spacing: 14) {
                    iconView
                    text
                    chevron
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var iconView: some View {
        icon.view(26)
            .foregroundStyle(color)
            .frame(minWidth: symbolWidth)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            meta()
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.app(.footnote, .semibold))
            .foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
    }
}
