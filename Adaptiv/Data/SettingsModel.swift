import AdaptivKit
import Foundation
import Observation
import os

extension AppDependencies {
    /// After the settings changed, every saved copy shows old units, weeks or days. The settings copy
    /// is removed, so that it is never shown; the others are fetched again before they count as fresh.
    func outdateProfileViews(userId: String) async {
        guard let ticket = await cache.ticket(for: userId) else { return }
        await attempt { try await cache.remove(SettingsViewData.self, ticket: ticket) }
        await attempt { try await cache.markOutdated(HomeViewData.self, ticket: ticket) }
        await attempt { try await cache.markOutdated(RecoveryViewData.self, ticket: ticket) }
        await attempt { try await cache.markOutdated(GoalsViewData.self, ticket: ticket) }
        await attempt { try await cache.markOutdated(CoachViewData.self, ticket: ticket) }
    }

    /// One view's failure must not keep the others from being marked.
    private func attempt(_ work: () async throws -> Void) async {
        do {
            try await work()
        } catch {
            Logger(subsystem: "Adaptiv", category: "cache")
                .error("Marking a view failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}

/// The settings screen: the view, the form over it and its save. A save is never sent twice: after a
/// lost answer the settings are read again, and `Profile.shows` decides.
@MainActor
@Observable
final class SettingsModel {
    struct Failure: Equatable {
        var message: String
        var details: [String] = []
        /// The settings changed on the server, so the latest can be loaded instead.
        var canReload = false
    }

    private(set) var state = ViewState<SettingsViewData>()
    /// Nil until the settings are first known.
    private(set) var draft: SettingsDraft?
    private(set) var problems = SettingsProblems()
    /// The line over the Save button: saved, or that fields need fixing.
    private(set) var status: String?
    private(set) var isStatusError = false
    private(set) var failure: Failure?
    private(set) var isSaving = false
    private(set) var isReloading = false
    @ObservationIgnored private var userId: String?
    /// The revision the content was last fetched at.
    @ObservationIgnored private var fetchedRevision = 0
    /// Only the newest load may change the state.
    @ObservationIgnored private var latest = 0

    var isBusy: Bool { isSaving || isReloading }
    var isDirty: Bool { draft?.isDirty ?? false }

    /// A change made in the form.
    func edit<Value: Equatable>(_ field: WritableKeyPath<SettingsFields, Value>, _ value: Value) {
        guard var draft, draft.fields[keyPath: field] != value else { return }
        let old = draft.fields
        draft.fields[keyPath: field] = value
        self.draft = draft
        problems.clear(from: old, to: draft.fields)
        status = nil
    }

    /// Reads the settings. Typed text is never replaced (`SettingsDraft.receive`).
    func load(userId: String, dependencies: AppDependencies, revision: Int, force: Bool = false) async {
        if userId != self.userId {
            state.reset()
            draft = nil
            clearMessages()
            self.userId = userId
            fetchedRevision = 0
        }
        latest += 1
        let request = latest
        let changed = revision != fetchedRevision
        await loader(dependencies).load(
            userId: userId,
            force: force || changed,
            onCacheFailure: Self.logCacheFailure,
            apply: { event in
                guard request == self.latest else { return }
                switch event {
                case .cached(let cached): self.receive(cached.value.profile)
                case .fetched(let value, _):
                    self.fetchedRevision = revision
                    self.receive(value.profile)
                case .failed: self.fetchedRevision = revision
                case .fetching, .cancelled: break
                }
                self.state.apply(event)
            })
    }

    /// The user's "Reload": the newest settings replace the form.
    func reload(userId: String, dependencies: AppDependencies) async {
        guard !isBusy else { return }
        isReloading = true
        defer { isReloading = false }
        latest += 1
        let request = latest
        await loader(dependencies).load(
            userId: userId,
            force: true,
            onCacheFailure: Self.logCacheFailure,
            apply: { event in
                guard request == self.latest else { return }
                switch event {
                case .cached: return
                case .fetched(let value, _):
                    self.draft = SettingsDraft(value.profile)
                    self.clearMessages()
                case .failed(let error):
                    self.failure = Failure(message: error.message, canReload: true)
                case .fetching, .cancelled: break
                }
                self.state.apply(event)
            })
    }

    func save(userId: String, dependencies: AppDependencies, changes: DataChanges) async {
        guard !isBusy, var draft else { return }
        clearMessages()
        problems = draft.problems()
        guard let body = draft.body() else {
            status = SettingsText.fixFields
            isStatusError = true
            return
        }
        isSaving = true
        defer { isSaving = false }
        let api = dependencies.api

        do throws(WriteFailure) {
            let saved = try await api.updateSettings(body)
            draft.saved(body, updatedAt: saved.updatedAt)
            self.draft = draft
            status = SettingsText.saved
            await dependencies.outdateProfileViews(userId: userId)
            changes.changed()
        } catch {
            if case .uncertain = error {
                await readBack(after: body, api: api)
            } else {
                show(error)
            }
            if error.requiresReload {
                await dependencies.outdateProfileViews(userId: userId)
                changes.changed()
            }
        }
    }

    /// The answer was lost: the settings are read, and the write is not sent again.
    private func readBack(after body: SettingsBody, api: APIClient) async {
        do {
            let profile = try await api.settings().profile
            if profile.shows(body) {
                draft = SettingsDraft(profile)
                status = SettingsText.saved
            } else {
                draft?.receive(profile)
                failure = Failure(message: SettingsText.notSaved)
            }
        } catch {
            Logger(subsystem: "Adaptiv", category: "settings")
                .notice("Reading back failed: \(String(describing: type(of: error)), privacy: .public)")
            failure = Failure(message: SettingsText.unsure)
        }
    }

    private func show(_ error: WriteFailure) {
        switch error {
        case .refused(let message, let details, let issues):
            let refusal = SettingsText.refusal(message: message, details: details, issues: issues)
            problems = refusal.problems
            failure = Failure(message: refusal.message, details: refusal.details)
        case .conflict:
            failure = Failure(message: SettingsText.conflict, canReload: true)
        default:
            failure = Failure(message: error.userFacingError.message)
        }
    }

    private func receive(_ profile: Profile) {
        if draft == nil {
            draft = SettingsDraft(profile)
        } else {
            draft?.receive(profile)
        }
    }

    private func clearMessages() {
        problems = SettingsProblems()
        status = nil
        isStatusError = false
        failure = nil
    }

    private func loader(_ dependencies: AppDependencies) -> ViewLoader<SettingsViewData> {
        ViewLoader(api: dependencies.api, cache: dependencies.cache)
    }

    private static let logCacheFailure: @Sendable (any Error) -> Void = { error in
        Logger(subsystem: "Adaptiv", category: "cache")
            .error("Saving a view failed: \(String(describing: type(of: error)), privacy: .public)")
    }
}
