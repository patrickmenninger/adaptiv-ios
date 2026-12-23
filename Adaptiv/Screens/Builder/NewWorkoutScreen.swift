import AdaptivKit
import SwiftUI

/// The web app's "New workout" page: which type to plan.
struct NewWorkoutScreen: View {
    /// The day it is meant for; nil is today.
    let date: CalendarDate?

    @Environment(AppNavigator.self) var navigator
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 3
        let types = PlanType.allCases
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Plan a workout on your calendar.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.muted)
                Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                    ForEach(Array(stride(from: 0, to: types.count, by: columns)), id: \.self) { start in
                        GridRow {
                            ForEach(types[start..<min(start + columns, types.count)], id: \.self) { type in
                                tile(type)
                            }
                        }
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .screenBackground()
        .navigationTitle("New workout")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tile(_ type: PlanType) -> some View {
        Button {
            navigator.open(.newWorkoutType(type, date))
        } label: {
            VStack(spacing: 8) {
                Image(systemName: WorkoutStyle.symbol(type.rawValue))
                    .font(.title)
                    .foregroundStyle(WorkoutStyle.color(type.rawValue))
                    .accessibilityHidden(true)
                Text(type.label)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.foreground)
            }
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 96)
            .card()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(AccessibilityID.newWorkoutType(type.rawValue))
    }
}
