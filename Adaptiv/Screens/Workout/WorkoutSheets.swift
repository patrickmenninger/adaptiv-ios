import AdaptivKit
import SwiftUI

private struct ReasonField: View {
    let label: String
    let limit: Int
    @Binding var text: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            TextField("", text: $text)
                .builderInput()
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier)
                .onChange(of: text) { _, value in
                    let limited = WorkoutWrites.limited(value, to: limit)
                    if limited != value { text = limited }
                }
        }
    }
}

/// Why a write of the menu did not go through.
private struct SheetFailure: View {
    let error: String?

    var body: some View {
        if let error {
            Text(error)
                .font(.dm(15))
                .foregroundStyle(Theme.danger)
                .accessibilityIdentifier(AccessibilityID.sheetError)
        }
    }
}

/// A new day and an optional reason.
struct RescheduleSheet: View {
    let isBusy: Bool
    let error: String?
    let submit: (CalendarDate, String?) -> Void

    @State private var day: Date
    @State private var reason = ""

    /// A calendar date has no timezone: the picker reads and writes it in UTC.
    private static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    init(date: CalendarDate, isBusy: Bool, error: String?, submit: @escaping (CalendarDate, String?) -> Void) {
        self.isBusy = isBusy
        self.error = error
        self.submit = submit
        let parts = DateComponents(year: date.year, month: date.month, day: date.day, hour: 12)
        _day = State(initialValue: Self.calendar.date(from: parts) ?? Date())
    }

    var body: some View {
        SheetPage(title: "Reschedule workout", closeIdentifier: AccessibilityID.sheetCancel, isLocked: isBusy) {
            VStack(alignment: .leading, spacing: 12) {
                DatePicker("New date", selection: $day, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .pickerCalendar()
                    .accessibilityIdentifier(AccessibilityID.rescheduleDate)
                ReasonField(
                    label: "Reason for change (your coach sees this)", limit: WorkoutWrites.rescheduleReasonLimit,
                    text: $reason, identifier: AccessibilityID.rescheduleReason)
                SheetFailure(error: error)
                Button(isBusy ? "Rescheduling…" : "Reschedule") {
                    let parts = Self.calendar.dateComponents([.year, .month, .day], from: day)
                    if let year = parts.year, let month = parts.month, let dayOfMonth = parts.day,
                        let date = CalendarDate(year: year, month: month, day: dayOfMonth)
                    {
                        submit(date, WorkoutWrites.rescheduleReason(reason))
                    }
                }
                .buttonStyle(.pill(.large))
                .disabled(isBusy)
                .accessibilityIdentifier(AccessibilityID.rescheduleSubmit)
            }
            .padding(.top, 14)
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isBusy)
    }
}

/// The card of the popup that skips a workout. The reason is required.
struct SkipCard: View {
    let isBusy: Bool
    let error: String?
    let submit: (String) -> Void

    @State var reason = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ReasonField(
                label: "Reason", limit: WorkoutWrites.skipReasonLimit, text: $reason,
                identifier: AccessibilityID.skipReason)
            SheetFailure(error: error)
            Button(isBusy ? "Skipping…" : "Skip workout") {
                if let reason = WorkoutWrites.skipReason(reason) { submit(reason) }
            }
            .buttonStyle(.pill(.large))
            .disabled(isBusy || WorkoutWrites.skipReason(reason) == nil)
            .locksPopup(isBusy)
            .accessibilityIdentifier(AccessibilityID.skipSubmit)
        }
    }
}

/// The card of the popup that deletes a workout: says what is lost first.
struct DeleteCard: View {
    let paragraphs: [String]
    let isBusy: Bool
    let error: String?
    let confirm: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ForEach(paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.dm(15))
                    .foregroundStyle(Theme.foreground)
            }
            SheetFailure(error: error)
            Button(role: .destructive, action: confirm) {
                Text(isBusy ? "Deleting…" : "Delete workout")
                    .font(.dm(17, .semibold))
                    .foregroundStyle(Theme.danger)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(Theme.soft, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .locksPopup(isBusy)
            .accessibilityIdentifier(AccessibilityID.deleteConfirm)
        }
    }
}
