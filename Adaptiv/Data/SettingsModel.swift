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

/// The settings behind the Settings pages: the view, the draft over it and the saving of one change at a
/// time. A save is never sent twice: after a lost answer the settings are read again, and `Profile.shows`
/// decides.
@MainActor
@Observable
final class SettingsModel {
    struct Failure: Equatable {
        var message: String
        var details: [String] = []
        /// The latest settings could not be read, so they can be asked for.
        var canReload = false
    }

    private(set) var state = ViewState<SettingsViewData>()
    /// Nil until the settings are first known.
    private(set) var draft: SettingsDraft?
    /// The field being saved.
    private(set) var saving: SettingsField?
    /// What is being saved, which the pages show meanwhile.
    private var pending: SettingsFields?
    private(set) var isReloading = false
    /// The coach switch being saved.
    private(set) var switching: CoachSwitchKind?
    private(set) var switchNotes: [CoachSwitchKind: CoachSwitchNote] = [:]
    /// A coach token is being made or revoked.
    private(set) var isWritingToken = false
    /// What a switch was saved as, until the settings are read again.
    private var confirmed: [CoachSwitchKind: Bool] = [:]
    /// A switch moved the profile's stamp and the form has not seen the new one.
    @ObservationIgnored private var isStampOld = false
    /// How many answers of the server were taken.
    @ObservationIgnored private var fetches = 0
    @ObservationIgnored private var userId: String?
    /// The revision the content was last fetched at.
    @ObservationIgnored private var fetchedRevision = 0
    /// Only the newest load may change the state.
    @ObservationIgnored private var latest = 0

    /// One write at a time: a field, the switches and the tokens.
    var isBusy: Bool { saving != nil || isReloading || switching != nil || isWritingToken }

    /// What the pages show.
    var shown: SettingsFields? { pending ?? draft?.fields }

