import AdaptivKit
import SwiftUI

/// The card of the rest popup: -15 s and +15 s around the rest of an exercise, then the preset times.
struct RestCard: View {
    let seconds: Int
    let change: (Int) -> Void
    // Not private, or the memberwise initializer would be.
    @Environment(\.closePopup) var closePopup

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                step("−15 s", label: "Subtract 15 seconds of rest", by: -RestTime.stepS)
                Text(RestTime.value(seconds))
                    .font(.dm(34, .light).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity)
                step("+15 s", label: "Add 15 seconds of rest", by: RestTime.stepS)
            }
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(Array(stride(from: 0, to: RestTime.presetsS.count, by: 3)), id: \.self) { start in
                    GridRow {
                        ForEach(RestTime.presetsS[start..<start + 3], id: \.self) { preset in
                            option(preset)
                        }
                    }
                }
            }
            Button("Done") { closePopup() }
                .buttonStyle(.pill(.large))
                .accessibilityIdentifier(AccessibilityID.restDone)
        }
    }

    private func step(_ text: String, label: String, by change: Int) -> some View {
        Button(text) { self.change(RestTime.clamp(seconds + change)) }
            .buttonStyle(.pill(.quiet))
            .accessibilityLabel(label)
    }

    private func option(_ preset: Int) -> some View {
        let isChosen = seconds == preset
        return Button {
            change(preset)
        } label: {
            Text(RestTime.value(preset))
                .font(.dm(16, isChosen ? .bold : .regular))
                .foregroundStyle(isChosen ? Theme.onPrimary : Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(isChosen ? Theme.primary : Theme.soft, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
