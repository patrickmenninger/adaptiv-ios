import AdaptivKit
import SwiftUI

/// The month as weeks of cells. A `Grid`, so that every cell exists for VoiceOver.
struct MonthGridView: View {
    let month: CalendarMonthSummary
    let open: (CalendarDate) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            grid
                // Seven columns cannot grow further; each cell is spoken in full.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            VStack(alignment: .leading, spacing: 2) {
                Text("Filled = done · Dashed = planned · ✕ = missed")
                Text("Effort is an app estimate")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Theme.muted2)
        }
    }

    private var grid: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                ForEach(month.headers.indices, id: \.self) { index in
                    Text(month.headers[index])
                        .font(.caption2.weight(.heavy))
                        .foregroundStyle(Theme.muted2)
                        .frame(maxWidth: .infinity)
                        .accessibilityHidden(true)
                }
            }
            ForEach(month.weeks.indices, id: \.self) { index in
                GridRow {
                    ForEach(month.weeks[index]) { cell in
                        MonthCellView(cell: cell) { open(cell.date) }
                    }
                }
            }
        }
    }
}

private struct MonthCellView: View {
    let cell: CalendarCell
    let open: () -> Void

    @Environment(\.accessibilityDifferentiateWithoutColor) private var withoutColor
    @ScaledMetric(relativeTo: .footnote) private var height: CGFloat = 54

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
    }

    private var isHot: Bool {
        (cell.state?.level?.rawValue ?? 0) >= EffortLevel.hard.rawValue
    }

    var body: some View {
        Button(action: open) {
            face
        }
        .buttonStyle(.plain)
        .disabled(cell.state == nil)
        .accessibilityLabel(cell.accessibilityLabel)
        .accessibilityIdentifier(AccessibilityID.calendarCell(cell.date.description))
    }

    private var face: some View {
        Text(cell.state == nil ? " " : "\(cell.date.day)")
            .font(.footnote.weight(.heavy).monospacedDigit())
            .foregroundStyle(isHot ? Color.white : Theme.foreground)
            .padding(.horizontal, 6)
            .padding(.top, 5)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
            .background(fill, in: shape)
            .overlay { outlines }
            .overlay(alignment: .topTrailing) { cross }
            .overlay(alignment: .bottomLeading) { dots }
            .overlay(alignment: .bottomTrailing) { marks }
            .opacity(cell.inMonth ? 1 : 0.45)
            .contentShape(Rectangle())
    }

    private var fill: Color {
        guard let state = cell.state else { return Theme.faint }
        switch state.fill {
        case .level(let level): return Theme.accent.opacity(level.shade)
        case .done: return Theme.cell
        case .empty: return state.planned ? .clear : Theme.faint
        }
    }

    @ViewBuilder private var outlines: some View {
        if cell.state?.planned == true {
            shape.strokeBorder(Theme.muted2, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
        }
        if cell.state?.isToday == true {
            shape.strokeBorder(Theme.accentText, lineWidth: 2)
        }
    }

    @ViewBuilder private var cross: some View {
        if cell.state?.missed == true {
            Text("✕")
                .font(.caption2.weight(.bold))
                .foregroundStyle(isHot ? Color.white : Theme.accentText)
                // Beside a two-digit day there is no room for a larger one.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
                .padding(4)
        }
    }

    /// One per workout, in its colour; its symbol instead when colour is not to be relied on.
    @ViewBuilder private var dots: some View {
        if let types = cell.state?.dots, !types.isEmpty {
            HStack(spacing: withoutColor ? 1 : 3) {
                ForEach(types.indices, id: \.self) { index in
                    dot(types[index])
                }
            }
            .padding(6)
        }
    }

    @ViewBuilder private func dot(_ type: String) -> some View {
        if withoutColor {
            Image(systemName: WorkoutStyle.symbol(type))
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(isHot ? Color.white : Theme.foreground)
        } else {
            Circle()
                .fill(WorkoutStyle.color(type))
                .frame(width: 6, height: 6)
                .overlay {
                    if isHot {
                        Circle().stroke(Color.white.opacity(0.7), lineWidth: 1.5)
                    }
                }
        }
    }

    private var marks: some View {
        HStack(spacing: 3) {
            // A hollow ring: a Garmin activity to review.
            if cell.reviewCount > 0 {
                Circle()
                    .strokeBorder(Theme.structureText, lineWidth: 1.5)
                    .frame(width: 8, height: 8)
            }
            if cell.state?.hasGoal == true {
                Image(systemName: "flag.fill")
                    .font(.system(size: 9))
                    .foregroundStyle(Theme.structureText)
            }
        }
        .padding(5)
    }
}
