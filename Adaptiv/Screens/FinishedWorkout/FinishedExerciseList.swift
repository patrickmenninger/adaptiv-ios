import AdaptivKit
import SwiftUI

/// The strength exercises as done, rows split by rules, one exercise or superset open at a time: the web
/// app's `DoneExerciseList`.
struct FinishedExerciseList: View {
    let strength: FinishedStrength
    @Binding var openUnit: String?
    // Not private, or the memberwise initializer would be.
    @Environment(\.dynamicTypeSize) var typeSize
    @ScaledMetric var badgeSize: CGFloat = 36
    @ScaledMetric var setWidth: CGFloat = 32
    @ScaledMetric var statusWidth: CGFloat = 48

    /// The chosen one while it is still there, else the first.
    private var openId: String? {
        strength.units.contains { $0.id == openUnit } ? openUnit : strength.units.first?.id
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let empty = strength.emptyText {
                Text(empty)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 8)
            }
            ForEach(strength.units) { unit in
                if unit.id != strength.units.first?.id { RowDivider() }
                unitView(unit)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func unitView(_ unit: FinishedStrength.Unit) -> some View {
        if let letter = unit.letter {
            VStack(alignment: .leading, spacing: 0) {
                Text("Superset \(letter)")
                    .font(.app(.caption, .heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(Theme.structureText)
                    .padding(.top, 10)
                    .accessibilityAddTraits(.isHeader)
                members(unit)
            }
            .padding(.leading, 10)
            .overlay(alignment: .leading) {
                Rectangle()
                    .fill(Theme.structureText)
                    .frame(width: 3)
                    .padding(.top, 8)
                    .accessibilityHidden(true)
            }
        } else {
            members(unit)
        }
    }

    private func members(_ unit: FinishedStrength.Unit) -> some View {
        ForEach(unit.exercises) { exercise in
            if exercise.id != unit.exercises.first?.id { RowDivider() }
            if unit.id == openId {
                openRow(exercise)
            } else {
                collapsedRow(exercise, unit: unit)
            }
        }
    }

    private func collapsedRow(_ exercise: FinishedStrength.Exercise, unit: FinishedStrength.Unit) -> some View {
        Button {
            openUnit = unit.id
        } label: {
            HStack(spacing: 12) {
                badge(exercise)
                VStack(alignment: .leading, spacing: 2) {
                    name(exercise)
                    summary(exercise)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                progress(exercise)
            }
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(exercise.name): \(exercise.summary), \(exercise.progress) sets")
        .accessibilityValue("Collapsed")
        .accessibilityHint("Shows the sets")
        .accessibilityIdentifier(AccessibilityID.finishedExercise(exercise.exerciseId.uuidString.lowercased()))
    }

    private func openRow(_ exercise: FinishedStrength.Exercise) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                badge(exercise)
                VStack(alignment: .leading, spacing: 2) {
                    exerciseLink(exercise)
                    summary(exercise)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                progress(exercise)
            }
            .frame(minHeight: 56)
            if !exercise.tags.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 6) { tags(exercise) }
                    VStack(alignment: .leading, spacing: 6) { tags(exercise) }
                }
            }
            if let note = exercise.exerciseNote {
                muted(note)
            }
            if let note = exercise.note {
                muted(note)
            }
            sets(exercise)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(exercise.name), open")
    }

    private func badge(_ exercise: FinishedStrength.Exercise) -> some View {
        Text(exercise.initials)
            .font(.app(.caption, .heavy))
            .foregroundStyle(Theme.cLift)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(width: badgeSize, height: badgeSize)
            .background(Theme.cLift.opacity(0.16), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .accessibilityHidden(true)
    }

    private func name(_ exercise: FinishedStrength.Exercise) -> some View {
        Text(exercise.name)
            .font(.app(.subheadline, .heavy))
            .foregroundStyle(exercise.isRemoved ? Theme.muted : Theme.foreground)
            .strikethrough(exercise.isRemoved)
    }

    @ViewBuilder private func exerciseLink(_ exercise: FinishedStrength.Exercise) -> some View {
        if exercise.canOpen {
            NavigationLink(value: AppRoute.exercise(exercise.exerciseId)) {
                name(exercise)
                    .underline()
                    .multilineTextAlignment(.leading)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the exercise")
            .accessibilityIdentifier(AccessibilityID.finishedExerciseName(exercise.exerciseId.uuidString.lowercased()))
        } else {
            name(exercise)
        }
    }

    private func summary(_ exercise: FinishedStrength.Exercise) -> some View {
        Text(exercise.summary)
            .font(.app(.caption))
            .foregroundStyle(Theme.muted2)
    }

    @ViewBuilder private func progress(_ exercise: FinishedStrength.Exercise) -> some View {
        if exercise.isDone {
            Image(systemName: "checkmark.circle.fill")
                .font(.app(.title3))
                .foregroundStyle(Theme.structure)
                .accessibilityLabel("All sets done")
        } else {
            Text(exercise.progress)
                .font(.app(.caption, .bold).monospacedDigit())
                .foregroundStyle(Theme.muted2)
        }
    }

    private func tags(_ exercise: FinishedStrength.Exercise) -> some View {
        ForEach(Array(exercise.tags.enumerated()), id: \.offset) { _, tag in
            ChipView(tag, foreground: Theme.muted, background: Theme.cell)
        }
    }

    private func muted(_ text: String) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
    }

    // MARK: - Sets

    @ViewBuilder private func sets(_ exercise: FinishedStrength.Exercise) -> some View {
        if exercise.rows.isEmpty {
            muted("No sets.")
        } else {
            VStack(spacing: 0) {
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: 8) {
                        Text("Set").frame(width: setWidth, alignment: .leading)
                        if exercise.showsPlanned {
                            Text("Planned").frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if exercise.showsActual {
                            Text("Actual").frame(maxWidth: .infinity, alignment: .leading)
                            Text("Status").frame(width: statusWidth)
                        }
                    }
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 4)
                    .accessibilityHidden(true)
                }
                ForEach(Array(exercise.rows.enumerated()), id: \.offset) { index, row in
                    RowDivider()
                    setRow(row, number: index + 1, exercise: exercise)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(spoken(row, number: index + 1, exercise: exercise))
                }
            }
        }
    }

