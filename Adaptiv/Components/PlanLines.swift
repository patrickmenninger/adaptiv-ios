import AdaptivKit
import SwiftUI

/// Sets side by side: big reps, the weight and the effort under them. More than four go on the next line.
struct SetGrid: View {
    let cells: [SetCell]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(cells: [SetCell]) {
        self.cells = cells
    }

    var body: some View {
        let isWide = cells.contains { ($0.reps?.count ?? 0) > 3 }
        // Four stay on one line, a little smaller if they must.
        let count = typeSize.isAccessibilitySize ? 1 : isWide && cells.count < 4 ? 3 : 4
        LazyVGrid(
            columns: Array(repeating: GridItem(.flexible(), spacing: 4, alignment: .topLeading), count: count),
            alignment: .leading, spacing: 10
        ) {
            ForEach(Array(cells.enumerated()), id: \.offset) { index, cell in
                VStack(alignment: .leading, spacing: 1) { content(cell) }
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Set \(index + 1), \(cell.spoken)")
            }
        }
    }

    @ViewBuilder private func content(_ cell: SetCell) -> some View {
        if cell.isRemoved {
            Circle()
                .strokeBorder(Theme.dashed, style: StrokeStyle(lineWidth: 1.6, dash: [3, 3]))
                .frame(width: 20, height: 20)
                .frame(height: 30)
            Text("Removed").font(.dm(14)).foregroundStyle(Theme.muted)
        } else {
            (Text(cell.reps ?? "–").font(.dm(24, .light)).foregroundStyle(Theme.foreground)
                + Text(cell.reps == nil ? "" : cell.reps == "1" ? " rep" : " reps").font(.dm(14)).foregroundStyle(Theme.muted))
                .frame(minHeight: 30)
            if let weight = cell.weight { Text(weight).font(.dm(15, .medium)).foregroundStyle(Theme.foreground) }
            if let effort = cell.effort { Text(effort).font(.dm(14, .medium)).foregroundStyle(Theme.muted) }
        }
    }
}

/// The exercises of a planned lifting workout. A tap opens the exercise.
struct ExerciseLines: View {
    let exercises: [WorkoutDetail.Exercise]
    /// By the exercise's id: "80 kg × 6".
    var last: [UUID: String] = [:]
    var open: ((UUID) -> Void)?

    var body: some View {
        ForEach(exercises) { exercise in
            // Where there is no page to open, plain lines: a disabled button would grey them.
            Group {
                if let open, let id = exercise.exerciseId {
                    Button { open(id) } label: { line(exercise) }
                        .buttonStyle(.plain)
                } else {
                    line(exercise)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(AccessibilityID.workoutExercise(exercise.id.uuidString.lowercased()))
        }
    }

    private func line(_ exercise: WorkoutDetail.Exercise) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .firstTextBaseline) {
                ExerciseName(name: exercise.name, equipment: exercise.equipment).foregroundStyle(Theme.foreground)
                Spacer(minLength: 8)
                if let last = exercise.exerciseId.flatMap({ last[$0] }) {
                    Text("Last time \(last)").font(.dm(14)).foregroundStyle(Theme.muted)
                }
            }
            if exercise.cells.isEmpty {
                Text("No sets planned").font(.dm(14)).foregroundStyle(Theme.muted)
            } else {
                SetGrid(cells: exercise.cells)
            }
            let extra = [exercise.rest, exercise.instructions].compactMap { $0 }
            if !extra.isEmpty {
                Text(extra.joined(separator: ". ")).font(.dm(14)).foregroundStyle(Theme.muted)
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { Hairline() }
        .contentShape(Rectangle())
    }
}

/// The steps of a planned cardio workout; a repeat has a line in the sport's colour beside its steps.
struct StepLines: View {
    let items: [StepItem]
    let color: Color

    var body: some View {
        ForEach(items) { item in
            if let rounds = item.rounds {
                HStack(spacing: 15) {
                    RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Repeat \(rounds) times").font(.dm(15, .semibold)).foregroundStyle(Theme.muted)
                        if let notes = item.notes { note(notes) }
                        ForEach(Array(item.children.enumerated()), id: \.element.id) { index, child in
                            step(child).overlay(alignment: .top) { if index > 0 { Hairline() } }
                        }
                    }
                }
                .padding(.vertical, 13)
                .overlay(alignment: .top) { Hairline() }
            } else {
                step(item).overlay(alignment: .top) { Hairline() }
            }
        }
    }

    private func step(_ item: StepItem) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(item.title).font(.dm(18, .bold)).foregroundStyle(Theme.foreground)
                Spacer(minLength: 8)
                if let last = item.last { Text(last).font(.dm(14)).foregroundStyle(Theme.muted) }
            }
            ValueRow(values: item.amounts + item.targets)
            if let notes = item.notes { note(notes) }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(text).font(.dm(14)).foregroundStyle(Theme.muted)
    }
}

/// Light numbers in columns, each over what it is. The first column is the narrow one.
struct ValueRow: View {
    let values: [LabelledValue]
    var size: CGFloat = 23
    var color = Theme.foreground
    var quiet = Theme.muted

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 14) { ForEach(cells, id: \.0) { cell($0.1).frame(maxWidth: .infinity, alignment: .leading) } }
            VStack(alignment: .leading, spacing: 6) { ForEach(cells, id: \.0) { cell($0.1) } }
        }
    }

    private var cells: [(Int, LabelledValue)] { Array(values.enumerated()).map { ($0.offset, $0.element) } }

    private func cell(_ value: LabelledValue) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            (Text(value.value).font(.dm(size, .light)).foregroundStyle(color)
                + Text(value.unit.map { " \($0)" } ?? "").font(.dm(14)).foregroundStyle(quiet))
            Text(value.label).font(.dm(14)).foregroundStyle(quiet)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// The big numbers on top of a page, spread over its width.
struct FigureRow: View {
    let values: [LabelledValue]
    @Environment(\.dynamicTypeSize) private var typeSize

    init(values: [LabelledValue]) {
        self.values = values
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) { ForEach(values, id: \.label, content: figure) }
        } else {
            HStack(alignment: .top, spacing: 10) {
                ForEach(values, id: \.label) { value in
                    figure(value)
                    if value.label != values.last?.label { Spacer(minLength: 0) }
                }
            }
        }
    }

    private func figure(_ value: LabelledValue) -> some View {
        // Four numbers have to fit beside each other.
        Stat(value: value.value, unit: value.unit, label: value.label, size: values.count > 3 ? 24 : 28)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
    }
}

/// The bars of a workout over "Start" and how long it takes.
struct ShapeWithTimes: View {
    let shape: WorkoutShape
    let color: Color
    /// "56 min", or "" when it is not known.
    let end: String

    var body: some View {
        VStack(spacing: 6) {
            WorkoutShapeView(shape: shape, color: color)
            HStack {
                Text("Start")
                Spacer()
                Text(end)
            }
            .font(.dm(13))
            .foregroundStyle(Theme.muted)
        }
    }
}

/// The button at the bottom of a page, with the page fading out under it.
struct BottomBar<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 8) { content }
            .padding(.horizontal, 24)
            .padding(.vertical, 8)
            .background(alignment: .bottom) { BottomFade() }
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
}

/// "▶ Start workout".
struct StartButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Icon.play.view(18)
                Text(title)
            }
        }
        .buttonStyle(.pill(.large))
        .shadow(color: .black.opacity(0.14), radius: 12, y: 8)
        .accessibilityIdentifier(identifier)
    }
}
