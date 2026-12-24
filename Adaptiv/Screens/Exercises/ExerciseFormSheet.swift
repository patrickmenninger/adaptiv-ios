import AdaptivKit
import SwiftUI

/// Add or edit an exercise: the web app's `ExerciseForm`. Nothing typed is lost on an error, and
/// closing with changes asks first.
struct ExerciseFormSheet: View {
    /// Nil adds a new one.
    private let exercise: ExerciseItem?
    private let writer: ExerciseWriteModel
    private let send: @MainActor (ExerciseWrite) async -> ExerciseWriteModel.Outcome
    /// Called once the exercise is saved, as the sheet closes.
    private let saved: @MainActor () -> Void
    private let showArchived: @MainActor () -> Void

    private enum Leaving {
        case close, archived
    }

    @Environment(\.dismiss) private var dismiss
    @State private var form: ExerciseForm
    /// What closing would lose nothing of.
    @State private var initial: ExerciseForm
    @State private var errors = ExerciseFormErrors()
    @State private var status: String?
    /// Set while asking whether to discard.
    @State private var leaving: Leaving?
    @ScaledMetric private var muscleWidth: CGFloat = 140

    init(
        exercise: ExerciseItem?, writer: ExerciseWriteModel,
        send: @escaping @MainActor (ExerciseWrite) async -> ExerciseWriteModel.Outcome,
        saved: @escaping @MainActor () -> Void, showArchived: @escaping @MainActor () -> Void = {}
    ) {
        self.exercise = exercise
        self.writer = writer
        self.send = send
        self.saved = saved
        self.showArchived = showArchived
        let form = exercise.map { ExerciseForm($0) } ?? ExerciseForm()
        _form = State(initialValue: form)
        _initial = State(initialValue: form)
    }

    private var isBusy: Bool { writer.running != nil }
    private var isChanged: Bool { form != initial }

    private var isSaving: Bool {
        switch writer.running {
        case .create?, .update?: true
        default: false
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let message = errors.message {
                        NoticeView(tone: .error, text: message)
                            .accessibilityIdentifier(AccessibilityID.exerciseFormError)
                    }
                    if let status {
                        NoticeView(tone: .info, text: status)
                    }
                    fields
                        .disabled(isBusy)
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(exercise == nil ? "Add exercise" : "Edit exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { leave(.close) }
                        .disabled(isBusy)
                        .accessibilityIdentifier(AccessibilityID.exerciseFormCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(isSaving ? "Saving…" : exercise == nil ? "Add exercise" : "Save") { save() }
                        .disabled(isBusy)
                        .accessibilityIdentifier(AccessibilityID.exerciseFormSave)
                }
            }
            .alert("Discard changes?", isPresented: isAsking, presenting: leaving) { target in
                Button("Discard", role: .destructive) { close(target) }
                Button("Keep editing", role: .cancel) {}
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isBusy || isChanged)
        .onChange(of: form.name) { errors.clear(.name) }
        .onChange(of: form.category) { errors.clear(.category) }
        .onChange(of: form.equipment) { errors.clear(.equipment) }
        .onChange(of: form.rest) { errors.clear(.defaultRest) }
        .onChange(of: form.instructions) { errors.clear(.instructions) }
        .onChange(of: form.primaryMuscles) { errors.clear(.primaryMuscles) }
        .onChange(of: form.secondaryMuscles) { errors.clear(.secondaryMuscles) }
        // "Exercise restored." stays until something new is typed; the form is blank right after it.
        .onChange(of: form) {
            if form != ExerciseForm() { status = nil }
        }
    }

    // MARK: - Fields

    @ViewBuilder private var fields: some View {
        field("Name", .name) {
            TextField("Name", text: $form.name)
                .modifier(InputBox())
                .accessibilityIdentifier(AccessibilityID.exerciseFormName)
        }
        if errors.archivedExerciseId != nil {
            archivedChoices
        }
        field("Category", .category) {
            Picker("Category", selection: $form.category) {
                ForEach(form.categoryOptions, id: \.self) { category in
                    Text(ExerciseText.label(category)).tag(category)
                }
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        field("Equipment (optional)", .equipment) {
            TextField("Equipment", text: $form.equipment)
                .modifier(InputBox())
                .accessibilityIdentifier(AccessibilityID.exerciseFormEquipment)
        }
        field("Default rest, seconds (optional)", .defaultRest) {
            TextField("Seconds", text: $form.rest)
                .keyboardType(.numberPad)
                .modifier(InputBox())
                .accessibilityLabel("Default rest, seconds")
                .accessibilityIdentifier(AccessibilityID.exerciseFormRest)
        }
        field("Instructions (optional)", .instructions) {
            TextField("Instructions", text: $form.instructions, axis: .vertical)
                .lineLimit(2...8)
                .modifier(InputBox())
                .accessibilityIdentifier(AccessibilityID.exerciseFormInstructions)
        }
        muscles("Primary muscles", .primaryMuscles, $form.primaryMuscles)
        muscles("Secondary muscles", .secondaryMuscles, $form.secondaryMuscles)
    }

    private func field<Input: View>(
        _ label: String, _ field: ExerciseFormField, @ViewBuilder _ input: () -> Input
    ) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.app(.footnote, .medium))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            input()
            fieldError(field)
        }
    }

