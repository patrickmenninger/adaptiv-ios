import AdaptivKit
import SwiftUI

/// The web app's Recovery page: last night, today's values and trends over 7, 30 or 90 days.
struct RecoveryScreen: View {
    private struct Key: Hashable {
        let userId: String
        let revision: Int
        let range: RecoveryRange
    }

    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(AppNavigator.self) private var navigator
    @State private var model = RecoveryModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(RecoveryPage.title)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        let shown = model.state.content
        let page = shown.map { RecoveryPage($0.value) }
        header(subtitle: page?.subtitle ?? RecoveryPage.noNight)
        if let shown, let page {
            if let error = model.state.error {
                savedNotice(error)
            }
            answer(page, days: shown.value.range)
        } else if let error = model.state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    private func header(subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Picker("Range", selection: Binding(get: { model.state.range }, set: { model.select($0) })) {
                ForEach(RecoveryRange.allCases, id: \.self) { range in
                    Text(RecoveryText.rangeLabel(range))
                        .accessibilityLabel("\(range.rawValue) days")
                        .tag(range)
                }
            }
            .pickerStyle(.segmented)
            Text(subtitle)
                .font(.app(.footnote, .semibold))
                .foregroundStyle(Theme.muted)
        }
    }

    @ViewBuilder private func answer(_ page: RecoveryPage, days: Int) -> some View {
        // The previous range's numbers, with their own dates, until the chosen one answers.
        let isPrevious = days != model.state.range.rawValue
        if isPrevious {
            Text("Still showing \(days) days while \(model.state.range.rawValue) days load.")
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
        }
        if page.isEmpty {
            EmptyCard(title: RecoveryPage.emptyTitle, hint: RecoveryPage.emptyHint)
            Button("Go to Integrations") { navigator.open(.integrations) }
                .buttonStyle(AccentButtonStyle())
                .frame(maxWidth: .infinity)
        } else {
            RecoveryContent(page: page, load: model.trainingLoad(days: days))
                .opacity(isPrevious ? 0.5 : 1)
                // A new range starts without a picked day.
                .id(days)
        }
    }

    private func savedNotice(_ error: UserFacingError) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: "Showing saved data. \(error.message)")
            if error.isRetryable {
                Button("Try again", action: retry)
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
    }

    private var loadKey: Key? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return Key(userId: userId, revision: changes.revision, range: model.state.range)
    }

    private func load(force: Bool = false) async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, dependencies: dependencies, force: force)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load(force: true) }.value
    }

    private func retry() {
        Task { await refresh() }
    }
}
