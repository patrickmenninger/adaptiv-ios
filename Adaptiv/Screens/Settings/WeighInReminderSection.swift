import AdaptivKit
import SwiftUI
import UIKit

/// The weekly weigh-in reminder of this iPhone, in the place of the web app's rest notifications.
struct WeighInReminderSection: View {
    @Environment(SessionModel.self) private var session
    @Environment(\.openURL) private var openURL
    // Not private, or the memberwise initializer would be.
    @State var model = WeighInReminderModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(WeighInReminder.heading)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 8) {
                toggle
                Text(WeighInReminder.help)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                if let status = model.status {
                    if status.isOn, let reminder = status.chosen {
                        day(reminder)
                        time(reminder)
                    }
                    if status.isBlocked {
                        blocked
                    }
                    if let problem = status.problem {
                        NoticeView(tone: .error, text: problem)
                            .accessibilityIdentifier(AccessibilityID.weighInError)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        }
        .task { await refresh() }
        .onReturnToForeground { Task { await refresh() } }
    }

    private var toggle: some View {
        HStack(spacing: 12) {
            Text(WeighInReminder.toggleTitle)
                .font(.app(.body, .medium))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            Toggle(
                WeighInReminder.toggleTitle,
                isOn: Binding(
                    get: { model.status?.isOn ?? false },
                    set: { set($0 ? .standard : nil) })
            )
            .labelsHidden()
            .tint(Theme.structure)
            .disabled(model.status == nil)
            .accessibilityHint(WeighInReminder.help)
            .accessibilityIdentifier(AccessibilityID.weighInToggle)
        }
        .frame(minHeight: 44)
    }

    private func day(_ reminder: WeighInReminder) -> some View {
        HStack {
            Text("Day")
                .foregroundStyle(Theme.foreground)
                .accessibilityHidden(true)
            Spacer()
            Picker(
                "Day",
                selection: Binding(
                    get: { reminder.weekday },
                    set: { set(WeighInReminder(weekday: $0, hour: reminder.hour, minute: reminder.minute)) })
            ) {
                ForEach(1...7, id: \.self) { weekday in
                    Text(WeighInReminder.name(ofWeekday: weekday)).tag(weekday)
                }
            }
            .pickerStyle(.menu)
            .labelsHidden()
            .frame(minHeight: 44)
            .accessibilityIdentifier(AccessibilityID.weighInDay)
        }
    }

    private func time(_ reminder: WeighInReminder) -> some View {
        DatePicker(
            "Time",
            selection: Binding(
                get: { PickerValues.time(String(format: "%02d:%02d", reminder.hour, reminder.minute)) },
                set: { date in
                    let parts = PickerValues.calendar.dateComponents([.hour, .minute], from: date)
                    guard let hour = parts.hour, let minute = parts.minute else { return }
                    set(WeighInReminder(weekday: reminder.weekday, hour: hour, minute: minute))
                }),
            displayedComponents: .hourAndMinute
        )
        .pickerCalendar()
        .foregroundStyle(Theme.foreground)
        .frame(minHeight: 44)
        .accessibilityIdentifier(AccessibilityID.weighInTime)
    }

    private var blocked: some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: WeighInReminder.blockedText)
                .accessibilityIdentifier(AccessibilityID.weighInBlocked)
            Button(WeighInReminder.openSettingsTitle) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .font(.app(.subheadline, .medium))
            .foregroundStyle(Theme.structureText)
            .frame(minHeight: 44)
            .accessibilityIdentifier(AccessibilityID.weighInOpenSettings)
        }
    }

    private func set(_ reminder: WeighInReminder?) {
        guard let keeper = session.dependencies?.weighIn else { return }
        Task { await model.set(reminder, keeper: keeper) }
    }

    private func refresh() async {
        guard let keeper = session.dependencies?.weighIn else { return }
        await model.refresh(keeper)
    }
}
