import AdaptivKit
import SwiftUI

/// How the session felt: the web app's "Workout Notes". Tapping the chosen value clears it.
struct LoggerNotesCard: View {
    let notes: SessionNotesInput
    /// Changes the notes.
    let edit: @MainActor ((inout SessionNotesInput) -> Void) -> Void
    /// The text field lost the keyboard.
    let textLeft: @MainActor () -> Void

    @Environment(\.dynamicTypeSize) var typeSize
    @FocusState private var isTyping: Bool

    init(
        notes: SessionNotesInput, edit: @escaping @MainActor ((inout SessionNotesInput) -> Void) -> Void,
        textLeft: @escaping @MainActor () -> Void = {}
    ) {
        self.notes = notes
        self.edit = edit
        self.textLeft = textLeft
    }

    /// The notes of a running session's log.
    init(log: SessionLog, edit: @escaping @MainActor ((inout SessionNotesInput) -> Void) -> Void) {
        self.init(notes: log.notes, edit: edit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Workout Notes")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            ratings(
                "Feeling", "feeling", 1...5, selected: notes.feeling, text: SessionText.feeling,
                spoken: SessionText.feeling
            ) { notes, value in notes.feeling = value }
            ratings(
                "Fatigue", "fatigue", 1...5, selected: notes.fatigue, text: { String($0) },
                spoken: SessionText.fatigue
            ) { notes, value in notes.fatigue = value }
            ratings(
                effortTitle, "rpe", 1...10, selected: wholeEffort, text: { String($0) }, spoken: { "RPE \($0)" }
            ) { notes, value in notes.perceivedEffortRpe = value.map(Double.init) }
            ratings(
                "Pain", "pain", 0...5, selected: notes.painLevel, text: { String($0) }, spoken: SessionText.pain
            ) { notes, value in notes.painLevel = value }
            Text("General Notes")
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            TextField("Add any additional notes about the workout...", text: general, axis: .vertical)
                .font(.app(.footnote))
                .lineLimit(1...8)
                .builderInput()
                .focused($isTyping)
                .onChange(of: isTyping) { _, isTyping in
                    if !isTyping { textLeft() }
                }
                .accessibilityLabel("General notes")
                .accessibilityIdentifier(AccessibilityID.loggerSessionNotes)
        }
        .padding(12)
        .card()
    }

    private var wholeEffort: Int? {
        notes.perceivedEffortRpe.flatMap { $0 == $0.rounded() ? Int($0) : nil }
    }

    /// A half step, set elsewhere, has no button and is named here.
    private var effortTitle: String {
        guard let rpe = notes.perceivedEffortRpe, wholeEffort == nil else { return "Session RPE" }
        return "Session RPE (\(LoggerText.number(rpe)))"
    }

    private var general: Binding<String> {
        Binding(
            get: { notes.notes ?? "" },
            set: { value in edit { $0.notes = value.isEmpty ? nil : value } }
        ).limited(to: FinishCheck.sessionNote)
    }

    private func ratings(
        _ title: String, _ field: String, _ range: ClosedRange<Int>, selected: Int?, text: @escaping (Int) -> String,
        spoken: @escaping (Int) -> String, set: @escaping (inout SessionNotesInput, Int?) -> Void
    ) -> some View {
        let values = Array(range)
        let perRow = typeSize.isAccessibilitySize ? 3 : values.count == 6 ? 6 : 5
        return VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            // Not a lazy grid, whose buttons VoiceOver cannot find before they are scrolled to.
            Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                ForEach(Array(stride(from: 0, to: values.count, by: perRow)), id: \.self) { start in
                    GridRow {
                        ForEach(values[start..<min(start + perRow, values.count)], id: \.self) { value in
                            let isOn = selected == value
                            Button {
                                edit { set(&$0, isOn ? nil : value) }
                            } label: {
                                ratingLabel(text(value), isOn: isOn)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("\(title): \(spoken(value))")
                            .accessibilityAddTraits(isOn ? .isSelected : [])
                            .accessibilityIdentifier(AccessibilityID.loggerRating(field, value))
                        }
                    }
                }
            }
        }
    }

    private func ratingLabel(_ text: String, isOn: Bool) -> some View {
        Text(text)
            .font(.app(.subheadline, isOn ? .bold : .regular))
            .foregroundStyle(isOn ? Color.white : Theme.foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(isOn ? Theme.structure : Theme.cell, in: Capsule())
            .contentShape(Capsule())
    }
}
