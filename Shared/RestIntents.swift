import AdaptivKit
import AppIntents
import Foundation

/// The work of the Live Activity's buttons, set by the app at launch.
///
/// The widget draws the buttons, so the intent types must be compiled into it too, but a
/// `LiveActivityIntent` is performed in the app's process, possibly launched in the background for it.
/// The work needs the app's log store, notifications and activities, so the app hands it in here.
@MainActor
enum RestIntentHandler {
    static var perform: (@MainActor (RestAction, UUID, String) async -> Void)?

    static func run(_ action: RestAction, session: String, timerKey: String) async {
        guard let sessionId = UUID(uuidString: session) else { return }
        await perform?(action, sessionId, timerKey)
    }
}

/// +30 s on the running rest.
struct AddRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Add 30 seconds of rest"
    static let isDiscoverable = false
    static let seconds = 30

    @Parameter(title: "Workout") var sessionId: String
    /// The timer the button was drawn for; a tap on an old picture does nothing.
    @Parameter(title: "Rest") var timerKey: String

    init() {}

    init(sessionId: UUID, timerKey: String) {
        self.init()
        self.sessionId = sessionId.uuidString
        self.timerKey = timerKey
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await RestIntentHandler.run(.add(seconds: Self.seconds), session: sessionId, timerKey: timerKey)
        return .result()
    }
}

struct SkipRestIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Skip rest"
    static let isDiscoverable = false

    @Parameter(title: "Workout") var sessionId: String
    @Parameter(title: "Rest") var timerKey: String

    init() {}

    init(sessionId: UUID, timerKey: String) {
        self.init()
        self.sessionId = sessionId.uuidString
        self.timerKey = timerKey
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await RestIntentHandler.run(.skip, session: sessionId, timerKey: timerKey)
        return .result()
    }
}
