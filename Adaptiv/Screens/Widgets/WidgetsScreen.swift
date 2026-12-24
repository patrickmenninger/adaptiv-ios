import AdaptivKit
import SwiftUI

/// The web app's Widgets page, for the native widget: a preview and how to add it.
struct WidgetsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(CoachModel.self) private var coach
    @Environment(WidgetModel.self) private var model

    var body: some View {
        SettingsScaffold(title: "Widgets") {
            Text("For your Home Screen and Lock Screen")
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .padding(.bottom, 16)
            content
            steps
        }
        .refreshable { await refresh() }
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
        let today = DateText.today(in: snapshot.timezone, now: now)
        return VStack(alignment: .leading, spacing: 14) {
            wide { WeekWidgetView(state: .at(snapshot, now: now)) }
                .accessibilityIdentifier(AccessibilityID.widgetPreview)
            HStack(spacing: 14) {
                small { DaysToGoView(goal: snapshot.extras?.goal, today: today, isWide: false) }
                small { ConsistencyWidgetView(training: snapshot.extras?.training, today: today, style: .row) }
            }
            wide { ConsistencyWidgetView(training: snapshot.extras?.training, today: today, style: .wide) }
            wide { DaysToGoView(goal: snapshot.extras?.goal, today: today, isWide: true) }
        }
        .frame(maxWidth: 364)
        .frame(maxWidth: .infinity)
    }

    // The sizes on most iPhones.
    private func wide<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        frame(content(), ratio: 338.0 / 158.0)
    }

    private func small<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        frame(content(), ratio: 1)
    }

    private func frame<Content: View>(_ content: Content, ratio: CGFloat) -> some View {
        content
            .aspectRatio(ratio, contentMode: .fit)
            .background(WidgetColor.background)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Theme.line, lineWidth: 1) }
    }

    private func problem(_ text: String, retry canRetry: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: text)
            if canRetry {
                SettingsLink(title: "Try again", action: retry)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: "Add it to your Home Screen")
                .padding(.top, 30)
            step("1. Touch and hold an empty part of the Home Screen.")
            step("2. Tap Edit, then Add Widget.")
            step("3. Search for Adaptiv and choose one.")
            step("For the Lock Screen: touch and hold it, tap Customize, then add the next workout, sleep score or HRV.")
            SettingsNote(text: "The widget updates when you open the app.")
                .accessibilityIdentifier(AccessibilityID.widgetSteps)
        }
    }

    private func step(_ text: String) -> some View {
        Text(text)
            .font(.dm(16))
            .foregroundStyle(Theme.foreground)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 12)
            .overlay(alignment: .bottom) { Hairline() }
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
