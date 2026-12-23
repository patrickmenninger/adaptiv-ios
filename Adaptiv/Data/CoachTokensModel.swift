import AdaptivKit
import Foundation
import Observation

/// The coach tokens: the form, making one and revoking one. Both are sent once. A new token is held
/// here, in memory only, until it is dismissed or the page goes away: it is never logged, stored or
/// announced.
@MainActor
@Observable
final class CoachTokensModel {
    var form = CoachTokenForm()
    private(set) var created: CoachTokenCreated?
    private(set) var problems = CoachTokenForm.Problems()
    /// Under the form.
    private(set) var createMessage: String?
    /// Over the list.
    private(set) var revokeMessage: String?
    private(set) var isCreating = false
    private(set) var revoking: UUID?
    @ObservationIgnored private var userId: String?

    /// Another user: the token, what was typed and the messages are gone.
    func follow(userId: String) {
        guard userId != self.userId else { return }
        self.userId = userId
        form = CoachTokenForm()
        created = nil
        problems = CoachTokenForm.Problems()
        createMessage = nil
        revokeMessage = nil
    }

    /// Dismissed, or the page is left.
    func dismissToken() {
        created = nil
    }

    func setLabel(_ label: String) {
        guard form.label != label else { return }
        form.label = label
        problems.label = nil
    }

    func toggle(_ scope: CoachScope) {
        form.toggle(scope)
        problems.scopes = nil
    }

    /// - Returns: what to announce, which never holds the token.
    func create(
        offered: [CoachScope], userId: String, dependencies: AppDependencies, settings: SettingsModel
    ) async -> String? {
        guard !isCreating, revoking == nil else { return nil }
        createMessage = nil
        problems = form.problems(offered: offered)
        guard let body = form.body(offered: offered) else {
            createMessage = SettingsText.fixFields
            return createMessage
        }
        guard settings.claimTokenWrite() else { return nil }
        isCreating = true
        defer {
            isCreating = false
            settings.endTokenWrite()
        }
        do throws(WriteFailure) {
            created = try await dependencies.api.createCoachToken(body)
            _ = await settings.readAfterTokenWrite(userId: userId, dependencies: dependencies)
            return "Token created."
        } catch {
            switch error {
            case .uncertain:
                let read = await settings.readAfterTokenWrite(userId: userId, dependencies: dependencies)
                createMessage = CoachTokenText.createUnsure(body.label, listWasRead: read != nil)
            case .refused(let message, let details, let issues):
                let refusal = CoachTokenForm.refusal(message: message, details: details, issues: issues)
                problems = refusal.problems
                createMessage = refusal.message
            case .notSent:
                createMessage = CoachTokenText.createUnsent
            case .conflict(let message, _):
                createMessage = message ?? CoachTokenText.createFailed
            case .gone, .signedOut:
                createMessage = error.userFacingError.message
            }
            return createMessage
        }
    }

    /// - Returns: what to announce.
    func revoke(
        _ id: UUID, userId: String, dependencies: AppDependencies, settings: SettingsModel
    ) async -> String? {
        guard !isCreating, revoking == nil, settings.claimTokenWrite() else { return nil }
        revoking = id
        defer {
            revoking = nil
            settings.endTokenWrite()
        }
        revokeMessage = nil
        do throws(WriteFailure) {
            _ = try await dependencies.api.revokeCoachToken(id)
            _ = await settings.readAfterTokenWrite(userId: userId, dependencies: dependencies)
            return "Token revoked."
        } catch {
            var tokens: [CoachToken]?
            if error.requiresReload {
                tokens = await settings.readAfterTokenWrite(userId: userId, dependencies: dependencies)?.tokens
            }
            revokeMessage = CoachTokenText.revokeProblem(of: error, id: id, tokens: tokens)
            return revokeMessage ?? "Token revoked."
        }
    }
}
