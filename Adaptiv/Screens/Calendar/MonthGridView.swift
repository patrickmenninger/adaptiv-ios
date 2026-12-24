import AdaptivKit
import SwiftUI

/// The month as rings in the sports' colours: filled is done, pale with an outline is not done yet, a dashed
/// outline is skipped. A `Grid`, so that every day exists for VoiceOver.
struct MonthGridView: View {
    let month: CalendarMonthSummary
    let open: (CalendarDate) -> Void

    var body: some View {
        VStack(spacing: 18) {
            Grid(horizontalSpacing: 4, verticalSpacing: 18) {
                GridRow {
                    ForEach(month.headers.indices, id: \.self) { index in
                        Text(month.headers[index])
                            .font(.dm(13, .medium))
                            .foregroundStyle(Theme.muted)
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
                ForEach(month.weeks.indices, id: \.self) { index in
                    GridRow {
                        ForEach(month.weeks[index]) { cell in
                            Button { open(cell.date) } label: { DayRing(cell: cell) }
                                .buttonStyle(.plain)
                                .disabled(cell.state == nil)
                                .accessibilityLabel(cell.accessibilityLabel)
                                .accessibilityIdentifier(AccessibilityID.calendarCell(cell.date.description))
                                .frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            // Seven columns cannot grow further; each day is spoken in full.
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
            key
        }
        .padding(.top, 6)
    }

    private var key: some View {
        VStack(spacing: 8) {
            HStack(spacing: 16) {
                ForEach(["run", "swim", "bike", "strength"], id: \.self) { type in
                    HStack(spacing: 6) {
                        Circle().fill(WorkoutStyle.color(type)).frame(width: 8, height: 8)
                        Text(type == "strength" ? "Lifting" : HomeText.sportLabel(type))
                    }
                }
            }
            HStack(spacing: 16) {
                state("Done") { Circle().fill(Theme.muted) }
                state("Not yet") {
                    Circle().fill(Theme.muted.opacity(0.18)).overlay(Circle().strokeBorder(Theme.muted, lineWidth: 1.3))
                }
                state("Skipped") {
                    Circle().strokeBorder(Theme.muted, style: StrokeStyle(lineWidth: 1.3, dash: [2.6, 2.2]))
                }
            }
        }
        .font(.dm(13))
        .foregroundStyle(Theme.muted)
    }

    private func state<Mark: View>(_ name: String, @ViewBuilder _ mark: () -> Mark) -> some View {
        HStack(spacing: 6) {
            mark().frame(width: 13, height: 13)
            Text(name)
        }
    }
}

/// A day's number in its ring. One workout fills the circle; two or more share a band around the number, the
/// first at the top left.
struct DayRing: View {
    let cell: CalendarCell
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            if let mark = cell.marks.first, cell.marks.count == 1 {
                single(mark)
            } else if cell.marks.count > 1 {
                ForEach(cell.marks.indices, id: \.self) { index in
                    BandPart(mark: cell.marks[index], color: color(cell.marks[index]), index: index, count: cell.marks.count)
                }
            }
            Text(cell.state == nil ? " " : "\(cell.date.day)")
                .font(.dm(cell.marks.count > 1 ? 16 : 17, cell.marks.isEmpty ? .regular : .bold))
                .foregroundStyle(numberColor)
        }
        .frame(width: size, height: size)
        .overlay {
            if cell.state?.isToday == true {
                Circle().strokeBorder(Theme.structureText, lineWidth: 2).padding(-5)
            }
        }
        .overlay(alignment: .topTrailing) {
            if cell.reviewCount > 0 {
                Circle().fill(Theme.structureText).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(Theme.bg, lineWidth: 2)).offset(x: 1, y: -1)
            }
        }
        .overlay(alignment: .bottom) {
            if cell.state?.hasGoal == true {
                Icon.target.view(12).foregroundStyle(Theme.structureText).offset(y: 13)
            }
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder private func single(_ mark: CalendarMark) -> some View {
        let color = color(mark)
        switch mark.state {
        case .done: Circle().fill(color)
        case .ahead: Circle().fill(color.opacity(0.18)).overlay(Circle().strokeBorder(color, lineWidth: 1.6))
        case .skipped: Circle().strokeBorder(color, style: StrokeStyle(lineWidth: 1.6, dash: [3.2, 2.8]))
        }
    }

    private func color(_ mark: CalendarMark) -> Color {
        cell.inMonth ? WorkoutStyle.color(mark.type) : Theme.muted.opacity(0.5)
    }

    private var numberColor: Color {
        if !cell.inMonth { return cell.marks.first?.state == .done && cell.marks.count == 1 ? .white : Theme.muted.opacity(0.7) }
        if cell.marks.count == 1, cell.marks[0].state == .done { return .white }
        if !cell.marks.isEmpty, cell.marks.allSatisfy({ $0.state == .skipped }) { return Theme.muted }
        return Theme.foreground
    }
}

/// One workout's share of the band around the number.
private struct BandPart: View {
    let mark: CalendarMark
    let color: Color
    let index: Int
    let count: Int

    var body: some View {
        // The gap between two shares runs from the bottom left to the top right.
        let share = 360.0 / Double(count)
        let start = 135.0 + share * Double(index)
        let gap = 5.0
        let from = Angle.degrees(start + gap)
        let to = Angle.degrees(start + share - gap)
        switch mark.state {
        case .done:
            Band(from: from, to: to).fill(color)
        case .ahead:
            Band(from: from, to: to).fill(color.opacity(0.2))
            Edge(from: from, to: to).stroke(color, lineWidth: 1.6)
        case .skipped:
            Edge(from: from, to: to).stroke(color, style: StrokeStyle(lineWidth: 1.6, dash: [3.2, 2.8]))
        }
    }

    /// The band's width is 7.4 of a radius of 20.
    private struct Band: Shape {
        let from: Angle
        let to: Angle

        func path(in rect: CGRect) -> Path {
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = min(rect.width, rect.height) / 2
            var path = Path()
            path.addArc(center: center, radius: radius, startAngle: from, endAngle: to, clockwise: false)
            path.addArc(center: center, radius: radius * 0.63, startAngle: to, endAngle: from, clockwise: true)
            path.closeSubpath()
            return path
        }
    }

    private struct Edge: Shape {
        let from: Angle
        let to: Angle

        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.addArc(
                center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2 - 0.8,
                startAngle: from, endAngle: to, clockwise: false)
            return path
        }
    }
}
