import AdaptivKit
import SwiftUI

/// Exercises from the library and the exercise database, over the whole screen.
///
/// The search, the filter and what is ticked start empty on every opening.
struct ExercisePickerSheet: View {
    let library: [PickerExercise]
    let catalog: RemoteViewModel<CatalogViewData>
    /// What was lifted last, when that is known.
    var last: ExercisesViewData?
    let loadCatalog: @MainActor () async -> Void
    /// Library rows in the order they were picked.
    let add: @MainActor ([PickerExercise]) -> Void
    /// One exercise, chosen by tapping it.
    var isSingle = false
    var title = "Add exercises"
    /// A library exercise that is shown but cannot be chosen: the one being replaced.
    var excluded: UUID?

    @Environment(SessionModel.self) var session
    @Environment(\.dismiss) var dismiss
    @State var query = ""
    @State var category: ExerciseCategory?
    @State var selection = PickerSelection()
    @State var isAdding = false
    @State var error: String?

    private static let filters: [(value: ExerciseCategory?, title: String)] = {
        var filters: [(value: ExerciseCategory?, title: String)] = [(value: nil, title: "All")]
        for (category, title) in LibrarySearch.ExerciseFilter.categories {
            filters.append((value: category, title: title))
        }
        return filters
    }()

    static let unreachable = "Could not reach the server. Check your connection and try again."

    var body: some View {
        let items = ExercisePickerList.merge(library: library, catalog: catalog.value?.items ?? [])
        let shown = ExercisePickerList.filter(items, query: query, category: category)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                CircleButton(icon: .close, label: "Close", identifier: AccessibilityID.pickerClose) { dismiss() }
                    .disabled(isAdding)
                Text(title).font(.dm(24, .bold)).foregroundStyle(Theme.foreground).accessibilityAddTraits(.isHeader)
            }
            FilterPills(options: Self.filters, selection: $category)
            ScrollView {
                LazyVStack(spacing: 0) {
                    if shown.items.isEmpty && !catalog.state.isLoading { nothing(items) }
                    ForEach(shown.items) { row($0) }
                    if shown.total > shown.items.count {
                        message("Showing \(shown.items.count) of \(shown.total). Search to see the others.")
                    }
                    catalogState
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.immediately)
        }
        .padding(.horizontal, 22)
        .padding(.top, 8)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom(items) }
        .screenBackground()
        .tint(Theme.structureText)
        .task { await loadCatalog() }
    }

    @ViewBuilder private func nothing(_ items: [PickerItem]) -> some View {
        let elsewhere = ExercisePickerList.filter(items, query: query, category: nil).total
        VStack(spacing: 4) {
            Text(query.isEmpty ? "No exercises here yet" : "Nothing found")
                .font(.dm(18, .semibold))
                .foregroundStyle(Theme.foreground)
            if category != nil, elsewhere > 0 {
                link("\(elsewhere) \(elsewhere == 1 ? "match" : "matches") in All") { category = nil }
            } else if !query.isEmpty {
                link("Clear search") { query = "" }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    private func link(_ text: String, action: @escaping () -> Void) -> some View {
        Button(text, action: action)
            .font(.dm(16, .semibold))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .buttonStyle(.plain)
    }

    @ViewBuilder private var catalogState: some View {
        if let failure = catalog.state.error, catalog.value == nil {
            VStack(alignment: .leading, spacing: 4) {
                NoticeView(tone: .error, text: "Could not load the exercise database. \(failure.message)")
                link("Retry") { Task { await loadCatalog() } }
                    .accessibilityIdentifier(AccessibilityID.pickerRetry)
            }
            .padding(.top, 12)
        } else if catalog.value == nil {
            message("Loading the exercise database…")
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
    }

    private func row(_ item: PickerItem) -> some View {
        let isOn = selection.quantity(of: item.id) > 0
        let isExcluded = item.source == .library && item.itemId == excluded
        return Button {
            if isSingle { commit([item]) } else { selection.toggle(item.id) }
        } label: {
            LibraryRow(title: item.name, detail: isExcluded ? "Being replaced" : item.words) {
                HStack(spacing: 14) {
                    if item.source == .library {
                        LastTime(set: last?.exercises.first { $0.id == item.itemId }?.last, unit: last?.unit)
                    }
                    if !isSingle { mark(isOn) }
                }
            }
        }
        .buttonStyle(.plain)
        .disabled(isAdding || isExcluded)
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

    private func bottom(_ items: [PickerItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if let error {
                Text(error)
                    .font(.dm(14))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.pickerError)
            }
            HStack(spacing: 10) {
                SearchField(prompt: "Search exercises", text: $query, identifier: AccessibilityID.pickerSearch)
                if selection.total > 0 {
                    Button {
                        commit(selection.expanded(items))
                    } label: {
                        Text(isAdding ? "Adding…" : "Add \(selection.total)").font(.dm(17, .bold)).padding(.vertical, 5)
                    }
                    .buttonStyle(.pill())
                    .disabled(isAdding)
                    .accessibilityIdentifier(AccessibilityID.pickerAdd)
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(alignment: .bottom) { BottomFade() }
    }

    /// Catalog picks become library rows first. Adding twice is safe, so after a failure the button
    /// stays for the user to press again.
    private func commit(_ picked: [PickerItem]) {
        guard !picked.isEmpty, !isAdding, let dependencies = session.dependencies else { return }
        isAdding = true
        error = nil
        Task {
            var added: [PickerExercise] = []
            let catalogIds = PickerSelection.catalogIds(picked)
            if !catalogIds.isEmpty {
                do throws(WriteFailure) {
                    added = try await dependencies.api.addFromCatalog(
                        AddFromCatalogBody(catalogIds: catalogIds)
                    ).rows
                } catch {
                    switch error {
                    case .notSent, .uncertain: self.error = Self.unreachable
                    default: self.error = error.userFacingError.message
                    }
                    isAdding = false
                    return
                }
            }
            add(PickerSelection.rows(picked, library: library, added: added))
            dismiss()
        }
    }
}
