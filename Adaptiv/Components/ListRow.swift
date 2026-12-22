import SwiftUI

/// The web app's list row: symbol, title, muted lines and a chevron. At accessibility text sizes the
/// text goes below the symbol. For use as the label of a link.
struct ListRow<Meta: View>: View {
    let symbol: String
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
                        icon
                        Spacer()
                        chevron
                    }
                    text
                }
            } else {
                HStack(spacing: 14) {
                    icon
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

    private var icon: some View {
        Image(systemName: symbol)
            .font(.title2)
            .foregroundStyle(color)
            .frame(minWidth: symbolWidth)
            .accessibilityHidden(true)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.foreground)
            meta()
                .font(.footnote)
                .foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var chevron: some View {
        Image(systemName: "chevron.forward")
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Theme.muted)
            .accessibilityHidden(true)
    }
}
