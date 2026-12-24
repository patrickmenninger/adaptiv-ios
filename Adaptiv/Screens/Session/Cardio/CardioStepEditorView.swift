import AdaptivKit
import SwiftUI

/// "Edit": the builder's step list over a copy of the session's steps, in place of the step views. Done
/// steps are read only; a change to a planned step asks why. Saving writes the log on this device only.
struct CardioStepEditorView: View {
    struct MovementTarget: Identifiable {
        /// The step's key.
        let id: UUID
        /// "Step 1", for the picker's title.
        let label: String
    }

    let model: CardioSessionModel
    @Binding var editing: CardioSessionScreen.Editing
    let subtitle: String
    let close: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(SessionModel.self) var session
    @State var adding: AddStepPlace?
    @State var movement: MovementTarget?
    @State var catalog = RemoteViewModel<CatalogViewData>()
    @State var isAsking = false
    @State var reason = ""
    @State var reasonError: String?
    @State var applyError: String?

    var body: some View {
        ScrollView {
            page.padding(.horizontal, 22).padding(.top, 8).padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            Text(subtitle)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            Text(
                (editing.locked.isEmpty ? "" : "Steps you've finished can't be changed. ")
                    + "The plan itself stays as it was; your changes are recorded with this workout."
            )
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
            if let units = model.log?.cardio?.units {
                StepList(
                    draft: $editing.draft,
                    context: StepContext(
                        units: units, sport: editing.draft.sport, movementName: { model.exerciseName($0) },
                        chooseMovement: { movement = MovementTarget(id: $0, label: $1) },
                        addToRepeat: { adding = .inRepeat($0) }, locked: editing.locked,
                        showsEmptyRepeatError: true))
                Button("Add a step") {
                    Keyboard.hide()
                    adding = .end
                }
                .buttonStyle(.pill(.quiet))
                .accessibilityIdentifier(AccessibilityID.builderAddStep)
            }
            ForEach(errors, id: \.self) { error in
                Text(error)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.cardioEditError)
            }
            if isAsking {
                reasonForm
            }
        }
        .addStepPopup(draft: $editing.draft, place: $adding)
        .fullScreenCover(item: $movement) { target in
            picker(target)
        }
    }

    private var header: some View {
        HStack(spacing: 14) {
            CircleButton(icon: .close, label: "Cancel", identifier: AccessibilityID.cardioEditCancel, action: close)
            Text("Change the steps").font(.dm(22, .bold)).foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            Button("Save") { done() }
                .buttonStyle(.pill())
                .disabled(!errors.isEmpty || isAsking)
                .accessibilityIdentifier(AccessibilityID.cardioEditSave)
        }
    }

    private var errors: [String] {
        guard let cardio = model.log?.cardio else { return [] }
        var lines: [String] = []
        do throws(StepProblems) {
            _ = try SessionSteps.rows(editing.draft.steps.forSaving, sport: cardio.sport, units: cardio.units)
        } catch {
            lines = error.lines
        }
        if let index = editing.currentIndex,
            let repeatError = SessionSteps.repeatCountError(
                editing.draft.steps, intervals: editing.intervals, currentIndex: index)
        {
            lines.append(repeatError)
        }
        if let applyError { lines.append(applyError) }
        return lines
    }

    private var reasonForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Why change the plan?")
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            TextField("", text: $reason.limited(to: DeviationRules.maxReason))
                .builderInput()
                .accessibilityLabel("Why change the plan?")
                .accessibilityIdentifier(AccessibilityID.cardioEditReason)
                .onChange(of: reason) { reasonError = nil }
            if let reasonError {
                Text(reasonError)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.danger)
            }
            HStack(spacing: 8) {
                Button("Save changes") {
                    do throws(DeviationRules.ReasonProblem) {
                        apply(reason: try DeviationRules.requiredReason(reason))
                    } catch {
                        reasonError = error.message
                    }
                }
                .buttonStyle(AccentButtonStyle())
                .accessibilityIdentifier(AccessibilityID.cardioEditConfirm)
                LoggerQuietButton(text: "Cancel") {
                    isAsking = false
                    reasonError = nil
                }
            }
        }
        .padding(12)
        .card()
    }

    private func done() {
        Keyboard.hide()
        applyError = nil
        guard errors.isEmpty else { return }
        let planned = Set(model.log?.cardio?.rows.map(\.id) ?? [])
        if SessionSteps.needsReason(before: editing.before, after: editing.draft.steps.forSaving, planned: planned) {
            isAsking = true
        } else {
            apply(reason: nil)
        }
    }

    private func apply(reason: String?) {
        Keyboard.hide()
        if let problem = model.applyStepEdit(before: editing.before, after: editing.draft.steps.forSaving, reason: reason) {
            applyError = problem
            isAsking = false
        } else {
            close()
        }
    }

    private func picker(_ target: MovementTarget) -> some View {
        ExercisePickerSheet(
            library: model.library, catalog: catalog,
            loadCatalog: { await session.loadCatalog(into: catalog) },
            add: { picked in
                model.addToLibrary(picked)
                if let row = picked.first, var step = editing.draft.step(target.id) {
                    step.exerciseId = row.id
                    editing.draft.update(step)
                }
            },
            isSingle: true, title: "Choose exercise")
    }
}
