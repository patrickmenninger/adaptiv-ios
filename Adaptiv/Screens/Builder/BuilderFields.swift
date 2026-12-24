import AdaptivKit
import SwiftUI

/// A caption over a field.
struct BuilderField<Content: View>: View {
    let label: String
    var error: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            content
            if let error {
                Text(error)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// The filled box of a builder's text field.
    func builderInput() -> some View {
        padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Theme.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

extension Binding where Value == String {
    /// Typing stops at `limit`, as a web input with `maxlength`.
    @MainActor func limited(to limit: Int) -> Binding<String> {
        Binding(
            get: { wrappedValue },
            set: { wrappedValue = PlanDetails.typed($0, over: wrappedValue, limit: limit) })
    }
}

/// Calendar dates and times of day have no timezone: the pickers read and write them in UTC.
enum PickerValues {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    static func date(_ day: CalendarDate) -> Date {
        let parts = DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)
        return calendar.date(from: parts) ?? Date()
    }

    static func calendarDate(_ date: Date) -> CalendarDate? {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
        return CalendarDate(year: year, month: month, day: day)
    }

    /// "HH:MM" on any day.
    static func time(_ text: String) -> Date {
        let time = InputTime(text)
        let parts = DateComponents(
            year: 2000, month: 1, day: 1, hour: time?.hour ?? 12, minute: time?.minute ?? 0)
        return calendar.date(from: parts) ?? Date()
    }

    static func timeText(_ date: Date) -> String {
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return InputTime(hour: parts.hour ?? 0, minute: parts.minute ?? 0)?.description ?? ""
    }
}
