import AdaptivKit
import SwiftUI

/// The web app's dock: the workout in progress, above the tab bar. A tap opens it.
private struct ActiveWorkoutBar: View {
    let session: ActiveSessionViewData.Session
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            bar(time: session.dockTime(now: context.date))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private func bar(time: String) -> some View {
        let title = session.displayTitle
        let type = session.workoutType
        let color = WorkoutStyle.color(type)
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        return Button {
            navigator.open(.session(session.id))
        } label: {
            HStack(spacing: 12) {
                Image(systemName: WorkoutStyle.symbol(type))
                    .font(.title3)
                    .foregroundStyle(color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.foreground)
                    Text(time)
                        .font(.footnote.weight(.medium).monospacedDigit())
                        .foregroundStyle(color)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(color)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(minHeight: 56)
            .background(color.opacity(0.18), in: shape)
            .background(Theme.bg, in: shape)
            .overlay(shape.strokeBorder(color.opacity(0.4), lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // The bar must stay a bar at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Workout in progress: \(title), \(time)")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(AccessibilityID.activeWorkoutBar)
    }
}

private struct ActiveWorkoutBarModifier: ViewModifier {
    let hiddenId: UUID?
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var model

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if let session = model.value?.session, session.id != hiddenId {
                ActiveWorkoutBar(session: session)
            }
        }
    }
}

extension View {
    /// Keeps the workout in progress above the tab bar. For the screens of the signed-in tabs.
    /// - Parameter hiding: A session whose own screen this is.
    func activeWorkoutBar(hiding: UUID? = nil) -> some View {
        modifier(ActiveWorkoutBarModifier(hiddenId: hiding))
    }
}