    @ViewBuilder private func fieldError(_ field: ExerciseFormField) -> some View {
        if let message = errors.fields[field] {
            Text(message)
                .font(.app(.footnote))
                .foregroundStyle(Theme.danger)
        }
    }

    private var archivedChoices: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { archivedButtons }
            VStack(alignment: .leading, spacing: 8) { archivedButtons }
        }
        .disabled(isBusy)
    }

    @ViewBuilder private var archivedButtons: some View {
        Button(isRestoring ? "Restoring…" : "Restore") { restore() }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier(AccessibilityID.exerciseFormRestore)
        Button("Show archived") { leave(.archived) }
            .buttonStyle(QuietButtonStyle())
            .accessibilityIdentifier(AccessibilityID.exerciseFormShowArchived)
    }

    private var isRestoring: Bool {
        if case .restore? = writer.running { true } else { false }
    }

    private func muscles(
        _ title: String, _ field: ExerciseFormField, _ selected: Binding<Set<ServerValue<Muscle>>>
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.app(.footnote, .medium))
                .foregroundStyle(Theme.muted)
                .accessibilityAddTraits(.isHeader)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: muscleWidth), spacing: 8, alignment: .leading)],
                alignment: .leading, spacing: 8
            ) {
                ForEach(ExerciseForm.muscleOptions(selected.wrappedValue), id: \.self) { muscle in
                    muscleButton(muscle, title: title, selected: selected)
                }
            }
            fieldError(field)
        }
    }

    private func muscleButton(
        _ muscle: ServerValue<Muscle>, title: String, selected: Binding<Set<ServerValue<Muscle>>>
    ) -> some View {
        let isChosen = selected.wrappedValue.contains(muscle)
        return Button {
            if isChosen {
                selected.wrappedValue.remove(muscle)
            } else {
                selected.wrappedValue.insert(muscle)
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .accessibilityHidden(true)
                Text(ExerciseText.label(muscle))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.app(.subheadline, isChosen ? .bold : .regular))
            .multilineTextAlignment(.leading)
            .foregroundStyle(isChosen ? Theme.accentText : Theme.foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Both lists name the same muscles.
        .accessibilityLabel("\(ExerciseText.label(muscle)), \(title)")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    // MARK: - Actions

    private var isAsking: Binding<Bool> {
        Binding(get: { leaving != nil }, set: { if !$0 { leaving = nil } })
    }

    private func leave(_ target: Leaving) {
        if isChanged {
            leaving = target
        } else {
            close(target)
        }
    }

    private func close(_ target: Leaving) {
        if target == .archived { showArchived() }
        dismiss()
    }

    private func save() {
        status = nil
        guard let body = form.body else {
            errors = ExerciseFormErrors(problems: form.problems)
            announceErrors()
            return
        }
        errors = ExerciseFormErrors()
        let write = exercise.map { ExerciseWrite.update($0.id, body) } ?? .create(body)
        Task {
            switch await send(write) {
            case .saved:
                saved()
                dismiss()
            case .failed(let failure):
                errors = ExerciseFormErrors(failure)
                announceErrors()
            case .ignored:
                break
            }
        }
    }

    /// Brings back the archived exercise that has the typed name, and empties the form.
    private func restore() {
        guard let id = errors.archivedExerciseId else { return }
        status = nil
        Task {
            switch await send(.restore(id)) {
            case .saved:
                form = initial
                errors = ExerciseFormErrors()
                status = "Exercise restored."
                AccessibilityNotification.Announcement("Exercise restored.").post()
            case .failed(let failure):
                errors = ExerciseFormErrors(failure)
                announceErrors()
            case .ignored:
                break
            }
        }
    }

    private func announceErrors() {
        let fieldMessages = ExerciseFormField.allCases.compactMap { errors.fields[$0] }
        let text = ([errors.message].compactMap { $0 } + fieldMessages).joined(separator: " ")
        AccessibilityNotification.Announcement(text).post()
    }
}

/// A text input's box.
private struct InputBox: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(Theme.foreground)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}
