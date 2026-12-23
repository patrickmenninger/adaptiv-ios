import AppIntents
import Foundation

/// The work of "Start step" and "Next", set by the app at launch, like `RestIntentHandler`.
@MainActor
enum NextStepIntentHandler {
    static var perform: (@MainActor (UUID, String) async -> Void)?

    static func run(session: String, stepKey: String) async {
        guard let sessionId = UUID(uuidString: session) else { return }
        await perform?(sessionId, stepKey)
    }
}

/// Starts the step the Live Activity shows, or goes on to the next. Only the log on this phone changes.
struct NextStepIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Next step"
    static let isDiscoverable = false

    @Parameter(title: "Workout") var sessionId: String
    /// The step the button was drawn for; a tap on an old picture does nothing.
    @Parameter(title: "Step") var stepKey: String

    init() {}

    init(sessionId: UUID, stepKey: String) {
        self.init()
        self.sessionId = sessionId.uuidString
        self.stepKey = stepKey
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await NextStepIntentHandler.run(session: sessionId, stepKey: stepKey)
        return .result()
    }
}
