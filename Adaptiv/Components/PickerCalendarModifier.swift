import AdaptivKit
import SwiftUI

extension EnvironmentValues {
    /// The profile's week start; nil while none is known.
    @Entry var profileWeekStart: WeekStart? = nil
}

/// The environment of a date picker: UTC, as `PickerValues` converts, with the profile's week start.
private struct PickerCalendarEnvironment: ViewModifier {
    @Environment(\.profileWeekStart) private var weekStart

    func body(content: Content) -> some View {
        content
            .environment(
                \.calendar,
                PickerCalendar.make(weekStart: weekStart, deviceFirstWeekday: Calendar.current.firstWeekday)
            )
            .environment(\.timeZone, .gmt)
    }
}

extension View {
    func pickerCalendar() -> some View {
        modifier(PickerCalendarEnvironment())
    }
}