    /// Reads the settings.
    func load(userId: String, dependencies: AppDependencies, revision: Int, force: Bool = false) async {
        if userId != self.userId {
            state.reset()
            draft = nil
            switchNotes = [:]
            confirmed = [:]
            isStampOld = false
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
                    self.take(value)
                case .failed: self.fetchedRevision = revision
                case .fetching, .cancelled: break
                }
                self.state.apply(event)
            })
    }

    /// The user's "Reload" after a conflict. Nil when it worked.
    func reload(userId: String, dependencies: AppDependencies) async -> Failure? {
        guard !isBusy else { return nil }
        isReloading = true
        defer { isReloading = false }
        return await readAgain(userId: userId, dependencies: dependencies) == nil
            ? Failure(message: SettingsText.conflict, canReload: true) : nil
    }

    /// What a switch shows: the server's value. Nil until the settings are known.
    func isOn(_ kind: CoachSwitchKind) -> Bool? {
        confirmed[kind] ?? state.content.map { kind.value(in: $0.value.profile) }
    }

    /// - Returns: what to announce.
    func setSwitch(
        _ kind: CoachSwitchKind, on: Bool, userId: String, dependencies: AppDependencies, changes: DataChanges
    ) async -> String? {
        guard !isBusy, isOn(kind) != on else { return nil }
        switching = kind
        defer { switching = nil }
        switchNotes[kind] = nil
        let api = dependencies.api

        let note: CoachSwitchNote
        do throws(WriteFailure) {
            let saved: CoachSwitch =
                switch kind {
                case .weeklyReview: try await api.setCoachWeeklyReview(on)
                case .nutrition: try await api.setCoachNutrition(on)
                case .autoApply: try await api.setCoachAutoApply(on)
                }
            confirmed[kind] = saved.enabled
            isStampOld = true
            await dependencies.outdateProfileViews(userId: userId)
            _ = await readAgain(userId: userId, dependencies: dependencies)
            changes.changed()
            note = .saved(kind, on: saved.enabled)
        } catch {
            var read: Profile?
            if error.requiresReload {
                isStampOld = true
                await dependencies.outdateProfileViews(userId: userId)
                read = await readAgain(userId: userId, dependencies: dependencies)?.profile
                changes.changed()
            }
            note = .failure(kind, wanted: on, error, read: read)
        }
        switchNotes[kind] = note
        return note.text
    }

    /// False if another write is running.
    func claimTokenWrite() -> Bool {
        guard !isBusy else { return false }
        isWritingToken = true
        return true
    }

    func endTokenWrite() {
        isWritingToken = false
    }

    /// After a write to the tokens: the saved copy goes and the list is read again.
    /// - Returns: what was read, or nil if it could not be.
    func readAfterTokenWrite(userId: String, dependencies: AppDependencies) async -> SettingsViewData? {
        if let ticket = await dependencies.cache.ticket(for: userId) {
            do {
                try await dependencies.cache.remove(SettingsViewData.self, ticket: ticket)
            } catch {
                Self.logCacheFailure(error)
            }
        }
        return await readAgain(userId: userId, dependencies: dependencies)
    }

    /// Reads the settings from the server now. Typed text is never replaced.
    private func readAgain(userId: String, dependencies: AppDependencies) async -> SettingsViewData? {
        latest += 1
        let request = latest
        let before = fetches
        await loader(dependencies).load(
            userId: userId,
            force: true,
            onCacheFailure: Self.logCacheFailure,
            apply: { event in
                guard request == self.latest else { return }
                switch event {
                // What is on screen is newer than any saved copy.
                case .cached: return
                case .fetched(let value, _): self.take(value)
                case .failed, .fetching, .cancelled: break
                }
                self.state.apply(event)
            })
        return fetches == before ? nil : state.content?.value
    }

    /// An answer of the server. Called before the state holds it.
    private func take(_ view: SettingsViewData) {
        fetches += 1
        confirmed = [:]
        isStampOld = false
        receive(view.profile)
    }

    /// Saves one change, all other fields as stored.
    /// - Returns: why it was not saved; nil when it was, or there was nothing to save.
    func save(
        _ field: SettingsField, userId: String, dependencies: AppDependencies, changes: DataChanges,
        _ edit: (inout SettingsFields) -> Void
    ) async -> Failure? {
        guard !isBusy else { return nil }
        saving = field
        defer {
            saving = nil
            pending = nil
        }
        if isStampOld {
            _ = await readAgain(userId: userId, dependencies: dependencies)
        }
        guard let draft else { return Failure(message: SettingsText.notSaved) }
        let edited: SettingsDraft
        let body: SettingsBody
        switch draft.changing(field, edit) {
        case .unchanged: return nil
        case .refused(let message): return Failure(message: message)
        case .send(let draft, let sent): (edited, body) = (draft, sent)
        }
        pending = edited.fields
        let api = dependencies.api

        do throws(WriteFailure) {
            let saved = try await api.updateSettings(body)
            var after = edited
            after.saved(body, updatedAt: saved.updatedAt)
            self.draft = after
            await dependencies.outdateProfileViews(userId: userId)
            changes.changed()
            return nil
        } catch {
            var failure: Failure?
            if case .uncertain = error {
                failure = await readBack(after: body, api: api)
            } else {
                failure = Self.failure(error, field: field)
            }
            if error.requiresReload {
                await dependencies.outdateProfileViews(userId: userId)
                if case .conflict = error {
                    failure =
                        await readAgain(userId: userId, dependencies: dependencies) == nil
                        ? Failure(message: SettingsText.conflict, canReload: true)
                        : Failure(message: SettingsText.conflictReloaded)
                }
                changes.changed()
            }
            return failure
        }
    }

    /// The answer was lost: the settings are read, and the write is not sent again.
    private func readBack(after body: SettingsBody, api: APIClient) async -> Failure? {
        do {
            let profile = try await api.settings().profile
            if profile.shows(body) {
                draft = SettingsDraft(profile)
                return nil
            }
            draft?.receive(profile)
            return Failure(message: SettingsText.notSaved)
        } catch {
            Logger(subsystem: "Adaptiv", category: "settings")
                .notice("Reading back failed: \(String(describing: type(of: error)), privacy: .public)")
            return Failure(message: SettingsText.unsure)
        }
    }

    private static func failure(_ error: WriteFailure, field: SettingsField) -> Failure {
        switch error {
        case .refused(let message, let details, let issues):
            let refusal = SettingsText.refusal(message: message, details: details, issues: issues)
            // The changed field's sentence says more than "Please fix the highlighted fields.".
            if let problem = refusal.problems[field] { return Failure(message: problem) }
            return Failure(message: refusal.message, details: refusal.details)
        case .conflict:
            return Failure(message: SettingsText.conflict, canReload: true)
        default:
            return Failure(message: error.userFacingError.message)
        }
    }

    private func receive(_ profile: Profile) {
        if draft == nil {
            draft = SettingsDraft(profile)
        } else {
            draft?.receive(profile)
        }
    }

    private func loader(_ dependencies: AppDependencies) -> ViewLoader<SettingsViewData> {
        ViewLoader(api: dependencies.api, cache: dependencies.cache)
    }

    private static let logCacheFailure: @Sendable (any Error) -> Void = { error in
        Logger(subsystem: "Adaptiv", category: "cache")
            .error("Saving a view failed: \(String(describing: type(of: error)), privacy: .public)")
    }
}
