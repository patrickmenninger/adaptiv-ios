import Foundation

// The weekly weigh-in reminder (decision A6-1): a local notification of this iPhone, off until turned
// on, then Sundays at 18:00 in the iPhone's time.

public struct WeighInReminder: Sendable, Equatable, Codable {
    /// The one identifier this feature uses; nothing else is touched.
    public static let identifier = "weigh-in.weekly"
    public static let title = "Weigh-in"
    public static let body = "Log your weight in MyNetDiary."
    public static let standard = WeighInReminder(validWeekday: 1, hour: 18, minute: 0)

    public static let heading = "Weigh-in reminder"
    public static let toggleTitle = "Weekly weigh-in reminder"
    public static let help =
        "A notification to log your weight in MyNetDiary. It is set only on this iPhone and uses the iPhone's time."
    public static let blockedText =
        "Notifications are blocked for Adaptiv, so the reminder cannot be sent. Allow them in iOS Settings."
    public static let openSettingsTitle = "Open iOS Settings"
    public static let notScheduledText = "The reminder could not be scheduled. Try again."
    public static let notAskedText = "iOS could not ask to allow notifications. Try again."

    /// 1 = Sunday ... 7 = Saturday, as `Calendar` counts.
    public let weekday: Int
    public let hour: Int
    public let minute: Int

    private init(validWeekday: Int, hour: Int, minute: Int) {
        weekday = validWeekday
        self.hour = hour
        self.minute = minute
    }

    /// Nil unless the values name a time of a week.
    public init?(weekday: Int, hour: Int, minute: Int) {
        guard (1...7).contains(weekday), (0...23).contains(hour), (0...59).contains(minute) else { return nil }
        self.init(validWeekday: weekday, hour: hour, minute: minute)
    }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        guard
            let reminder = WeighInReminder(
                weekday: try values.decode(Int.self, forKey: .weekday),
                hour: try values.decode(Int.self, forKey: .hour),
                minute: try values.decode(Int.self, forKey: .minute))
        else {
            throw DecodingError.dataCorrupted(
                .init(codingPath: decoder.codingPath, debugDescription: "Not a time of a week"))
        }
        self = reminder
    }

    private enum CodingKeys: String, CodingKey {
        case weekday, hour, minute
    }

    /// What the repeating trigger matches. No timezone, so it follows the iPhone's.
    public var components: DateComponents {
        DateComponents(hour: hour, minute: minute, weekday: weekday)
    }

    public static func name(ofWeekday weekday: Int) -> String {
        (WeekStart(rawValue: weekday - 1) ?? .sunday).name.capitalized
    }
}

public enum WeighInPermission: Sendable, Equatable {
    case notAsked, allowed, denied
}

/// The rest timer's row on the Notifications page. It has nothing to choose: it says whether iOS lets
/// the notification through.
public enum RestTimerRow {
    public static let title = "Rest timer"
    public static let subtitle = "A notification when your rest is over"

    public static func state(_ permission: WeighInPermission) -> String {
        switch permission {
        case .allowed: "Allowed"
        case .denied: "Blocked"
        case .notAsked: "Not asked yet"
        }
    }

    public static let blockedText =
        "Notifications are blocked for Adaptiv, so no reminder can be sent. Allow them in iOS Settings."
}

/// What the reminder needs of the notification centre.
public protocol WeighInNotifying: Sendable {
    func permission() async -> WeighInPermission
    func requestPermission() async throws
    /// Whether the request is pending.
    func isScheduled() async -> Bool
    /// Replaces the pending request.
    func schedule(_ reminder: WeighInReminder) async throws
    /// The pending and the delivered one.
    func remove() async
}

/// Where the choice is kept. It holds nothing sensitive.
public protocol WeighInStore: Sendable {
    func read() -> Data?
    /// Nil removes it.
    func write(_ data: Data?)
}

/// The only writer of the saved choice and of the pending request.
public actor WeighInKeeper {
    public struct Status: Sendable, Equatable {
        /// What was chosen; nil when off.
        public let chosen: WeighInReminder?
        public let permission: WeighInPermission
        /// Why the last change or repair did not work.
        public let problem: String?

        /// The switch never claims to work while notifications are not allowed.
        public var isOn: Bool { chosen != nil && permission == .allowed }
        public var isBlocked: Bool { permission == .denied }
    }

    private struct Choice: Codable, Equatable {
        let userId: String
        let reminder: WeighInReminder
    }

    private let notifications: any WeighInNotifying
    private let store: any WeighInStore
    private var userId: String?
    /// Moves when the user changes, so that work begun before is dropped.
    private var generation = 0
    /// Counts `set`, so that only the newest one is saved.
    private var changes = 0

    public init(notifications: any WeighInNotifying, store: any WeighInStore) {
        self.notifications = notifications
        self.store = store
    }

    /// Sign-out and another user remove everything; signing in repairs a lost request.
    public func follow(_ state: AuthState) async {
        switch state {
        case .signedOut:
            userId = nil
            generation += 1
            await forget()
        case .signedIn(let id, _):
            if userId != id { generation += 1 }
            userId = id
            if let choice, choice.userId != id {
                await forget()
            } else if choice == nil {
                await notifications.remove()
            } else {
                _ = await repair()
            }
        }
    }

    /// The state now, after scheduling a lost request again.
    public func status() async -> Status {
        let problem = await repair()
        return await status(problem: problem)
    }

    /// Turns the reminder on or changes it; nil turns it off.
    public func set(_ reminder: WeighInReminder?) async -> Status {
        let start = generation
        changes += 1
        let change = changes
        guard let reminder else {
            await forget()
            return await status(problem: nil)
        }
        guard let userId else { return await status(problem: nil) }
        var permission = await notifications.permission()
        if permission == .notAsked {
            do {
                try await notifications.requestPermission()
            } catch {
                return await status(problem: WeighInReminder.notAskedText)
            }
            permission = await notifications.permission()
        }
        guard start == generation, change == changes, permission == .allowed else {
            return await status(problem: nil)
        }

        let previous = store.read()
        let choice = Choice(userId: userId, reminder: reminder)
        save(choice)
        do {
            try await sync()
        } catch {
            if self.choice == choice { store.write(previous) }
            return await status(problem: WeighInReminder.notScheduledText)
        }
        return await status(problem: nil)
    }

    private var choice: Choice? {
        store.read().flatMap { try? JSONDecoder().decode(Choice.self, from: $0) }
    }

    private func save(_ choice: Choice) {
        store.write(try? JSONEncoder().encode(choice))
    }

    private func status(problem: String?) async -> Status {
        let permission = await notifications.permission()
        let chosen = choice.flatMap { $0.userId == userId ? $0.reminder : nil }
        return Status(chosen: chosen, permission: permission, problem: problem)
    }

    private func forget() async {
        store.write(nil)
        await notifications.remove()
    }

    private func repair() async -> String? {
        guard let choice, choice.userId == userId, await notifications.permission() == .allowed,
            !(await notifications.isScheduled())
        else { return nil }
        do {
            try await sync()
            return nil
        } catch {
            return WeighInReminder.notScheduledText
        }
    }

    /// Makes the centre hold what is saved, again if the choice moved meanwhile (the actor lets other
    /// calls in while it waits).
    private func sync() async throws {
        while true {
            let wanted = choice
            if let wanted {
                try await notifications.schedule(wanted.reminder)
            } else {
                await notifications.remove()
            }
            if choice == wanted { return }
        }
    }
}
