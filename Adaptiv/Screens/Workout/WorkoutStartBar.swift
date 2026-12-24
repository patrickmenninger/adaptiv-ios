import SwiftUI

/// The cardio plan's pinned actions: "Edit" and the one "Start workout" button.
struct WorkoutStartBar: View {
    let isBusy: Bool
    let isStarting: Bool
    let error: String?
    let edit: () -> Void
    let start: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(spacing: 6) {
            if let error {
                Text(error)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.danger)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier(AccessibilityID.workoutError)
            }
            buttons
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Theme.bg)
        // Pinned above the content, so it must not fill the screen at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var buttons: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            Button(action: edit) {
                Text("Edit")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.foreground)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : nil, minHeight: 52)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.workoutEdit)

            Button(action: start) {
                HStack(spacing: 8) {
                    Image(systemName: "play.fill")
                        .accessibilityHidden(true)
                    Text(isStarting ? "Starting…" : "Start workout")
                }
                .fontWeight(.semibold)
                .foregroundStyle(Theme.onPrimary)
                .padding(.horizontal, 12)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Theme.primary, in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
            .opacity(isBusy ? 0.5 : 1)
            .accessibilityIdentifier(AccessibilityID.workoutStart)
        }
    }
}
