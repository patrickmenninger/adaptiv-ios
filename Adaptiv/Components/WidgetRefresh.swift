import SwiftUI

/// Keeps the widget's numbers up to date while someone is signed in: at launch, after a write and on
/// return to the foreground.
private struct WidgetRefresh: ViewModifier {
    let changes: DataChanges
    let coach: CoachModel
    @Environment(SessionModel.self) private var session
    @State private var model = WidgetModel()

    func body(content: Content) -> some View {
        content
            .environment(model)
            // The week's first day is the profile's, so date pickers need no request of their own.
            .environment(\.profileWeekStart, model.snapshot?.profileWeekStart)
            .task(id: loadKey) { await refresh() }
            .onReturnToForeground { Task { await refresh() } }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func refresh() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.refresh(userId: userId, dependencies: dependencies, coach: coach, revision: changes.revision)
    }
}

extension View {
    func refreshesWidget(changes: DataChanges, coach: CoachModel) -> some View {
        modifier(WidgetRefresh(changes: changes, coach: coach))
    }
}
