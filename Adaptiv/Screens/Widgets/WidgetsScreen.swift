import AdaptivKit
import SwiftUI

/// The web app's Widgets page, for the native widget: a preview and how to add it.
struct WidgetsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(CoachModel.self) private var coach
    @Environment(WidgetModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("Your week on your iPhone Home Screen.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                content
                steps
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle("Widgets")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var content: some View {
        if model.storeProblem == .noSharing {
            NoticeView(
                tone: .warning,
                text: "This install of Adaptiv can't share data with the widget, so the widget can't show your week.")
        }
        if let snapshot = model.snapshot {
            if let error = model.error {
                problem("Showing your last numbers. \(error.message)", retry: error.isRetryable)
            }
            if model.storeProblem == .notSaved {
                problem("Your week could not be saved for the widget.", retry: true)
            }
            preview(snapshot)
        } else if let error = model.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 2)
        }
    }

    private func preview(_ snapshot: WidgetSnapshot) -> some View {
        let now = session.dependencies?.widgetNow() ?? Date()
        return WeekWidgetView(state: .at(snapshot, now: now))
            // The medium widget's size on most iPhones.
            .aspectRatio(338.0 / 158.0, contentMode: .fit)
            .background(WeekWidgetView.background)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .frame(maxWidth: 364)
            .frame(maxWidth: .infinity)
            .accessibilityIdentifier(AccessibilityID.widgetPreview)
    }

    private func problem(_ text: String, retry canRetry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: text)
            if canRetry {
                Button("Try again", action: retry)
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Add it to your Home Screen")
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Group {
                Text("1. Touch and hold an empty part of the Home Screen.")
                Text("2. Tap Edit, then Add Widget.")
                Text("3. Search for Adaptiv and add the medium This Week widget.")
            }
            .font(.app(.subheadline))
            .foregroundStyle(Theme.foreground)
            Text("The widget updates when you open the app.")
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
                .accessibilityIdentifier(AccessibilityID.widgetSteps)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func refresh() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        // Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
        await Task {
            await model.refresh(userId: userId, dependencies: dependencies, coach: coach, revision: changes.revision)
        }.value
    }

    private func retry() {
        Task { await refresh() }
    }
}
