import AdaptivKit
import SwiftUI
import UIKit

/// One set: what was done last time, weight, reps, RPE and the check. A logged set is text; untick it to
/// change it, so that every change is checked again.
struct LoggerSetRow: View {
    static let spacing: CGFloat = 6
    static let numberWidth: CGFloat = 24
    static let previousWidth: CGFloat = 52

    let row: LogRow
    /// Places from 1.
    let place: Int
    let exercise: Int
    let name: String
    let unit: WeightUnit
    let previous: PlainSet?
    let target: LivePlanBlock.PlanSet?
    /// The next set to do.
    let isNext: Bool
    let error: String?
    @Binding var reps: String
    @Binding var weight: String
    @Binding var rpe: String
    let toggle: () -> Void
    /// Only for a set the plan does not have.
    let remove: (() -> Void)?

    @Environment(\.dynamicTypeSize) var typeSize

    private var label: String { "\(name) set \(place)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if typeSize.isAccessibilitySize {
                tall
            } else {
                wide
            }
            footer
        }
    }

    private var wide: some View {
        HStack(spacing: Self.spacing) {
            number.frame(width: Self.numberWidth)
            previousCell.frame(width: Self.previousWidth)
            weightValue
            repsValue
            rpeValue
            check
        }
    }

    private var tall: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                number
                Spacer()
                check
            }
            previousCell
            labelled("Weight, \(unit.rawValue)") { weightValue }
            labelled("Reps") { repsValue }
            labelled("RPE") { rpeValue }
        }
    }

    private var number: some View {
        Text(typeSize.isAccessibilitySize ? "Set \(place)" : "\(place)")
            .font(.app(.subheadline, .heavy).monospacedDigit())
            .foregroundStyle(isNext ? Theme.accentText : Theme.foreground)
            .accessibilityHidden(true)
    }

    private var previousCell: some View {
        Group {
            if let previous {
                let load = PreviousSets.cell(previous, unit: unit).weight
                let text =
                    typeSize.isAccessibilitySize
                    ? "Previous: \(load) × \(previous.reps)" : "\(load)\n× \(previous.reps)"
                Text(text)
                    .accessibilityLabel("Previous: \(load) × \(previous.reps)")
            } else {
                Text(typeSize.isAccessibilitySize ? "Previous: —" : "—")
                    .accessibilityLabel("No previous set")
            }
        }
        .font(.app(.caption2, .semibold).monospacedDigit())
        .foregroundStyle(Theme.muted)
        .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "previous"))
    }

    @ViewBuilder private var weightValue: some View {
        if row.isLogged {
            done(row.weight.isEmpty ? SessionText.bodyweight : "\(row.weight) \(unit.rawValue)", "weight")
        } else {
            field($weight, "\(label) weight, \(unit.rawValue)", "weight", "—", .decimalPad)
        }
    }

    @ViewBuilder private var repsValue: some View {
        if row.isLogged {
            done(row.reps, "reps")
        } else {
            field($reps, "\(label) reps", "reps", "—", .numberPad)
        }
    }

    @ViewBuilder private var rpeValue: some View {
        if row.isLogged {
            done(row.rpe.isEmpty ? SessionText.missing : row.rpe, "rpe")
        } else {
            field($rpe, "\(label) RPE", "rpe", target?.rpe.map(LoggerText.number) ?? "—", .decimalPad)
        }
    }

    private func done(_ text: String, _ id: String) -> some View {
        Text(text)
            .font(.app(.subheadline, .semibold).monospacedDigit())
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: typeSize.isAccessibilitySize ? .leading : .center)
            .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, id))
    }

    private func field(
        _ text: Binding<String>, _ label: String, _ id: String, _ placeholder: String, _ keyboard: UIKeyboardType
    ) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.app(.subheadline, .bold).monospacedDigit())
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Theme.cell, in: shape)
            .overlay(shape.strokeBorder(isNext ? Theme.accent : Color.clear, lineWidth: 1.5))
            .accessibilityLabel(label)
            .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, id))
    }

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: 8, style: .continuous)
    }

    private var check: some View {
        Button(action: toggle) {
            Image(systemName: row.isLogged ? "checkmark.circle.fill" : "circle")
                .font(.app(.title2))
                .foregroundStyle(row.isLogged ? Theme.structureText : isNext ? Theme.accent : Theme.muted)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.isLogged ? "\(label) done, tap to undo" : "Mark \(label) done")
        .accessibilityAddTraits(row.isLogged ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "check"))
    }

    @ViewBuilder private var footer: some View {
        if let error {
            Text(error)
                .font(.app(.footnote))
                .foregroundStyle(Theme.danger)
                .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "error"))
        }
        if let remove {
            HStack {
                Text("Extra set")
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
                Spacer()
                Button("Remove set", role: .destructive, action: remove)
                    .font(.app(.caption, .semibold))
                    .foregroundStyle(Theme.danger)
                    .frame(minHeight: 44)
                    .buttonStyle(.plain)
                    .accessibilityLabel("Remove \(label)")
                    .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "remove"))
            }
        } else if !row.isLogged, let target, let text = LoggerText.target(target, unit: unit) {
            Text(text)
                .font(.app(.caption2))
                .foregroundStyle(Theme.muted)
        }
    }

    private func labelled<Field: View>(_ text: String, @ViewBuilder _ content: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text)
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            content()
        }
    }
}
