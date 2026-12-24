import AdaptivKit
import SwiftUI

/// -15 s and +15 s around the rest of an exercise, then the preset times.
struct RestSheet: View {
    let title: String
    let seconds: Int
    var note = "Rest timer after each set of this exercise."
    let change: (Int) -> Void
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Text(note)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack {
                        step("−15 s", label: "Subtract 15 seconds of rest", by: -RestTime.stepS)
                        Text(RestTime.value(seconds))
                            .font(.app(.title2, .semibold).monospacedDigit())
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
                }
                .padding(20)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .accessibilityIdentifier(AccessibilityID.restDone)
                }
            }
        }
        .tint(Theme.structureText)
        .presentationDetents([.medium, .large])
    }

    private func step(_ text: String, label: String, by change: Int) -> some View {
        Button {
            self.change(RestTime.clamp(seconds + change))
        } label: {
            Text(text)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func option(_ preset: Int) -> some View {
        let isChosen = seconds == preset
        return Button {
            change(preset)
        } label: {
            Text(RestTime.value(preset))
                .fontWeight(isChosen ? .semibold : .regular)
                .foregroundStyle(isChosen ? Theme.onPrimary : Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(isChosen ? Theme.primary : Theme.cell, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}
