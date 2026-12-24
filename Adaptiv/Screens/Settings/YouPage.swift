import AdaptivKit
import SwiftUI

/// Who you are: name, time zone, week start, records, weight and signing out.
struct YouPage: View {
    private enum Popup: Hashable {
        case name, weekStart
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(SettingsModel.self) private var model
    @State private var edit = SettingsEdit()
    @State private var popup: Popup?
    @State private var isPickingTimezone = false

    var body: some View {
        SettingsScaffold(title: SettingsPage.you.title) {
            SettingsData { view in
                if let fields = model.shown {
                    rows(fields, view)
                }
            }
            SettingsMessages(edit: edit)
            signOut
        }
        .refreshesSettings()
        .popup(
            isPresented: Binding(get: { popup != nil }, set: { if !$0 { popup = nil } }),
            title: popup == .weekStart ? "Week starts on" : "Name",
            subtitle: popup == .weekStart ? SettingsText.weekStartHelp : nil
        ) {
            popupCard
        }
        .sheet(isPresented: $isPickingTimezone) {
            if let draft = model.draft {
                TimezonePickerSheet(stored: draft.base.timezone, selected: draft.fields.timezone) { name in
                    Task { await save(.timezone) { $0.timezone = name } }
                }
            }
        }
    }

    @ViewBuilder private func rows(_ fields: SettingsFields, _ view: SettingsViewData) -> some View {
        row(
            "Name", fields.displayName.isEmpty ? SettingsText.notSet : fields.displayName, .displayName,
            identifier: AccessibilityID.settingsName
        ) {
            edit.begin(model.draft?.fields.displayName ?? "")
            popup = .name
        }
        row(
            "Time zone", SettingsText.place(fields.timezone), .timezone,
            identifier: AccessibilityID.settingsTimezone
        ) {
            edit.begin()
            isPickingTimezone = true
        }
        row(
            "Week starts on", SettingsText.weekday(fields.weekStart), .weekStart,
            identifier: AccessibilityID.settingsWeekStart
        ) {
            edit.begin()
            popup = .weekStart
        }
        NavigationLink(value: AppRoute.records) {
            SettingsLine(title: "Records", subtitle: RecordsContent.subtitle, height: 66) { SettingsValue() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.moreRow("records"))
        NavigationLink(value: AppRoute.weight) {
            SettingsLine(
                title: WeightText.title,
                subtitle: WeightText.rowMeta(view.weight, unit: view.profile.weightUnit), height: 66
            ) { SettingsValue() }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.settingsWeight)
    }

    private func row(
        _ title: String, _ value: String, _ field: SettingsField, identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            SettingsLine(title: title) {
                SettingsValue(text: value, isSaving: model.saving == field)
            }
        }
        .buttonStyle(.plain)
        .disabled(model.isBusy)
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var popupCard: some View {
        switch popup {
        case .name:
            SettingsFieldPopup(
                edit: edit, label: "Display name", placeholder: "Your name", limit: SettingsDraft.nameLimit,
                canClear: false
            ) { name in
                await save(.displayName) { $0.displayName = name }
            }
        case .weekStart:
            if let fields = model.shown {
                SettingsChoicePopup(
                    edit: edit, options: WeekStart.allCases.map { ($0, SettingsText.weekday($0)) },
                    selected: fields.weekStart
                ) { day in
                    await save(.weekStart) { $0.weekStart = day }
                }
            }
        case nil:
            EmptyView()
        }
    }

    @ViewBuilder private var signOut: some View {
        Button {
            Task { await session.signOut() }
        } label: {
            HStack(spacing: 10) {
                if session.isSigningOut { ProgressView() }
                Text(session.isSigningOut ? "Signing out…" : "Sign out")
                    .font(.dm(17, .semibold))
                    .foregroundStyle(Theme.danger)
            }
            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(session.isSigningOut)
        .accessibilityIdentifier(AccessibilityID.signOut)
        if case .signedIn(_, let email) = session.state, !email.isEmpty {
            Text("Signed in as \(email)")
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
        }
    }

    private func save(_ field: SettingsField, _ change: (inout SettingsFields) -> Void) async -> Bool {
        await edit.save(field, model: model, session: session, changes: changes, change)
    }
}
