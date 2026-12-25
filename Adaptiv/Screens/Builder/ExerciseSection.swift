import AdaptivKit
import SwiftUI

/// One exercise of the lifting builder: its rest, its note and its sets.
struct ExerciseSection: View {
    @Binding var exercise: DraftExercise
    /// Its place from 1.
    let number: Int
    let count: Int
    let name: String
    /// "Barbell".
    let equipment: String?
    /// "Last time 80 kg × 6"; nil while that is not known.
    let last: String?
    let isBodyWeight: Bool
    let libraryRestS: Int?
    let unit: WeightUnit
    let move: (Int) -> Void
    let remove: () -> Void

    @Environment(\.dynamicTypeSize) var typeSize
    @State var isRestOpen = false
    @State var isNoted = false
    @State var isRange = false

    private var showsRange: Bool { isRange || exercise.hasRepRange }
    private var showsNote: Bool { isNoted || !exercise.instructions.isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            HStack {
                Text(last ?? " ").font(.dm(14)).foregroundStyle(Theme.muted)
                Spacer(minLength: 8)
                restButton
            }
            .frame(minHeight: 32)
            if isRestOpen { restLine }
            if showsNote {
                TextField(text: $exercise.instructions.limited(to: 1000), axis: .vertical) {
                    Text("Note for this exercise").foregroundStyle(Theme.placeholder)
                }
                .font(.dm(16))
                .lineLimit(1...6)
                .padding(.vertical, 8)
                .accessibilityLabel("\(name), note")
                .accessibilityIdentifier(AccessibilityID.builderNotes(number))
            }
            if !typeSize.isAccessibilitySize && !exercise.sets.isEmpty { columnNames }
            // Bound by key, not by place: a row's fields may still be asked after it was removed.
            ForEach(Array(exercise.sets.enumerated()), id: \.element.key) { index, set in
                setRow(binding(to: set), index + 1)
            }
            footer
        }
        .padding(.top, 10)
        .padding(.bottom, 8)
        .overlay(alignment: .top) { Hairline() }
    }

    private var header: some View {
        HStack {
            ExerciseName(name: name, equipment: equipment)
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier(AccessibilityID.builderExercise(number))
            MoreMenu(label: "\(name), options", identifier: AccessibilityID.builderMenu(number)) {
                Button("Move up", systemImage: "arrow.up") { move(-1) }.disabled(number == 1)
                Button("Move down", systemImage: "arrow.down") { move(1) }.disabled(number == count)
                Button(showsRange ? "Use one rep target" : "Use a rep range", systemImage: "number") {
                    if showsRange { exercise.clearRepRange() }
                    isRange = !showsRange
                }
                Button(showsNote ? "Remove note" : "Add a note", systemImage: "note.text") {
                    isNoted = !showsNote
                    if !isNoted { exercise.instructions = "" }
                }
                Button("Remove exercise", systemImage: "trash", role: .destructive, action: remove)
            }
        }
    }

    // MARK: - Rest

    private var restS: Int { exercise.effectiveRestS(libraryDefault: libraryRestS) }

    private var restButton: some View {
        Button("Rest \(RestTime.value(restS).lowercased())") {
            Keyboard.hide()
            withAnimation(.easeOut(duration: 0.2)) { isRestOpen.toggle() }
        }
        .font(.dm(14, .semibold))
        .foregroundStyle(Theme.structureText)
        .frame(minHeight: 44)
        .buttonStyle(.plain)
        .accessibilityLabel("\(name), rest \(RestTime.value(restS)), change")
        .accessibilityIdentifier(AccessibilityID.builderRest(number))
    }

    private var restLine: some View {
        HStack(spacing: 0) {
            Text("Rest after each set").font(.dm(15, .medium)).foregroundStyle(Theme.foreground)
            Spacer(minLength: 8)
            StepperButton(icon: .minus, label: "15 seconds less rest", identifier: "\(AccessibilityID.builderRest(number)).less") {
                changeRest(-RestTime.stepS)
            }
            Text(RestTime.value(restS)).font(.dm(20, .light)).monospacedDigit().frame(minWidth: 58)
            StepperButton(icon: .plus, label: "15 seconds more rest", identifier: "\(AccessibilityID.builderRest(number)).more") {
                changeRest(RestTime.stepS)
            }
        }
    }

    private func changeRest(_ offset: Int) {
        exercise.restS = String(RestTime.clamp(restS + offset))
    }

    // MARK: - Sets

    private var columnNames: some View {
        HStack(spacing: 8) {
            Text("Set").frame(width: 26, alignment: .leading)
            Text(unit.rawValue).frame(maxWidth: .infinity)
            Text(showsRange ? "From" : "Reps").frame(maxWidth: .infinity)
            if showsRange { Text("To").frame(maxWidth: .infinity) }
            Text("RPE").frame(maxWidth: .infinity)
        }
        .font(.dm(13, .medium))
        .foregroundStyle(Theme.muted)
        .padding(.top, 4)
        .accessibilityHidden(true)
    }

    @ViewBuilder private func setRow(_ set: Binding<DraftSet>, _ place: Int) -> some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 4) {
                Text("Set \(place)").font(.dm(16, .semibold))
                labelled("Weight, \(unit.rawValue)") { weight(set, place) }
                labelled(showsRange ? "Reps from" : "Reps") { reps(set, place) }
                if showsRange { labelled("Reps to") { most(set, place) } }
                labelled("RPE") { rpe(set, place) }
            }
            .padding(.vertical, 6)
        } else {
            HStack(spacing: 8) {
                Text("\(place)")
                    .font(.dm(16, .medium))
                    .foregroundStyle(Theme.muted)
                    .frame(width: 26, alignment: .leading)
                    .accessibilityHidden(true)
                weight(set, place)
                reps(set, place)
                if showsRange { most(set, place) }
                rpe(set, place)
            }
            .frame(minHeight: 44)
        }
    }

    private func labelled<Field: View>(_ text: String, @ViewBuilder _ field: () -> Field) -> some View {
        HStack {
            Text(text).font(.dm(14)).foregroundStyle(Theme.muted).accessibilityHidden(true)
            field()
        }
    }

    private func weight(_ set: Binding<DraftSet>, _ place: Int) -> some View {
        cell(
            set.targetWeight, "weight", place, "weight", .decimalPad, prompt: isBodyWeight ? "Body" : "–",
            isMarked: !isBodyWeight)
    }

    private func reps(_ set: Binding<DraftSet>, _ place: Int) -> some View {
        cell(set.targetReps, showsRange ? "fewest reps" : "reps", place, "reps", .numberPad)
    }

    private func most(_ set: Binding<DraftSet>, _ place: Int) -> some View {
        cell(set.targetRepsMax, "most reps", place, "max", .numberPad)
    }

    private func rpe(_ set: Binding<DraftSet>, _ place: Int) -> some View {
        cell(set.targetRpe, "RPE", place, "rpe", .decimalPad, isMarked: false)
    }

    private func cell(
        _ text: Binding<String>, _ label: String, _ place: Int, _ field: String, _ keyboard: UIKeyboardType,
        prompt: String = "–", isMarked: Bool = true
    ) -> some View {
        TextField(text: text) { Text(prompt).foregroundStyle(Theme.placeholder) }
            .keyboardType(keyboard)
            .multilineTextAlignment(.center)
            .font(.dm(18, .medium))
            .monospacedDigit()
            .foregroundStyle(Theme.foreground)
            .frame(maxWidth: .infinity, minHeight: 40)
            .background(
                isMarked && text.wrappedValue.isEmpty ? Theme.soft : .clear,
                in: RoundedRectangle(cornerRadius: 12, style: .continuous)
            )
            .contentShape(Rectangle())
            .accessibilityLabel("\(name), set \(place), \(label)")
            .accessibilityIdentifier(AccessibilityID.builderSet(number, place, field))
    }

    private func binding(to set: DraftSet) -> Binding<DraftSet> {
        Binding(
            get: { exercise.sets.first { $0.key == set.key } ?? set },
            set: { value in
                if let index = exercise.sets.firstIndex(where: { $0.key == set.key }) {
                    exercise.sets[index] = value
                }
            })
    }

    private var footer: some View {
        HStack {
            Button("Add a set") { exercise.addSet() }
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.structureText)
                .accessibilityLabel("Add a set to \(name)")
                .accessibilityIdentifier(AccessibilityID.builderAddSet(number))
            Spacer()
            if let last = exercise.sets.last, exercise.sets.count > 1 {
                Button("Remove last set") { exercise.removeSet(last.key) }
                    .font(.dm(15, .medium))
                    .foregroundStyle(Theme.muted)
                    .accessibilityIdentifier("\(AccessibilityID.builderAddSet(number)).remove")
            }
        }
        .frame(minHeight: 44)
        .buttonStyle(.plain)
    }
}
