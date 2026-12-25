import AdaptivKit
import SwiftUI

/// Each time the exercise was done; the last one is open. A tap opens another with its sets.
struct ExerciseHistoryList: View {
    let times: [ExercisePage.Time]
    let openWorkout: (UUID) -> Void
    /// Nil until one was tapped: then the first is open.
    @State private var choice: UUID??

    init(times: [ExercisePage.Time], openWorkout: @escaping (UUID) -> Void) {
        self.times = times
        self.openWorkout = openWorkout
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(times) { time in
                row(time)
                    .overlay(alignment: .bottom) { if time.id != times.last?.id { Hairline() } }
            }
        }
    }

    private func row(_ time: ExercisePage.Time) -> some View {
        let isOpen = (choice ?? times.first?.id) == time.id
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { choice = .some(isOpen ? nil : time.id) }
            } label: {
                HStack(spacing: 10) {
                    Text(time.day).font(.dm(17, .semibold))
                    if time.isIncomplete {
                        Text("Incomplete").font(.dm(14, .semibold)).foregroundStyle(Theme.warn)
                    }
                    Spacer(minLength: 8)
                    Text(time.total).font(.dm(15, .medium)).monospacedDigit()
                    (isOpen ? Icon.chevronUp : .chevronDown).view(18).foregroundStyle(Theme.muted)
                }
                .foregroundStyle(Theme.foreground)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(AccessibilityID.exerciseSession(time.id.uuidString.lowercased()))
            if isOpen { details(time) }
        }
        .padding(.vertical, 4)
        .padding(.bottom, isOpen ? 4 : 0)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func details(_ time: ExercisePage.Time) -> some View {
        SetGrid(cells: time.cells)
        if let records = time.records {
            Text(records).font(.dm(14, .semibold)).foregroundStyle(Theme.structureText)
        }
        ForEach(Array(time.notes.enumerated()), id: \.offset) { _, note in
            Text(note).font(.dm(14)).foregroundStyle(Theme.muted)
        }
        Button("Open \(time.workout)") { openWorkout(time.id) }
            .font(.dm(15, .semibold))
            .foregroundStyle(Theme.structureText)
            .multilineTextAlignment(.leading)
            .frame(minHeight: 40)
            .buttonStyle(.plain)
    }
}
