import Foundation
import Testing

@testable import AdaptivKit

private actor FakeCentre: WeighInNotifying {
    struct Refused: Error {}

    var state: WeighInPermission
    var grants = true
    var failsToSchedule = false
    var pending: WeighInReminder?
    var asked = 0
    var removals = 0

    init(_ state: WeighInPermission = .notAsked) { self.state = state }

    func set(permission: WeighInPermission) { state = permission }
    func refuse() { grants = false }
    func setFails(_ fails: Bool) { failsToSchedule = fails }
    func lose() { pending = nil }

    func permission() -> WeighInPermission { state }

    func requestPermission() {
        asked += 1
        state = grants ? .allowed : .denied
    }

    func isScheduled() -> Bool { pending != nil }

    func schedule(_ reminder: WeighInReminder) throws {
        if failsToSchedule { throw Refused() }
        pending = reminder
    }

    func remove() {
        removals += 1
        pending = nil
    }
}

private final class FakeStore: WeighInStore, @unchecked Sendable {
    private let lock = NSLock()
    private var data: Data?

    func read() -> Data? {
        lock.lock()
        defer { lock.unlock() }
        return data
    }

    func write(_ data: Data?) {
        lock.lock()
        defer { lock.unlock() }
        self.data = data
    }
}

private let signedIn = AuthState.signedIn(userId: "a", email: "ui-test@adaptiv.test")

private func wednesday() throws -> WeighInReminder {
    try #require(WeighInReminder(weekday: 4, hour: 7, minute: 30))
}

@Suite struct WeighInRuleTests {
    @Test func startsOnSundayAtSix() {
        let reminder = WeighInReminder.standard
        #expect(reminder.components == DateComponents(hour: 18, minute: 0, weekday: 1))
        #expect(WeighInReminder.name(ofWeekday: reminder.weekday) == "Sunday")
        #expect(WeighInReminder.name(ofWeekday: 7) == "Saturday")
        #expect(WeighInReminder.identifier == "weigh-in.weekly")
        #expect(WeighInReminder.title == "Weigh-in" && WeighInReminder.body == "Log your weight in MyNetDiary.")
    }

    @Test func refusesWhatIsNoTimeOfAWeek() throws {
        #expect(WeighInReminder(weekday: 0, hour: 1, minute: 1) == nil)
        #expect(WeighInReminder(weekday: 8, hour: 1, minute: 1) == nil)
        #expect(WeighInReminder(weekday: 1, hour: 24, minute: 0) == nil)
        #expect(WeighInReminder(weekday: 1, hour: 0, minute: 60) == nil)
        let stored = Data(#"{"weekday":9,"hour":18,"minute":0}"#.utf8)
        #expect((try? JSONDecoder().decode(WeighInReminder.self, from: stored)) == nil)
        let good = try JSONEncoder().encode(try wednesday())
        #expect(try JSONDecoder().decode(WeighInReminder.self, from: good) == (try wednesday()))
    }
}

@Suite struct WeighInKeeperTests {
    private let centre = FakeCentre()
    private let store = FakeStore()

    private func keeper() async -> WeighInKeeper {
        let keeper = WeighInKeeper(notifications: centre, store: store)
        await keeper.follow(signedIn)
        return keeper
    }

    @Test func offUntilTurnedOnThenChangedAndOff() async throws {
        let keeper = await keeper()
        let first = await keeper.status()
        #expect(!first.isOn && first.chosen == nil)
        #expect(await centre.asked == 0, "no question before it is turned on")

        let on = await keeper.set(.standard)
        #expect(on.isOn && on.chosen == .standard && on.problem == nil)
        #expect(await centre.pending == .standard)
        _ = await keeper.set(try wednesday())
        #expect(await centre.pending == (try wednesday()))

        let off = await keeper.set(nil)
        #expect(!off.isOn && off.chosen == nil && store.read() == nil)
        #expect(await centre.pending == nil)
        #expect(await centre.asked == 1)
    }

    @Test func refusedAtTheQuestion() async {
        await centre.refuse()
        let keeper = await keeper()
        let status = await keeper.set(.standard)
        #expect(!status.isOn && status.isBlocked && status.chosen == nil && store.read() == nil)
        #expect(await centre.pending == nil)
    }

    @Test func blockedLaterAndAllowedAgain() async {
        let keeper = await keeper()
        _ = await keeper.set(.standard)
        await centre.set(permission: .denied)
        let blocked = await keeper.status()
        #expect(!blocked.isOn && blocked.isBlocked)
        await centre.set(permission: .allowed)
        await centre.lose()
        let again = await keeper.status()
        #expect(again.isOn)
        #expect(await centre.pending == .standard)
    }

    @Test func signOutAndAnotherUserRemoveIt() async {
        let keeper = await keeper()
        _ = await keeper.set(.standard)
        await keeper.follow(.signedOut)
        #expect(store.read() == nil)
        #expect(await centre.pending == nil)
        #expect(await keeper.set(.standard).isOn == false, "nobody is signed in")

        await keeper.follow(signedIn)
        _ = await keeper.set(.standard)
        // Another user, also after a relaunch.
        let relaunched = WeighInKeeper(notifications: centre, store: store)
        await relaunched.follow(.signedIn(userId: "b", email: "ui-test@adaptiv.test"))
        #expect(store.read() == nil)
        #expect(await centre.pending == nil)
    }

    @Test func signingInRepairsALostRequest() async {
        let keeper = await keeper()
        _ = await keeper.set(.standard)
        await centre.lose()
        let relaunched = WeighInKeeper(notifications: centre, store: store)
        await relaunched.follow(signedIn)
        #expect(await centre.pending == .standard)
    }

    @Test func schedulingErrorsAreShownAndNothingIsClaimed() async throws {
        let keeper = await keeper()
        await centre.setFails(true)
        let failed = await keeper.set(.standard)
        #expect(!failed.isOn && failed.problem == WeighInReminder.notScheduledText && store.read() == nil)

        await centre.setFails(false)
        _ = await keeper.set(.standard)
        await centre.setFails(true)
        let kept = await keeper.set(try wednesday())
        #expect(kept.chosen == .standard && kept.problem == WeighInReminder.notScheduledText)
        #expect(await centre.pending == .standard)
    }

    @Test func anUnreadableChoiceIsOff() async {
        store.write(Data("nonsense".utf8))
        let keeper = await keeper()
        #expect(await keeper.status().chosen == nil)
    }
}
