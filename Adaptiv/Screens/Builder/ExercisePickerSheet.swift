import AdaptivKit
import SwiftUI

/// Exercises from the library and the exercise database: search, category filter, quantities.
///
/// The search, the filter and what is ticked start empty on every opening.
struct ExercisePickerSheet: View {
    let library: [PickerExercise]
    let catalog: RemoteViewModel<CatalogViewData>
    let loadCatalog: @MainActor () async -> Void
    /// Library rows in the order they were picked, quantities expanded.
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

    static let unreachable = "Could not reach the server. Check your connection and try again."

    var body: some View {
        let items = ExercisePickerList.merge(library: library, catalog: catalog.value?.items ?? [])
        let shown = ExercisePickerList.filter(items, query: query, category: category)
        NavigationStack {
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    search
                    categories
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                ScrollView {
                    LazyVStack(spacing: 6) {
                        catalogState
                        if shown.items.isEmpty && !catalog.state.isLoading && !items.isEmpty {
                            message("No exercises match.")
                        }
                        if items.isEmpty && catalog.value != nil {
                            message("No exercises yet.")
                        }
                        ForEach(shown.items) { item in
                            row(item)
                        }
                        if shown.total > shown.items.count {
                            message("Showing \(shown.items.count) of \(shown.total). Refine your search.")
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                }
                .scrollDismissesKeyboard(.immediately)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                addBar(items)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                        .disabled(isAdding)
                        .accessibilityIdentifier(AccessibilityID.pickerClose)
                }
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isAdding)
        .task { await loadCatalog() }
    }

    private var search: some View {
        HStack(spacing: 0) {
            TextField("Search exercises", text: $query)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel("Search exercises")
                .accessibilityIdentifier(AccessibilityID.pickerSearch)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.muted)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.leading, 12)
        .frame(minHeight: 44)
        .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var categories: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(ExercisePickerList.categories, id: \.category) { entry in
                    let isOn = category == entry.category
                    Button {
                        category = isOn ? nil : entry.category
                    } label: {
                        Text(entry.label)
                            .font(.app(.subheadline))
                            .foregroundStyle(isOn ? Theme.onPrimary : Theme.muted)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(isOn ? Theme.primary : Theme.cell, in: Capsule())
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var catalogState: some View {
        if let failure = catalog.state.error, catalog.value == nil {
            VStack(alignment: .leading, spacing: 4) {
                NoticeView(tone: .error, text: "Could not load the exercise database. \(failure.message)")
                Button("Retry") {
                    Task { await loadCatalog() }
                }
                .font(.app(.subheadline, .medium))
                .frame(minHeight: 44)
                .accessibilityIdentifier(AccessibilityID.pickerRetry)
            }
        } else if catalog.value == nil {
            message("Loading the exercise database…")
        }
    }

    private func message(_ text: String) -> some View {
        Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
    }

    private func row(_ item: PickerItem) -> some View {
        let quantity = selection.quantity(of: item.id)
        let isExcluded = item.source == .library && item.itemId == excluded
        return HStack(spacing: 4) {
            Button {
                if isSingle {
                    commit([item])
                } else {
                    selection.toggle(item.id)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                        .font(.app(.body, .medium))
                        .foregroundStyle(Theme.foreground)
                    Text(item.detail)
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                    if item.source == .library {
                        Text(isExcluded ? "Being replaced" : "In your library")
                            .font(.app(.caption2))
                            .foregroundStyle(Theme.structureText)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    if quantity > 0 {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Theme.structureText, lineWidth: 2)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isAdding || isExcluded)
            .opacity(isExcluded ? 0.5 : 1)
            .accessibilityAddTraits(quantity > 0 ? .isSelected : [])
            .accessibilityIdentifier(AccessibilityID.pickerRow(item.name))
            if quantity > 0 {
                stepper("minus", label: "Fewer \(item.name)") { selection.setQuantity(item.id, quantity - 1) }
                Text("\(quantity)")
                    .font(.app(.subheadline).monospacedDigit())
                    .accessibilityLabel("Quantity \(quantity)")
                stepper("plus", label: "More \(item.name)") { selection.setQuantity(item.id, quantity + 1) }
            }
        }
    }

    private func stepper(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isAdding)
        .accessibilityLabel(label)
    }

    private func addBar(_ items: [PickerItem]) -> some View {
        VStack(spacing: 6) {
            if let error {
                Text(error)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.pickerError)
            }
            if !isSingle {
                addButton(items)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.sheet)
    }

    private func addButton(_ items: [PickerItem]) -> some View {
        Button {
            commit(selection.expanded(items))
        } label: {
            Text(isAdding ? "Adding…" : "Add (\(selection.total))")
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(selection.total == 0 || isAdding)
        .opacity(selection.total == 0 || isAdding ? 0.5 : 1)
        .accessibilityIdentifier(AccessibilityID.pickerAdd)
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
