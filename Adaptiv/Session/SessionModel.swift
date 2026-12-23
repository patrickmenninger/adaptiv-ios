import AdaptivKit
import Observation
import WidgetKit
import os

/// Which screen the app shows: it follows the auth client's state.
@MainActor
@Observable
final class SessionModel {
    enum State: Equatable {
        case launching
        case signedOut
        case signedIn(userId: String, email: String)
        /// The stored session could not be read. Nothing was deleted.
        case storageError
        /// The message names the bad key, never its value.
        case configurationError(String)
    }

    private(set) var state: State
    /// The session ended without the user asking for it.
    private(set) var sessionEnded = false
    private(set) var isSigningOut = false
    /// The stored session could not be removed at sign-out.
    var showsSignOutProblem = false
    /// Changes to read the stored session again.
    private(set) var launchAttempt = 0

    let environment: AdaptivEnvironment?
    /// Nil only with a configuration error.
    let dependencies: AppDependencies?
    private let auth: AuthClient?
    /// Whose exported files may be on the device.
    private var exportOwner: String?
    private let logger = Logger(subsystem: "Adaptiv", category: "session")

    init(dependencies: Result<AppDependencies, ConfigurationError>) {
        switch dependencies {
        case .success(let loaded):
            self.dependencies = loaded
            auth = loaded.auth
            environment = loaded.environment
            state = .launching
        case .failure(let error):
            self.dependencies = nil
            auth = nil
            environment = nil
            state = .configurationError(error.description)
        }
    }

    /// Restores the stored session, then follows changes until the task is cancelled.
    func run() async {
        guard let auth else { return }
        do {
            try await auth.restore()
        } catch {
            logger.error("Session restore failed: \(String(describing: error), privacy: .public)")
            state = .storageError
            return
        }
        for await authState in await auth.authStates() {
            // Before the screens change, and also for a launch that starts signed out.
            await followInCache(authState)
            apply(authState)
        }
    }

    func retryLaunch() {
        state = .launching
        launchAttempt += 1
    }

    /// Returns the message to show, or nil on success or cancellation.
    func signIn(email: String, password: String) async -> String? {
        guard let auth else { return nil }
        do {
            let authState = try await auth.signIn(email: email, password: password)
            await followInCache(authState)
            apply(authState)
            return nil
        } catch {
            // The type only: no error from here may put input or a response into the log.
            logger.notice("Sign-in failed: \(String(describing: type(of: error)), privacy: .public)")
            return SignInFailureText.message(for: error)
        }
    }

    func signOut() async {
        guard let auth, !isSigningOut else { return }
        isSigningOut = true
        let result = await auth.signOut()
        await followInCache(.signedOut)
        sessionEnded = false
        state = .signedOut
        isSigningOut = false
        if let serverError = result.serverError {
            logger.error("Server sign-out failed: \(serverError.description, privacy: .public)")
        }
        if let storageError = result.storageError {
            logger.error("Removing the session failed: \(String(describing: storageError), privacy: .public)")
            showsSignOutProblem = true
        }
    }

    /// Clears cached views, exported files, the widget's numbers and the weigh-in reminder at sign-out,
    /// at a refused refresh and when another user signs in.
    private func followInCache(_ authState: AuthState) async {
        await dependencies?.weighIn.follow(authState)
        do {
            try await dependencies?.cache.follow(authState)
        } catch {
            logger.error("Clearing the view cache failed: \(String(describing: type(of: error)), privacy: .public)")
        }
        // After the cache, so that a download finishing now sees the change and drops its file.
        removeExports(authState)
        do {
            if try await dependencies?.widget.follow(authState) == true {
                WidgetCenter.shared.reloadTimelines(ofKind: WeekWidgetKind.name)
            }
        } catch {
            logger.error("Clearing the widget failed: \(String(describing: error), privacy: .public)")
        }
    }

    /// The first state of a launch removes what an earlier run left behind.
    private func removeExports(_ authState: AuthState) {
        let owner: String? =
            if case .signedIn(let userId, _) = authState { userId } else { nil }
        guard owner == nil || owner != exportOwner else { return }
        exportOwner = owner
        do {
            try dependencies?.exports.removeAll()
        } catch {
            logger.error("Removing exports failed: \(String(describing: type(of: error)), privacy: .public)")
        }
    }

    private func apply(_ authState: AuthState) {
        switch authState {
        case .signedIn(let userId, let email):
            sessionEnded = false
            state = .signedIn(userId: userId, email: email)
        case .signedOut:
            // A sign-out the user asked for is applied by `signOut()` when it has finished.
            guard !isSigningOut else { return }
            if case .signedIn = state { sessionEnded = true }
            state = .signedOut
        }
    }
}
