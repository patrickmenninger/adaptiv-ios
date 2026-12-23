import AdaptivKit
import Observation
import os

extension AppDependencies {
    /// A Garmin sync may have imported data that these saved copies do not show yet.
    func outdateImportedViews(userId: String) async {
        guard let ticket = await cache.ticket(for: userId) else { return }
        await mark("home") { try await cache.markOutdated(HomeViewData.self, ticket: ticket) }
        await mark("recovery") { try await cache.markOutdated(RecoveryViewData.self, ticket: ticket) }
        await mark("goals") { try await cache.markOutdated(GoalsViewData.self, ticket: ticket) }
        await mark("coach") { try await cache.markOutdated(CoachViewData.self, ticket: ticket) }
    }

    /// Home shows the warning about the Garmin key.
    func outdateHome(userId: String) async {
        guard let ticket = await cache.ticket(for: userId) else { return }
        await mark("home") { try await cache.markOutdated(HomeViewData.self, ticket: ticket) }
    }

    /// One view's failure must not keep the others from being marked.
    private func mark(_ name: String, _ work: () async throws -> Void) async {
        do {
            try await work()
        } catch {
            Logger(subsystem: "Adaptiv", category: "cache")
                .error("Marking \(name, privacy: .public) failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }
}

/// The two writes of the Integrations page. It is held above the tabs, so that leaving the page
/// neither cancels a sync nor allows a second one. Both are sent once; `DataChanges` then makes the
/// pages read again.
@MainActor
@Observable
final class GarminModel {
    private(set) var isSyncing = false
    private(set) var isSavingKey = false
    private(set) var syncMessage: IntegrationsMessage?
    private(set) var keyMessage: IntegrationsMessage?

    /// One write at a time.
    var isBusy: Bool { isSyncing || isSavingKey }

    /// The page was left: what a finished write said is not repeated.
    func clearMessages() {
        if !isSyncing { syncMessage = nil }
        if !isSavingKey { keyMessage = nil }
    }

    func clearKeyMessage() {
        keyMessage = nil
    }

    /// - Returns: what to announce.
    func sync(retry: Bool, userId: String, dependencies: AppDependencies, changes: DataChanges) async -> String? {
        guard !isBusy else { return nil }
        isSyncing = true
        defer { isSyncing = false }
        syncMessage = nil
        let message: IntegrationsMessage
        do throws(WriteFailure) {
            let result = try await dependencies.api.syncGarmin(SyncMessages.trigger(retry: retry))
            message = SyncMessages.success(result)
        } catch {
            message = SyncMessages.failure(error)
        }
        // After any answer: a run that failed may have imported some of the data.
        await dependencies.outdateImportedViews(userId: userId)
        changes.changed()
        syncMessage = message
        return message.text
    }

    /// - Returns: what to announce.
    func saveKey(
        _ date: CalendarDate?, userId: String, dependencies: AppDependencies, changes: DataChanges
    ) async -> String? {
        guard !isBusy else { return nil }
        isSavingKey = true
        defer { isSavingKey = false }
        keyMessage = nil
        let message: IntegrationsMessage
        var reload = true
        do throws(WriteFailure) {
            _ = try await dependencies.api.setGarminKeyExpiry(date)
            message = KeyDateMessages.saved
        } catch {
            if case .uncertain = error {
                message = KeyDateMessages.lost(wanted: date, read: await storedKeyDate(dependencies.api))
            } else {
                message = KeyDateMessages.failure(error)
                reload = error.requiresReload
            }
        }
        if reload {
            await dependencies.outdateHome(userId: userId)
            changes.changed()
        }
        keyMessage = message
        return message.text
    }

    /// The date the server holds; nil if it cannot be read.
    private func storedKeyDate(_ api: APIClient) async -> CalendarDate?? {
        do {
            return .some(try await api.integrations().garmin.keyExpiresOn)
        } catch {
            Logger(subsystem: "Adaptiv", category: "integrations")
                .notice("Reading back failed: \(String(describing: type(of: error)), privacy: .public)")
            return .none
        }
    }
}
