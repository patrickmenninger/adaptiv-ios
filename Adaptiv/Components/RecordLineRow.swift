import AdaptivKit
import SwiftUI

/// Record lines split by rules. A line that leads somewhere opens its workout or activity.
struct RecordLineList: View {
    let lines: [RecordLine]
    /// Tells lists apart in the UI tests; the lines' own ids repeat from one exercise to the next.
    let group: String

    var body: some View {
        VStack(spacing: 0) {
            ForEach(lines) { line in
                if line.id != lines.first?.id { RowDivider() }
                row(line)
                    .accessibilityIdentifier(AccessibilityID.recordLine(group, line.id))
            }
        }
    }

    @ViewBuilder private func row(_ line: RecordLine) -> some View {
        switch line.destination {
        case .session(let id)?:
            link(line, to: .session(id))
        case .activity(let id)?:
            link(line, to: .activity(id))
        case nil:
            RecordLineRow(line: line)
                .accessibilityElement(children: .combine)
        }
    }

    private func link(_ line: RecordLine, to route: AppRoute) -> some View {
        NavigationLink(value: route) {
            RecordLineRow(line: line)
        }
        .buttonStyle(.plain)
    }
}

/// Name and date on the left, the value and its note on the right; stacked at accessibility sizes.
struct RecordLineRow: View {
    let line: RecordLine
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout =
            isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.title)
                    .font(.app(.subheadline, .bold))
                if let meta = line.meta {
                    Text(meta)
                        .font(.app(.footnote))
                        .foregroundStyle(Theme.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
                Text(line.value)
                    .font(.app(.body, .heavy).monospacedDigit())
                if let note = line.note {
                    Text(note)
                        .font(.app(.footnote).monospacedDigit())
                        .foregroundStyle(Theme.muted)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(Theme.foreground)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }
}
