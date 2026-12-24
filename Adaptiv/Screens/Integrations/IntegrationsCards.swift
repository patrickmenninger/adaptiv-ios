import AdaptivKit
import SwiftUI

private func color(_ tone: IntegrationsPage.Tone) -> Color {
    switch tone {
    case .good: Theme.good
    case .bad: Theme.danger
    case .neutral: Theme.muted
    }
}

/// A card's name with its status chip, one under the other at large text.
private struct CardHeading: View {
    let title: String
    let status: IntegrationsPage.Status
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            Text(title)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            ChipView(status.text, color: color(status.tone))
        }
    }
}

private struct StatusLines: View {
    let lines: [IntegrationsPage.Line]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(lines) { line in
                if line.id != lines.first?.id { RowDivider() }
                row(line)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
            }
        }
        .font(.app(.subheadline))
    }

    @ViewBuilder private func row(_ line: IntegrationsPage.Line) -> some View {
        let label = Text(line.label).foregroundStyle(Theme.muted)
        let value = Text(line.value).foregroundStyle(line.isDanger ? Theme.danger : Theme.foreground)
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 2) {
                label
                value
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            HStack(alignment: .top, spacing: 16) {
                label
                Spacer(minLength: 0)
                value.multilineTextAlignment(.trailing)
            }
        }
    }
}

/// What a write said, under its button.
private struct WriteMessage: View {
    let message: IntegrationsMessage
    let identifier: String

    var body: some View {
        Text(message.text)
            .font(.app(.subheadline))
            .foregroundStyle(message.isError ? Theme.danger : Theme.structureText)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityIdentifier(identifier)
    }
}

struct GarminCard: View {
    let garmin: IntegrationsPage.Garmin
    let today: CalendarDate
    let model: GarminModel
    @Binding var keyDate: KeyDateDraft
    let sync: (_ retry: Bool) -> Void
    let save: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeading(title: IntegrationsText.garminTitle, status: garmin.status)
            if let action = garmin.action {
                Text(action)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.foreground)
            }
            StatusLines(lines: garmin.lines)
            if garmin.canSync {
                if let note = garmin.keyNote {
                    Text(note.text)
                        .font(.app(.subheadline, note.isDanger ? .medium : .regular))
                        .foregroundStyle(note.isDanger ? Theme.danger : Theme.muted)
                }
                keyForm
                syncButton
            }
            if let reason = garmin.blockedReason {
                Text(reason)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var keyForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(IntegrationsText.keyLabel)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            if let value = keyDate.value {
                HStack {
                    DatePicker(
                        IntegrationsText.keyLabel, selection: selection(value),
                        in: PickerValues.date(keyDate.earliest(today: today))...,
                        displayedComponents: .date
                    )
                    .labelsHidden()
                    .pickerCalendar()
                    .accessibilityIdentifier(AccessibilityID.integrationsKeyDate)
                    Spacer()
                    Button(IntegrationsText.keyClear) { pick(nil) }
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.structureText)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier(AccessibilityID.integrationsKeyClear)
                }
            } else {
                HStack {
                    Text(IntegrationsText.keyNotSet)
                        .font(.app(.subheadline))
                        .foregroundStyle(Theme.muted)
                    Spacer()
                    Button(IntegrationsText.keySet) { pick(today) }
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.structureText)
                        .frame(minWidth: 44, minHeight: 44)
                        .accessibilityIdentifier(AccessibilityID.integrationsKeySet)
                }
            }
            Text(IntegrationsText.keyHelp)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
            Button(action: save) {
                Text(model.isSavingKey ? IntegrationsText.saving : IntegrationsText.save)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(QuietButtonStyle())
            .disabled(model.isBusy)
            .accessibilityIdentifier(AccessibilityID.integrationsKeySave)
            if let message = model.keyMessage {
                WriteMessage(message: message, identifier: AccessibilityID.integrationsKeyMessage)
            }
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
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(AccentButtonStyle())
            .disabled(model.isBusy)
            .accessibilityIdentifier(AccessibilityID.integrationsSync)
            if let message = model.syncMessage {
                WriteMessage(message: message, identifier: AccessibilityID.integrationsSyncMessage)
            }
        }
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

struct MyNetDiaryCard: View {
    let diary: IntegrationsPage.MyNetDiary

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeading(title: IntegrationsText.myNetDiaryTitle, status: diary.status)
            Text(IntegrationsText.myNetDiaryNote)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            if let action = diary.action {
                Text(action)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
            }
            StatusLines(lines: diary.lines)
            if let note = diary.note {
                Text(note)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

private struct IntegrationsHeading: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.app(.headline))
            .foregroundStyle(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
    }
}

struct SyncRunsSection: View {
    let runs: [IntegrationsPage.Run]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IntegrationsHeading(text: IntegrationsText.recentSyncs)
            if runs.isEmpty {
                Text(IntegrationsText.noSyncs)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .card()
            } else {
                VStack(spacing: 0) {
                    ForEach(runs) { run in
                        if run.id != runs.first?.id { RowDivider() }
                        row(run)
                    }
                }
                .padding(.horizontal, 16)
                .card()
            }
        }
    }

    private func row(_ run: IntegrationsPage.Run) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                ChipView(run.status, color: color(run.tone))
                Text(run.kind)
                    .foregroundStyle(Theme.muted)
            }
            Text(run.time)
                .foregroundStyle(Theme.muted)
            Text(run.counts)
                .foregroundStyle(Theme.foreground)
            if let error = run.error {
                Text(error)
                    .foregroundStyle(Theme.danger)
            }
        }
        .font(.app(.subheadline))
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }
}

struct MetricsSection: View {
    let title: String
    let items: [String]
    let isMuted: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            IntegrationsHeading(text: title)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("•").accessibilityHidden(true)
                        Text(item)
                    }
                }
            }
            .font(.app(.subheadline))
            .foregroundStyle(isMuted ? Theme.muted : Theme.foreground)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
    }
}
