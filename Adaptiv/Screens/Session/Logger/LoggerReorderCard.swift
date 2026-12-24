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
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                SectionTitle(title: "Reorder exercises")
                Button("Done", action: done)
                    .buttonStyle(.pill())
                    .accessibilityIdentifier(AccessibilityID.loggerReorderDone)
            }
            .padding(.bottom, 8)
            ForEach(Array(log.blocks.enumerated()), id: \.element.id) { index, block in
                row(block, place: index + 1)
            }
        }
        .id(Self.anchor)
    }

    private func row(_ block: LogBlock, place: Int) -> some View {
        let name = state.name(of: block)
        let label = state.supersetLabels[block.id]
        return HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name)
                    .font(.dm(17, .semibold))
                    .foregroundStyle(Theme.foreground)
                if let label {
                    Text("Superset \(label)")
                        .font(.dm(14, .semibold))
                        .foregroundStyle(Theme.structureText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.loggerReorderName(place))
            arrow(block, -1, .chevronUp, "Move \(name) up", AccessibilityID.loggerMoveUp(place))
            arrow(block, 1, .chevronDown, "Move \(name) down", AccessibilityID.loggerMoveDown(place))
        }
        .padding(.vertical, 10)
        .padding(.leading, label == nil ? 0 : 11)
        .overlay(alignment: .leading) {
            if label != nil { Theme.structureText.frame(width: 3) }
        }
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func arrow(_ block: LogBlock, _ direction: Int, _ icon: Icon, _ label: String, _ id: String)
        -> some View
    {
        let canMove = Superset.canMoveUnit(log.blocks, block.id, direction)
        return CircleButton(icon: icon, label: label, identifier: id) { move(block.id, direction) }
            .disabled(!canMove)
            .opacity(canMove ? 1 : 0.4)
    }
}
