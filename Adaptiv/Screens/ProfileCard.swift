import AdaptivKit
import Observation
import SwiftUI
import os

/// The settings behind the profile card.
@MainActor
@Observable
final class ProfileModel {
    private(set) var state = ViewState<SettingsViewData>()
    private var userId: String?
    /// The revision the content was last fetched at.
    @ObservationIgnored private var fetchedRevision = 0

    func load(userId: String, dependencies: AppDependencies, revision: Int, force: Bool = false) async {
        if userId != self.userId {
            state.reset()
            self.userId = userId
            fetchedRevision = 0
        }
        let changed = revision != fetchedRevision
        let loader = ViewLoader<SettingsViewData>(api: dependencies.api, cache: dependencies.cache)
        await loader.load(
            userId: userId,
            force: force || changed,
            onCacheFailure: { error in
                Logger(subsystem: "Adaptiv", category: "cache")
                    .error("Saving a view failed: \(String(describing: type(of: error)), privacy: .public)")
            },
            apply: { event in
                switch event {
                case .fetched, .failed: self.fetchedRevision = revision
                default: break
                }
                self.state.apply(event)
            })
    }
}

/// Who is signed in, with the units and timezone the app shows things in.
struct ProfileCard: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = ProfileModel()

    var body: some View {
        // A real container, not a `Group`: the load task must not restart when the card's content changes.
        VStack(spacing: 0) {
            if case .signedIn(let userId, let email) = session.state {
                VStack(spacing: 0) {
                    content(email: email)
                }
                .task(id: LoadKey(userId: userId, revision: changes.revision)) { await load(userId: userId) }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.profileCard)
    }

    @ViewBuilder private func content(email: String) -> some View {
        if let content = model.state.content {
            VStack(alignment: .leading, spacing: 12) {
                summary(ProfileSummary(profile: content.value.profile, email: email))
                if let error = model.state.error {
                    NoticeView(tone: .warning, text: "Showing saved details. \(error.message)")
                    if error.isRetryable {
                        Button("Try again") { retry() }
                            .font(.app(.subheadline, .medium))
                            .foregroundStyle(Theme.structureText)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier(AccessibilityID.errorRetry)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .card()
        } else if let error = model.state.error {
            ErrorView(
                title: error.title,
                message: error.message,
                retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 1)
        }
    }

    private func summary(_ summary: ProfileSummary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(summary.name)
                .font(.app(.headline))
                .foregroundStyle(Theme.foreground)
            if let email = summary.email {
                Text(email)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.muted)
            }
            Text(summary.unitsAndTimezone)
                .font(.app(.footnote))
                .foregroundStyle(Theme.muted)
                .padding(.top, 6)
                .accessibilityLabel("Units and timezone: \(summary.unitsAndTimezone)")
        }
        .accessibilityElement(children: .combine)
    }

    private func load(userId: String, force: Bool = false) async {
        guard let dependencies = session.dependencies else { return }
        await model.load(userId: userId, dependencies: dependencies, revision: changes.revision, force: force)
    }

    private func retry() {
        guard case .signedIn(let userId, _) = session.state else { return }
        Task { await load(userId: userId, force: true) }
    }
}
