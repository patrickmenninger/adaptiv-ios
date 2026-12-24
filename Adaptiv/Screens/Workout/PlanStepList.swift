import AdaptivKit
import SwiftUI

/// The plan's steps as a ruled list, with a repeat's steps under a line at its left.
struct PlanStepList: View {
    let tree: [StepNode]
    let distanceUnit: DistanceUnit
    let paceUnit: PaceUnit
    let sport: String?
    let color: Color

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        if tree.isEmpty {
            Text("No steps planned.")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(tree) { step in
                    Group {
                        if step.stepType == "repeat" {
                            repeatBlock(step)
                        } else {
                            row(step, dotted: true)
                        }
                    }
                    .padding(.vertical, 10)
                    .overlay(alignment: .top) {
                        Rectangle().fill(Theme.line).frame(height: 1)
                    }
                }
            }
        }
    }

    private func repeatBlock(_ step: StepNode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                dot(faded: false)
                Text("Repeat × \(step.repeatCount.map(String.init) ?? "?")")
                    .font(.app(.subheadline, .heavy))
                    .foregroundStyle(Theme.foreground)
            }
            if let notes = step.notes {
                note(notes)
            }
            if step.children.isEmpty {
                Text("No steps in this repeat.")
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            } else {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(step.children) { child in
                        row(child, dotted: false)
                    }
                }
                .padding(.leading, 12)
                .overlay(alignment: .leading) {
                    Rectangle().fill(Theme.line).frame(width: 2)
                }
            }
        }
    }

    private func row(_ step: StepNode, dotted: Bool) -> some View {
        let text = CardioPlan.rowText(
            step, sport: sport, distanceUnit: distanceUnit, paceUnit: paceUnit)
        let isWork = StructureChart.Kind(stepType: step.stepType) == .work
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 10))
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if dotted {
                    dot(faded: !isWork)
                }
                layout {
                    Text(text.left)
                        .font(.app(.subheadline, dotted || isWork ? .bold : .regular))
                        .foregroundStyle(dotted || isWork ? Theme.foreground : Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if !text.right.isEmpty {
                        Text(text.right)
                            .font(.app(.footnote, .bold).monospacedDigit())
                            .foregroundStyle(Theme.muted)
                            .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                    }
                }
            }
            if let notes = step.notes {
                note(notes)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        Text(text)
            .font(.app(.caption))
            .foregroundStyle(Theme.muted)
    }

    private func dot(faded: Bool) -> some View {
        Circle()
            .fill(color)
            .opacity(faded ? 0.4 : 1)
            .frame(width: 6, height: 6)
            .accessibilityHidden(true)
    }
}
