import AdaptivKit
import SwiftUI

/// "Reorder exercises": up and down for every card; a superset moves as one.
struct LoggerReorderCard: View {
    static let anchor = "logger.reorder"

    let log: SessionLog
    let state: LoggerState
    let move: (UUID, Int) -> Void
    let done: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("Reorder exercises")
                    .font(.app(.headline))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                LoggerQuietButton(text: "Done", action: done)
                    .accessibilityIdentifier(AccessibilityID.loggerReorderDone)
            }
            ForEach(Array(log.blocks.enumerated()), id: \.element.id) { index, block in
                row(block, place: index + 1)
            }
        }
        .padding(12)
        .card()
        .id(Self.anchor)
    }

    private func row(_ block: LogBlock, place: Int) -> some View {
        let name = state.name(of: block)
        let label = state.supersetLabels[block.id]
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(Theme.foreground)
                if let label {
                    Text("Superset \(label)")
                        .font(.app(.caption, .semibold))
                        .foregroundStyle(Theme.structureText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.loggerReorderName(place))
            arrow(block, -1, "arrow.up", "Move \(name) up", AccessibilityID.loggerMoveUp(place))
            arrow(block, 1, "arrow.down", "Move \(name) down", AccessibilityID.loggerMoveDown(place))
        }
        .padding(.vertical, 4)
        .padding(.leading, label == nil ? 0 : 8)
        .overlay(alignment: .leading) {
            if label != nil { Theme.structureText.frame(width: 3) }
        }
    }

    private func arrow(_ block: LogBlock, _ direction: Int, _ symbol: String, _ label: String, _ id: String)
        -> some View
    {
        let canMove = Superset.canMoveUnit(log.blocks, block.id, direction)
        return Button {
            move(block.id, direction)
        } label: {
            Image(systemName: symbol)
                .foregroundStyle(Theme.foreground)
                .frame(width: 44, height: 44)
                .overlay(Circle().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!canMove)
        .opacity(canMove ? 1 : 0.4)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}