    private func removedText(_ row: FinishedStrength.SetRow, number: Int) -> String {
        let reason = row.reason.map { $0.isEmpty ? "" : " — \($0)" } ?? ""
        return "Set \(number) removed\(reason)"
    }

    private func actual(_ row: FinishedStrength.SetRow) -> String {
        [row.actual ?? row.missingActual, row.tag].compactMap { $0 }.joined(separator: " ")
    }

    private func spoken(
        _ row: FinishedStrength.SetRow, number: Int, exercise: FinishedStrength.Exercise
    ) -> String {
        if row.state == .removed { return removedText(row, number: number) }
        var parts = ["Set \(number)"]
        if exercise.showsPlanned { parts.append("planned \(row.planned ?? "none")") }
        if exercise.showsActual {
            parts.append("actual \(row.actual == nil && row.missingActual == SessionText.missing ? "none" : actual(row))")
            if row.actual != nil { parts.append("done") }
        }
        return parts.joined(separator: ", ")
    }

    @ViewBuilder private func setRow(
        _ row: FinishedStrength.SetRow, number: Int, exercise: FinishedStrength.Exercise
    ) -> some View {
        if row.state == .removed {
            muted(removedText(row, number: number))
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
        } else if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Set \(number)")
                        .fontWeight(.semibold)
                    if exercise.showsActual { status(row) }
                }
                if exercise.showsPlanned {
                    Text("Planned: \(row.planned ?? SessionText.missing)")
                        .foregroundStyle(Theme.muted)
                }
                if exercise.showsActual {
                    Text("Actual: \(actual(row))")
                }
            }
            .font(.app(.subheadline))
            .foregroundStyle(Theme.foreground)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(spacing: 8) {
                Text(String(number))
                    .fontWeight(.semibold)
                    .frame(width: setWidth, alignment: .leading)
                if exercise.showsPlanned {
                    Text(row.planned ?? SessionText.missing)
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if exercise.showsActual {
                    Text(actual(row))
                        .foregroundStyle(row.actual == nil ? Theme.muted : Theme.foreground)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    status(row)
                        .frame(width: statusWidth)
                }
            }
            .font(.app(.footnote).monospacedDigit())
            .foregroundStyle(Theme.foreground)
            .padding(.vertical, 6)
            .frame(minHeight: 34)
        }
    }

    private func status(_ row: FinishedStrength.SetRow) -> some View {
        Image(systemName: row.actual == nil ? "circle" : "checkmark.circle.fill")
            .font(.app(.title3))
            .foregroundStyle(row.actual == nil ? Theme.muted2 : Theme.structureText)
    }
}
