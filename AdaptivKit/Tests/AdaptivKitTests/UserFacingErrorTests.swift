import Foundation
import Testing

@testable import AdaptivKit

@Suite struct UserFacingErrorTests {
    @Test func cancellationShowsNothing() {
        #expect(UserFacingError(CancellationError()) == nil)
        #expect(UserFacingError(URLError(.cancelled)) == nil)
        #expect(SignInFailureText.message(for: CancellationError()) == nil)
    }

    @Test(arguments: [
        (APIError.network(code: -1009), true),
        (APIError.server(status: 503), true),
        (APIError.notFound, false),
        (APIError.conflict(message: nil, archivedExerciseId: nil), false),
        (APIError.badRequest(message: nil, details: [], issues: []), false),
        (APIError.decoding(context: "Profile at name"), true),
        (APIError.encoding, false),
        (APIError.signedOut, false),
        (APIError.unauthorized, false),
    ])
    func apiErrorsSayWhetherRetryingHelps(error: APIError, retryable: Bool) throws {
        let shown = try #require(UserFacingError(error))
        #expect(shown.isRetryable == retryable)
        #expect(!shown.title.isEmpty)
        #expect(!shown.message.isEmpty)
    }

    @Test func theServerMessageIsUsedWhenPresent() {
        let conflict = APIError.conflict(message: "Already started.", archivedExerciseId: nil)
        #expect(UserFacingError(conflict)?.message == "Already started.")
        let bad = APIError.badRequest(message: "Enter a name.", details: [], issues: [])
        #expect(UserFacingError(bad)?.message == "Enter a name.")
        let empty = APIError.badRequest(message: "", details: [], issues: [])
        #expect(UserFacingError(empty)?.message == "The server did not accept the request.")
    }

    @Test func decodingContextIsNotShown() {
        let shown = UserFacingError(APIError.decoding(context: "Profile at name"))
        #expect(shown?.message.contains("Profile") == false)
        #expect(shown?.message.contains("could not be read") == true)
    }

    @Test func storageAndUnknownErrorsCanBeRetried() {
        #expect(UserFacingError(SessionStoreError.keychain(status: -25308))?.isRetryable == true)
        #expect(UserFacingError(URLError(.badURL))?.title == "Something went wrong")
    }

    @Test func signInMessagesMatchTheWebApp() {
        #expect(SignInFailureText.message(for: SignInError.invalidCredentials) == "Invalid email or password")
        #expect(
            SignInFailureText.message(for: SignInError.unavailable)
                == "Sign-in is temporarily unavailable. Try again shortly.")
        #expect(
            SignInFailureText.message(for: SignInError.unreachable)
                == "You were not signed in because the server could not be reached. Check your connection and try again."
        )
        #expect(SignInFailureText.message(for: SessionStoreError.other) == SignInFailureText.storage)
        #expect(
            SignInFailureText.message(for: URLError(.badURL)) == SignInError.unavailable.message)
    }
}
