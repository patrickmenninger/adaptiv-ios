import AdaptivKit
import SwiftUI

/// The web app's dock: the workout in progress, above the tab bar. A tap opens it.
private struct ActiveWorkoutBar: View {
    let session: ActiveSessionViewData.Session
    @Environment(AppNavigator.self) private var navigator

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            bar(time: time(at: context.date))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var title: String {
        session.title ?? "Unplanned \(session.kind.rawValue) workout"
    }

    private var type: String {
        session.sport?.rawValue ?? session.kind.rawValue
    }

    private func time(at date: Date) -> String {
        let events = session.events.map { SessionClockEvent(event: $0.event.rawValue, at: $0.at.date) }
        return SessionClock.dockTime(status: session.status.rawValue, events: events, now: date)
    }

    private func bar(time: String) -> some View {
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
    @Environment(RemoteViewModel<ActiveSessionViewData>.self) private var model

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom, spacing: 0) {
            if let session = model.value?.session {
                ActiveWorkoutBar(session: session)
            }
        }
    }
}

extension View {
    /// Keeps the workout in progress above the tab bar. For the screens of the signed-in tabs.
    func activeWorkoutBar() -> some View {
        modifier(ActiveWorkoutBarModifier())
    }
}
