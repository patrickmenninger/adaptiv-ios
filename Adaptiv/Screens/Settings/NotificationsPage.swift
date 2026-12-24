import AdaptivKit
import SwiftUI
import UIKit

/// The notifications of this iPhone: whether iOS lets the rest timer's through, and the weekly weigh-in.
struct NotificationsPage: View {
    @Environment(SessionModel.self) private var session
    @Environment(\.openURL) private var openURL
    @State private var model = WeighInReminderModel()

    var body: some View {
        SettingsScaffold(title: SettingsPage.notifications.title) {
            if let status = model.status {
                content(status)
            } else {
                LoadingCards(count: 2)
            }
        }
        .task { await refresh() }
        .onReturnToForeground { Task { await refresh() } }
    }

    @ViewBuilder private func content(_ status: WeighInKeeper.Status) -> some View {
        SettingsLine(title: RestTimerRow.title, subtitle: RestTimerRow.subtitle, height: 72) {
            SettingsValue(
                text: RestTimerRow.state(status.permission),
                color: status.isBlocked ? Theme.danger : Theme.muted, opens: false)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(AccessibilityID.restTimerRow)
        SettingsLine(title: "Weekly weigh-in", subtitle: "A reminder to step on the scale", height: 72) {
            Toggle(
                WeighInReminder.toggleTitle,
                isOn: Binding(get: { status.isOn }, set: { set($0 ? .standard : nil) })
            )
            .labelsHidden()
            .tint(Theme.primary)
            .accessibilityHint(WeighInReminder.help)
            .accessibilityIdentifier(AccessibilityID.weighInToggle)
        }
        if status.isOn, let reminder = status.chosen {
            day(reminder)
            time(reminder)
        }
        SettingsNote(text: WeighInReminder.help)
        if status.isBlocked {
            NoticeView(tone: .warning, text: RestTimerRow.blockedText)
                .padding(.top, 14)
                .accessibilityIdentifier(AccessibilityID.weighInBlocked)
            SettingsLink(title: WeighInReminder.openSettingsTitle) {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .accessibilityIdentifier(AccessibilityID.weighInOpenSettings)
        }
        if let problem = status.problem {
            NoticeView(tone: .error, text: problem)
                .padding(.top, 14)
                .accessibilityIdentifier(AccessibilityID.weighInError)
        }
    }

    private func day(_ reminder: WeighInReminder) -> some View {
        SettingsLine(title: "Day") {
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
        SettingsLine(title: "Time") {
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
            .labelsHidden()
            .pickerCalendar()
            .accessibilityIdentifier(AccessibilityID.weighInTime)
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
