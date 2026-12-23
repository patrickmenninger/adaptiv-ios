import AppIntents
import Foundation

/// The work of "Log set", set by the app at launch, like `RestIntentHandler`.
@MainActor
enum LogSetIntentHandler {
    static var perform: (@MainActor (UUID, UUID, UUID) async -> Void)?

    static func run(session: String, block: String, row: String) async {
        guard let sessionId = UUID(uuidString: session), let blockId = UUID(uuidString: block),
            let rowKey = UUID(uuidString: row)
        else { return }
        await perform?(sessionId, blockId, rowKey)
    }
}

/// Ticks the set the Live Activity shows. Only the log on this phone changes; nothing is sent.
struct LogSetIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Log set"
    static let isDiscoverable = false

    @Parameter(title: "Workout") var sessionId: String
    /// The set the button was drawn for; a tap on an old picture does nothing.
    @Parameter(title: "Exercise") var blockId: String
    @Parameter(title: "Set") var rowKey: String

    init() {}

    init(sessionId: UUID, blockId: UUID, rowKey: UUID) {
        self.init()
        self.sessionId = sessionId.uuidString
        self.blockId = blockId.uuidString
        self.rowKey = rowKey.uuidString
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await LogSetIntentHandler.run(session: sessionId, block: blockId, row: rowKey)
        return .result()
    }
}
