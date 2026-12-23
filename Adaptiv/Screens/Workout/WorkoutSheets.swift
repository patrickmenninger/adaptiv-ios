import AdaptivKit
import SwiftUI

/// The frame of the menu's popups: a title, Cancel, and no way out while a write is running.
private struct WorkoutSheet<Content: View>: View {
    let title: String
    let isBusy: Bool
    let error: String?
    @ViewBuilder let content: Content
    @Environment(\.dismiss) var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    content
                    if let error {
                        Text(error)
                            .font(.subheadline)
                            .foregroundStyle(Theme.danger)
                            .accessibilityIdentifier(AccessibilityID.sheetError)
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(Theme.sheet.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isBusy)
                        .accessibilityIdentifier(AccessibilityID.sheetCancel)
                }
            }
        }
        .tint(Theme.structureText)
        .interactiveDismissDisabled(isBusy)
    }
}

private struct SubmitLabel: View {
    let text: String

    var body: some View {
        Text(text)
            .fontWeight(.semibold)
            .multilineTextAlignment(.center)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 44)
            .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
            .contentShape(Capsule())
    }
}

private struct ReasonField: View {
    let label: String
    let limit: Int
    @Binding var text: String
    let identifier: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.foreground)
            TextField("", text: $text)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel(label)
                .accessibilityIdentifier(identifier)
                .onChange(of: text) { _, value in
                    let limited = WorkoutWrites.limited(value, to: limit)
                    if limited != value { text = limited }
                }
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
        WorkoutSheet(title: "Reschedule workout", isBusy: isBusy, error: error) {
            Text("New date")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Theme.foreground)
            DatePicker("New date", selection: $day, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .environment(\.calendar, Self.calendar)
                .environment(\.timeZone, .gmt)
                .accessibilityIdentifier(AccessibilityID.rescheduleDate)
            ReasonField(
                label: "Reason for change (your coach sees this)", limit: WorkoutWrites.rescheduleReasonLimit,
                text: $reason, identifier: AccessibilityID.rescheduleReason)
            Button {
                let parts = Self.calendar.dateComponents([.year, .month, .day], from: day)
                if let year = parts.year, let month = parts.month, let dayOfMonth = parts.day,
                    let date = CalendarDate(year: year, month: month, day: dayOfMonth)
                {
                    submit(date, WorkoutWrites.rescheduleReason(reason))
                }
            } label: {
                SubmitLabel(text: isBusy ? "Rescheduling…" : "Reschedule")
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.rescheduleSubmit)
        }
    }
}

/// The reason is required.
struct SkipSheet: View {
    let isBusy: Bool
    let error: String?
    let submit: (String) -> Void

    @State var reason = ""

    var body: some View {
        WorkoutSheet(title: "Skip workout", isBusy: isBusy, error: error) {
            ReasonField(
                label: "Reason", limit: WorkoutWrites.skipReasonLimit, text: $reason,
                identifier: AccessibilityID.skipReason)
            Button {
                if let reason = WorkoutWrites.skipReason(reason) { submit(reason) }
            } label: {
                SubmitLabel(text: isBusy ? "Skipping…" : "Skip workout")
            }
            .buttonStyle(.plain)
            .disabled(isBusy || WorkoutWrites.skipReason(reason) == nil)
            .opacity(WorkoutWrites.skipReason(reason) == nil ? 0.5 : 1)
            .accessibilityIdentifier(AccessibilityID.skipSubmit)
        }
    }
}

/// Says what is lost before deleting.
struct DeleteSheet: View {
    let paragraphs: [String]
    let isBusy: Bool
    let error: String?
    let confirm: () -> Void

    var body: some View {
        WorkoutSheet(title: "Delete this workout?", isBusy: isBusy, error: error) {
            ForEach(paragraphs, id: \.self) { paragraph in
                Text(paragraph)
                    .font(.subheadline)
                    .foregroundStyle(Theme.foreground)
            }
            Button(role: .destructive, action: confirm) {
                SubmitLabel(text: isBusy ? "Deleting…" : "Delete workout")
                    .foregroundStyle(Theme.danger)
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .accessibilityIdentifier(AccessibilityID.deleteConfirm)
        }
    }
}
