import AdaptivKit
import SwiftUI

private func color(_ tone: IntegrationsPage.Tone) -> Color {
    switch tone {
    case .good: Theme.good
    case .bad: Theme.danger
    case .neutral: Theme.muted
    }
}

/// The status in its colour, under the page's title.
private struct StatusText: View {
    let status: IntegrationsPage.Status

    var body: some View {
        Text(status.text)
            .font(.dm(16, .semibold))
            .foregroundStyle(color(status.tone))
            .padding(.bottom, 8)
    }
}

private struct StatusLines: View {
    let lines: [IntegrationsPage.Line]

    var body: some View {
        ForEach(lines) { line in
            SettingsLine(title: line.label, titleColor: Theme.muted, height: 48) {
                Text(line.value)
                    .font(.dm(16, .medium))
                    .foregroundStyle(line.isDanger ? Theme.danger : Theme.foreground)
                    .multilineTextAlignment(.trailing)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// What a write said, under its button.
private struct WriteMessage: View {
    let message: IntegrationsMessage
    let identifier: String

    var body: some View {
        Text(message.text)
            .font(.dm(15))
            .foregroundStyle(message.isError ? Theme.danger : Theme.structureText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
    }
}

/// Garmin: its state, sync now, the key's date, the recent syncs and what is imported.
struct GarminPage: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(GarminModel.self) private var model
    @State private var keyDate = KeyDateDraft()

    var body: some View {
        SettingsScaffold(title: SettingsPage.garmin.title) {
            IntegrationsData { value, page in
                GarminContent(
                    page: page, today: value.today, model: model, keyDate: $keyDate, sync: sync, save: saveKey)
                    .onChange(of: value.garmin.keyExpiresOn, initial: true) { _, date in keyDate.receive(date) }
            }
        }
        // Not on the way out of a sync, which runs to its end.
        .onDisappear { model.clearMessages() }
    }

    private func sync(retry: Bool) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        // Not the page's task: leaving must not cancel a sync.
        Task {
            announce(await model.sync(retry: retry, userId: userId, dependencies: dependencies, changes: changes))
        }
    }

    private func saveKey() {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        let date = keyDate.value
        Task {
            announce(await model.saveKey(date, userId: userId, dependencies: dependencies, changes: changes))
        }
    }

    private func announce(_ message: String?) {
        if let message { AccessibilityNotification.Announcement(message).post() }
    }
}

private struct GarminContent: View {
    let page: IntegrationsPage
    let today: CalendarDate
    let model: GarminModel
    @Binding var keyDate: KeyDateDraft
    let sync: (_ retry: Bool) -> Void
    let save: () -> Void

    private var garmin: IntegrationsPage.Garmin { page.garmin }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StatusText(status: garmin.status)
            if let action = garmin.action {
                Text(action)
                    .font(.dm(15))
                    .foregroundStyle(Theme.foreground)
                    .padding(.bottom, 8)
            }
            StatusLines(lines: garmin.lines)
            if garmin.canSync {
                syncButton
                if let note = garmin.keyNote {
                    Text(note.text)
                        .font(.dm(15, note.isDanger ? .medium : .regular))
                        .foregroundStyle(note.isDanger ? Theme.danger : Theme.muted)
                        .padding(.top, 14)
                }
                keyForm
            }
            if let reason = garmin.blockedReason {
                SettingsNote(text: reason)
            }
            runs
            metrics(IntegrationsText.availableTitle, page.available, color: Theme.foreground)
            metrics(IntegrationsText.unavailableTitle, page.unavailable, color: Theme.muted)
        }
    }

    private var syncButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                sync(garmin.retry)
            } label: {
                Text(
                    model.isSyncing
                        ? IntegrationsText.syncing
                        : garmin.retry ? IntegrationsText.retrySync : IntegrationsText.syncNow
                )
                .multilineTextAlignment(.center)
            }
            .buttonStyle(.pill(.large))
            .disabled(model.isBusy)
            .accessibilityIdentifier(AccessibilityID.integrationsSync)
            if let message = model.syncMessage {
                WriteMessage(message: message, identifier: AccessibilityID.integrationsSyncMessage)
            }
        }
        .padding(.top, 16)
    }

    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            SettingsLine(title: IntegrationsText.keyLabel) {
                if let value = keyDate.value {
                    HStack(spacing: 8) {
                        DatePicker(
                            IntegrationsText.keyLabel, selection: selection(value),
                            in: PickerValues.date(keyDate.earliest(today: today))...,
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .pickerCalendar()
                        .accessibilityIdentifier(AccessibilityID.integrationsKeyDate)
                        SettingsLink(title: IntegrationsText.keyClear) { pick(nil) }
                            .accessibilityIdentifier(AccessibilityID.integrationsKeyClear)
                    }
                } else {
                    HStack(spacing: 12) {
                        Text(IntegrationsText.keyNotSet).font(.dm(16)).foregroundStyle(Theme.muted)
                        SettingsLink(title: IntegrationsText.keySet) { pick(today) }
                            .accessibilityIdentifier(AccessibilityID.integrationsKeySet)
                    }
                }
            }
            Text(IntegrationsText.keyHelp)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            Button(model.isSavingKey ? IntegrationsText.saving : IntegrationsText.save, action: save)
                .buttonStyle(.pill(.quiet))
                .disabled(model.isBusy)
                .accessibilityIdentifier(AccessibilityID.integrationsKeySave)
            if let message = model.keyMessage {
                WriteMessage(message: message, identifier: AccessibilityID.integrationsKeyMessage)
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var runs: some View {
        SectionTitle(title: IntegrationsText.recentSyncs)
            .padding(.top, 30)
        if page.runs.isEmpty {
            SettingsLine(title: IntegrationsText.noSyncs, titleColor: Theme.muted)
        } else {
            ForEach(page.runs) { run in
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(run.status).font(.dm(16, .semibold)).foregroundStyle(color(run.tone))
                        Text(run.kind).foregroundStyle(Theme.muted)
                    }
                    Text(run.time).foregroundStyle(Theme.muted)
                    Text(run.counts).foregroundStyle(Theme.foreground)
                    if let error = run.error {
                        Text(error).foregroundStyle(Theme.danger)
                    }
                }
                .font(.dm(14))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { Hairline() }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private func metrics(_ title: String, _ items: [String], color: Color) -> some View {
        SectionTitle(title: title)
            .padding(.top, 30)
            .padding(.bottom, 8)
        VStack(alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { item in
                Text(item)
            }
        }
        .font(.dm(15))
        .foregroundStyle(color)
    }

    private func selection(_ value: CalendarDate) -> Binding<Date> {
        Binding(
            get: { PickerValues.date(value) },
            set: { if let day = PickerValues.calendarDate($0), day != value { pick(day) } })
    }

    private func pick(_ date: CalendarDate?) {
        keyDate.set(date)
        model.clearKeyMessage()
    }
}

/// MyNetDiary: only read, weekly.
struct MyNetDiaryPage: View {
    var body: some View {
        SettingsScaffold(title: SettingsPage.myNetDiary.title) {
            IntegrationsData { _, page in
                let diary = page.myNetDiary
                StatusText(status: diary.status)
                Text(IntegrationsText.myNetDiaryNote)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
                    .padding(.bottom, 8)
                if let action = diary.action {
                    Text(action)
                        .font(.dm(15))
                        .foregroundStyle(Theme.danger)
                        .padding(.bottom, 8)
                }
                StatusLines(lines: diary.lines)
                if let note = diary.note {
                    SettingsNote(text: note)
                }
            }
        }
    }
}
