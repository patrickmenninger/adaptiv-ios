import AdaptivKit
import SwiftUI

/// Add or edit an exercise. The equipment and the muscles are chosen, not typed in the name. Nothing typed is lost on
/// an error, and closing with changes asks first.
struct ExerciseFormSheet: View {
    /// Nil adds a new one.
    private let exercise: ExerciseItem?
    private let writer: ExerciseWriteModel
    private let send: @MainActor (ExerciseWrite) async -> ExerciseWriteModel.Outcome
    /// Called once the exercise is saved, as the sheet closes; without a body if it was an archived one, restored.
    private let saved: @MainActor (UUID, ExerciseBody?) -> Void
    /// Nil where there is no list of archived exercises to show: then restoring one is all there is to do.
    private let showArchived: (@MainActor () -> Void)?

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
    @FocusState private var isNaming: Bool
    @ScaledMetric private var choiceWidth: CGFloat = 140

    init(
        exercise: ExerciseItem?, searched: String = "", writer: ExerciseWriteModel,
        send: @escaping @MainActor (ExerciseWrite) async -> ExerciseWriteModel.Outcome,
        saved: @escaping @MainActor (UUID, ExerciseBody?) -> Void = { _, _ in },
        showArchived: (@MainActor () -> Void)? = nil
    ) {
        self.exercise = exercise
        self.writer = writer
        self.send = send
        self.saved = saved
        self.showArchived = showArchived
        let form = exercise.map { ExerciseForm($0) } ?? ExerciseForm(searched: searched)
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
        SheetPage(
            title: exercise == nil ? "New exercise" : "Edit exercise",
            closeIdentifier: AccessibilityID.exerciseFormCancel, isLocked: isBusy,
            // Closing with changes asks first.
            close: { leave(.close) },
            trailing: {
                Button(isSaving ? "Saving…" : exercise == nil ? "Add exercise" : "Save") { save() }
                    .buttonStyle(.pill())
                    .disabled(isBusy)
                    .accessibilityIdentifier(AccessibilityID.exerciseFormSave)
            }
        ) {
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
            .padding(.top, 16)
        }
        .alert("Discard changes?", isPresented: isAsking, presenting: leaving) { target in
            Button("Discard", role: .destructive) { close(target) }
            Button("Keep editing", role: .cancel) {}
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isBusy || isChanged)
        .onChange(of: form.name) { errors.clear(.name) }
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
            TextField("Name", text: $form.name, prompt: Text("Bench press").foregroundStyle(Theme.placeholder))
                .builderInput()
                .focused($isNaming)
                .onChange(of: isNaming) { if !isNaming { form.moveEquipmentOutOfName() } }
                .accessibilityIdentifier(AccessibilityID.exerciseFormName)
        }
        if errors.archivedExerciseId != nil {
            archivedChoices
        }
        choices("Equipment", .equipment) {
            ForEach(Equipment.allCases, id: \.self) { equipment in
                choice(equipment.title, group: "Equipment", isChosen: form.equipment == equipment) {
                    form.equipment = equipment
                }
            }
        }
        choices("Main muscles", .primaryMuscles) { muscles("Main muscles", $form.primaryMuscles) }
        choices("Helping muscles (optional)", .secondaryMuscles) {
            muscles("Helping muscles", $form.secondaryMuscles)
        }
        field("Default rest, seconds (optional)", .defaultRest) {
            TextField("Seconds", text: $form.rest)
                .keyboardType(.numberPad)
                .builderInput()
                .accessibilityLabel("Default rest, seconds")
                .accessibilityIdentifier(AccessibilityID.exerciseFormRest)
        }
        field("How to do it (optional)", .instructions) {
            TextField("How to do it", text: $form.instructions, axis: .vertical)
                .lineLimit(2...8)
                .builderInput()
                .accessibilityIdentifier(AccessibilityID.exerciseFormInstructions)
        }
    }

    private func field<Input: View>(
        _ label: String, _ field: ExerciseFormField, @ViewBuilder _ input: () -> Input
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
                .accessibilityHidden(true)
            input()
            fieldError(field)
        }
    }

    @ViewBuilder private func fieldError(_ field: ExerciseFormField) -> some View {
        if let message = errors.fields[field] {
            Text(message)
                .font(.dm(14))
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
            .buttonStyle(.pill(.quiet))
            .accessibilityIdentifier(AccessibilityID.exerciseFormRestore)
        if showArchived != nil {
            Button("Show archived") { leave(.archived) }
                .buttonStyle(.pill(.quiet))
                .accessibilityIdentifier(AccessibilityID.exerciseFormShowArchived)
        }
    }

    private var isRestoring: Bool {
        if case .restore? = writer.running { true } else { false }
    }

    private func choices<Choices: View>(
        _ title: String, _ field: ExerciseFormField, @ViewBuilder _ choices: () -> Choices
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            SectionTitle(title: title).padding(.top, 8)
            fieldError(field)
            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: choiceWidth), spacing: 8, alignment: .leading)],
                alignment: .leading, spacing: 4, content: choices)
        }
    }

    private func muscles(_ title: String, _ selected: Binding<Set<ServerValue<Muscle>>>) -> some View {
        ForEach(ExerciseForm.muscleOptions(selected.wrappedValue), id: \.self) { muscle in
            let isChosen = selected.wrappedValue.contains(muscle)
            choice(ExerciseText.label(muscle), group: title, isChosen: isChosen) {
                if isChosen {
                    selected.wrappedValue.remove(muscle)
                } else {
                    selected.wrappedValue.insert(muscle)
                }
            }
        }
    }

    private func choice(_ name: String, group: String, isChosen: Bool, choose: @escaping () -> Void) -> some View {
        Button {
            Keyboard.hide()
            choose()
        } label: {
            HStack(spacing: 10) {
                PickMark(isOn: isChosen)
                Text(name)
                    .font(.dm(16, isChosen ? .semibold : .regular))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .multilineTextAlignment(.leading)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The muscles are listed twice.
        .accessibilityLabel("\(name), \(group)")
        .accessibilityIdentifier("exercise.form.\(group.lowercased()).\(name.lowercased())")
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
        if target == .archived { showArchived?() }
        dismiss()
    }

    private func save() {
        status = nil
        form.moveEquipmentOutOfName()
        guard let body = form.body else {
            errors = ExerciseFormErrors(problems: form.problems)
            announceErrors()
            return
        }
        errors = ExerciseFormErrors()
        let write = exercise.map { ExerciseWrite.update($0.id, body) } ?? .create(body)
        Task {
            switch await send(write) {
            case .saved(let id):
                saved(id, body)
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
            case .saved where showArchived == nil:
                saved(id, nil)
                dismiss()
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
