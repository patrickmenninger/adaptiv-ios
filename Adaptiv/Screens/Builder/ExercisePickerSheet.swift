import AdaptivKit
import SwiftUI

/// The exercises, over the whole screen, and a new one where the one looked for is not there.
///
/// The search, the filters and what is ticked start empty on every opening.
struct ExercisePickerSheet: View {
    let library: [PickerExercise]
    /// What was lifted last, when that is known.
    var last: ExercisesViewData?
    /// In the order they were picked. The caller's library may not have a new one yet.
    let add: @MainActor ([PickerExercise]) -> Void
    /// One exercise, chosen by tapping it.
    var isSingle = false
    var title = "Add exercises"
    /// An exercise that is shown but cannot be chosen: the one being replaced.
    var excluded: UUID?

    @Environment(SessionModel.self) var session
    @Environment(DataChanges.self) var changes
    @Environment(\.dismiss) var dismiss
    @State var search = ExerciseSearch()
    @State var selection = PickerSelection()
    @State var writer = ExerciseWriteModel()
    @State var isCreating = false
    /// Added or restored here.
    @State var created: [PickerExercise] = []

    private var all: [PickerExercise] { library.adding(created) }

    var body: some View {
        let live = all.filter { $0.archivedAt == nil }
        let shown = search.results(live)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 14) {
                CircleButton(icon: .close, label: "Close", identifier: AccessibilityID.pickerClose) { dismiss() }
                Text(title).font(.dm(24, .bold)).foregroundStyle(Theme.foreground).accessibilityAddTraits(.isHeader)
            }
            .padding(.bottom, 4)
            ExerciseFilters(
                muscles: ExerciseSearch.muscles(of: live), equipment: ExerciseSearch.equipment(of: live),
                muscle: $search.muscle, chosen: $search.equipment)
            ScrollView {
                LazyVStack(spacing: 0) {
                    newExercise
                    ForEach(shown) { row($0) }
                    if shown.isEmpty { nothing(live) }
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
        .screenBackground()
        .tint(Theme.structureText)
        .sheet(isPresented: $isCreating, onDismiss: chooseNew) {
            ExerciseFormSheet(
                exercise: nil, searched: search.query, writer: writer, send: { await send($0) }, saved: keep)
        }
    }

    /// - Parameter body: Nil when an archived one was restored.
    private func keep(_ id: UUID, _ body: ExerciseBody?) {
        let archived = all.first { $0.id == id }?.restored
        guard let row = body.map({ PickerExercise(id: id, $0) }) ?? archived else { return }
        created = created.adding([row])
        search = ExerciseSearch()
        if !isSingle, !selection.contains(id) { selection.toggle(id) }
    }

    /// What was made to be chosen is chosen, once its form has gone.
    private func chooseNew() {
        if isSingle, let row = created.last { commit([row]) }
    }

    private func send(_ write: ExerciseWrite) async -> ExerciseWriteModel.Outcome {
        guard let dependencies = session.dependencies else { return .ignored }
        // The library here is the caller's, and the new row is added to it.
        return await writer.perform(write, api: dependencies.api, changes: changes) { false }
    }

    // MARK: - The list

    private var newExercise: some View {
        let name = search.query.trimmingCharacters(in: .whitespacesAndNewlines)
        return Button {
            Keyboard.hide()
            isCreating = true
        } label: {
            HStack(spacing: 14) {
                Icon.plus.view(20)
                    .foregroundStyle(Theme.structureText)
                    .frame(width: 40, height: 40)
                    .background(Theme.pill, in: Circle())
                Text(name.isEmpty ? "New exercise" : "New exercise “\(name)”")
                    .font(.dm(17, .semibold))
                    .foregroundStyle(Theme.structureText)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 66)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.pickerNew)
    }

    private func nothing(_ live: [PickerExercise]) -> some View {
        let elsewhere = ExerciseSearch(query: search.query).results(live).count
        return VStack(spacing: 4) {
            Text(live.isEmpty ? "No exercises here yet" : "Nothing found")
                .font(.dm(18, .semibold))
                .foregroundStyle(Theme.foreground)
            if search.isFiltered, elsewhere > 0 {
                link("\(elsewhere) \(elsewhere == 1 ? "match" : "matches") in All") {
                    search = ExerciseSearch(query: search.query)
                }
            } else if !search.query.isEmpty {
                link("Clear search") { search.query = "" }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
    }

    private func link(_ text: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.dm(16, .semibold))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
    }

    private func row(_ item: PickerExercise) -> some View {
        let isOn = selection.contains(item.id)
        let isExcluded = item.id == excluded
        return Button {
            if isSingle { commit([item]) } else { selection.toggle(item.id) }
        } label: {
            LibraryRow(title: item.name, detail: isExcluded ? "Being replaced" : ExerciseText.detail(item)) {
                HStack(spacing: 14) {
                    LastTime(set: last?.exercises.first { $0.id == item.id }?.last, unit: last?.unit)
                    if !isSingle { mark(isOn) }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isExcluded)
        .opacity(isExcluded ? 0.5 : 1)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(AccessibilityID.pickerRow(item.name))
    }

    private func mark(_ isOn: Bool) -> some View {
        ZStack {
            if isOn {
                Circle().fill(Theme.primary)
                Icon.check.view(15).foregroundStyle(Theme.onPrimary)
            } else {
                Circle().strokeBorder(Theme.muted2, lineWidth: 1.8)
            }
        }
        .frame(width: 24, height: 24)
        .accessibilityHidden(true)
    }

    private var bottom: some View {
        HStack(spacing: 10) {
            SearchField(prompt: "Search exercises", text: $search.query, identifier: AccessibilityID.pickerSearch)
            if !selection.ids.isEmpty {
                Button {
                    commit(selection.rows(all))
                } label: {
                    Text("Add \(selection.ids.count)").font(.dm(17, .bold)).padding(.vertical, 5)
                }
                .buttonStyle(.pill())
                .accessibilityIdentifier(AccessibilityID.pickerAdd)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(alignment: .bottom) { BottomFade() }
    }

    private func commit(_ picked: [PickerExercise]) {
        guard !picked.isEmpty else { return }
        add(picked)
        dismiss()
    }
}

/// The two categories of an exercise as filters: the muscle, and under it what it is done with.
struct ExerciseFilters: View {
    let muscles: [Muscle]
    let equipment: [Equipment]
    @Binding var muscle: Muscle?
    @Binding var chosen: Equipment?

    var body: some View {
        if !muscles.isEmpty {
            FilterPills(
                options: [(value: Muscle?.none, title: "All")]
                    + muscles.map { (value: Muscle?.some($0), title: MuscleSummary.label($0)) }, selection: $muscle)
        }
        EquipmentFilter(equipment: equipment, chosen: $chosen)
    }
}

/// Nothing where there is nothing to choose between.
struct EquipmentFilter: View {
    let equipment: [Equipment]
    @Binding var chosen: Equipment?

    var body: some View {
        if equipment.count > 1 || chosen != nil {
            FilterPills(
                options: [(value: Equipment?.none, title: "Any equipment")]
                    + equipment.map { (value: Equipment?.some($0), title: $0.title) }, selection: $chosen)
        }
    }
}
