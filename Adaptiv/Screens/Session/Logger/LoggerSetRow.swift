import AdaptivKit
import SwiftUI
import UIKit

/// One set on the blue panel: what was done last time, weight, reps, RPE and "Done". A logged set is text;
/// untick it to change it, so that every change is checked again.
struct LoggerSetRow: View {
    static let spacing: CGFloat = 6
    static let numberWidth: CGFloat = 20
    static let previousWidth: CGFloat = 62
    static let checkWidth: CGFloat = 56
    static let quiet = Color.white.opacity(0.75)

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

    private var label: String { "\(name), set \(place)" }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if typeSize.isAccessibilitySize { tall } else { wide }
            if let error {
                Text(error)
                    .font(.dm(14, .semibold))
                    .foregroundStyle(Theme.skyLow)
                    .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "error"))
            }
        }
    }

    private var wide: some View {
        HStack(spacing: Self.spacing) {
            number.frame(width: Self.numberWidth, alignment: .leading)
            previousCell.frame(width: Self.previousWidth, alignment: .leading)
            weightValue
            repsValue
            rpeValue
            check.frame(width: Self.checkWidth)
        }
        .frame(minHeight: isNext ? 62 : 44)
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
            .font(.dm(16, isNext ? .bold : .medium))
            .accessibilityHidden(true)
            .contextMenu {
                if let remove { Button("Remove set", role: .destructive, action: remove) }
            }
    }

    private var previousCell: some View {
        Group {
            if let previous {
                Text(PreviousSets.short(previous, unit: unit))
                    .accessibilityLabel("Last time \(PreviousSets.line([previous], unit: unit))")
            } else {
                Text("–").accessibilityLabel("Nothing last time")
            }
        }
        .font(.dm(15))
        .monospacedDigit()
        .foregroundStyle(Self.quiet)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "previous"))
    }

    @ViewBuilder private var weightValue: some View {
        if row.isLogged {
            done(row.weight.isEmpty ? "Body" : row.weight, "weight")
        } else {
            field($weight, "\(label), weight in \(unit.rawValue)", "weight", "–", .decimalPad)
        }
    }

    @ViewBuilder private var repsValue: some View {
        if row.isLogged {
            done(row.reps, "reps")
        } else {
            field($reps, "\(label), reps", "reps", "–", .numberPad)
        }
    }

    @ViewBuilder private var rpeValue: some View {
        if row.isLogged {
            done(row.rpe.isEmpty ? "–" : row.rpe, "rpe")
        } else {
            field($rpe, "\(label), RPE", "rpe", target?.rpe.map(LoggerText.number) ?? "–", .decimalPad)
        }
    }

    private func done(_ text: String, _ id: String) -> some View {
        Text(text)
            .font(.dm(18, .medium))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: typeSize.isAccessibilitySize ? .leading : .center)
            .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, id))
    }

    private func field(
        _ text: Binding<String>, _ label: String, _ id: String, _ prompt: String, _ keyboard: UIKeyboardType
    ) -> some View {
        TextField(text: text) { Text(prompt).foregroundStyle(.white.opacity(0.45)) }
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.dm(isNext ? 20 : 18, isNext ? .bold : .medium))
            .monospacedDigit()
            .tint(.white)
            .frame(maxWidth: .infinity, minHeight: isNext ? 46 : 44)
            .background(.white.opacity(isNext ? 0.2 : 0), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
            .accessibilityLabel(label)
            .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, id))
    }

    private var check: some View {
        Button(action: toggle) {
            Group {
                if row.isLogged {
                    Icon.check.view(22)
                } else if isNext {
                    Text("Done")
                        .font(.dm(15, .bold))
                        .foregroundStyle(Color(red: 27 / 255, green: 30 / 255, blue: 36 / 255))
                        .frame(width: Self.checkWidth, height: 46)
                        .background(.white, in: Capsule())
                } else {
                    Circle().strokeBorder(.white.opacity(0.7), lineWidth: 1.8).frame(width: 24, height: 24)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(row.isLogged ? "\(label) done, tap to undo" : "Mark \(label) as done")
        .accessibilityAddTraits(row.isLogged ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.loggerSet(exercise, place, "check"))
    }

    private func labelled<Field: View>(_ text: String, @ViewBuilder _ content: () -> Field) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(text).font(.dm(14)).foregroundStyle(Self.quiet).accessibilityHidden(true)
            content()
        }
    }
}
