import Foundation

// What the log of a cardio session holds besides changes and notes, and its updates. Everything needed
// to move from step to step is here, so that it works without the screen and without the server.

/// The plan of a running cardio session, as the server last said it.
public struct CardioLogPlan: Sendable, Equatable, Codable {
    public var sport: String?
    /// The units the steps are typed in. They stay once the steps were edited.
    public var distanceUnit: DistanceUnit
    public var paceUnit: PaceUnit
    public var rows: [SessionStepRow]
    public var movementNames: [String: String]
    public var plannedDurationS: Int?

    public init(
        sport: String?, distanceUnit: DistanceUnit = .km, paceUnit: PaceUnit = .km, rows: [SessionStepRow] = [],
        movementNames: [UUID: String] = [:], plannedDurationS: Int? = nil
    ) {
        self.sport = sport
        self.distanceUnit = distanceUnit
        self.paceUnit = paceUnit.forSport(sport)
        self.rows = rows
        self.movementNames = Dictionary(
            movementNames.map { ($0.key.wire, $0.value) }, uniquingKeysWith: { first, _ in first })
        self.plannedDurationS = plannedDurationS
    }

    public init(_ view: LiveCardioView) {
        self.init(
            sport: view.plan?.sport?.rawValue, distanceUnit: view.units.distance, paceUnit: view.units.pace,
            rows: view.steps.map(SessionStepRow.init), movementNames: view.movementNames,
            plannedDurationS: view.plan?.plannedDurationS)
    }

    /// The units for the step editor. Cardio steps have no weights.
    public var units: Units { Units(weight: .kg, distance: distanceUnit, pace: paceUnit) }

    public var names: [UUID: String] {
        Dictionary(
            movementNames.compactMap { key, name in UUID(uuidString: key).map { ($0, name) } },
            uniquingKeysWith: { first, _ in first })
    }
}

/// The two buttons under the step, as one call each.
public enum StepMove: Sendable, Equatable {
    case previous
    /// "Start step" before a step was started, else the next one.
    case forward
}

extension SessionLog {
    /// The edited steps as rows; nil when not edited, or when they cannot be used (the plan stays).
    public var editedRows: [SessionStepRow]? {
        guard let steps, let cardio else { return nil }
        return try? SessionSteps.rows(steps, sport: cardio.sport, units: cardio.units)
    }

    /// The steps the session uses.
    public var cardioRows: [SessionStepRow] { editedRows ?? cardio?.rows ?? [] }

    public var intervals: [Interval] {
        CardioPlan.intervals(rows: cardioRows, names: cardio?.names ?? [:])
    }

    /// The "Planned" figure of a swim: the time when every step has one, else the distance, else "—".
    public var plannedText: String {
        if cardio?.sport == "other", let planned = cardio?.plannedDurationS { return SessionClock.clock(planned) }
        let steps = intervals
        let seconds = steps.reduce(0) { $0 + ($1.durationS ?? 0) }
        if seconds > 0, steps.allSatisfy({ $0.durationS != nil }) { return SessionClock.clock(seconds) }
        let metres = steps.reduce(0.0) { $0 + ($1.distanceM ?? 0) }
        guard metres > 0 else { return SessionText.missing }
        return UnitFormat.formatSportDistance(metres, sport: cardio?.sport, cardio?.distanceUnit ?? .km)
    }

    public var currentStepIndex: Int { StepTracker.index(tracker, in: intervals) }

    public func canMove(_ move: StepMove) -> Bool {
        let count = intervals.count
        switch move {
        case .previous: return count > 0 && currentStepIndex > 0
        case .forward: return count > 0 && (tracker == nil || currentStepIndex < count - 1)
        }
    }

    /// Starts the current step, or goes to the one before or after it; its clock starts now.
    /// - Returns: false, and nothing changes, when there is no such step.
    @discardableResult
    public mutating func moveStep(_ move: StepMove, now: Date) -> Bool {
        guard canMove(move) else { return false }
        let intervals = intervals
        let index = currentStepIndex
        let target =
            switch move {
            case .previous: index - 1
            case .forward: tracker == nil ? index : index + 1
            }
        let at = max(0, min(target, intervals.count - 1))
        tracker = StepTracker(index: at, since: Instant(logging: now), key: intervals[at].key)
        return true
    }

    /// Names the current step and its start, so that a button drawn for another one does nothing.
    public var currentStepKey: String? {
        let intervals = intervals
        let index = currentStepIndex
        guard intervals.indices.contains(index) else { return nil }
        let since = tracker.map { String(Int64(Rest.milliseconds($0.since.date))) } ?? "-"
        return "\(intervals[index].key)|\(since)"
    }

    /// The alarm of the step being done; nil before a step was started, for an untimed one and for a swim.
    public var stepAlarm: StepAlarm? {
        guard let cardio, cardio.sport != "swim", let tracker else { return nil }
        return StepAlarm.forStep(
            intervals, index: currentStepIndex, since: tracker.since.date, distanceUnit: cardio.distanceUnit,
            sport: cardio.sport)
    }

    /// The editor's starting copy.
    public var draftSteps: [DraftStep] {
        if let steps { return steps }
        guard let cardio else { return [] }
        return SessionSteps.fromPlan(cardio.rows, sport: cardio.sport, units: cardio.units)
    }

    /// One round of the editor: the steps, what changed and the tracker, in one change.
    /// `names` are those of the exercises on the steps, so that one picked here is not "unknown" offline.
    public mutating func applyStepEdit(
        before: [DraftStep], after: [DraftStep], reason: String?, now: Date, names: [UUID: String] = [:],
        newId: () -> UUID = UUID.init
    ) throws(StepProblems) {
        guard var cardio else { throw StepProblems(lines: ["The steps of this workout are not loaded."]) }
        // A button of the Live Activity may have moved on since the editor opened: what is done by now stays.
        var after = after
        if tracker != nil {
            after = SessionSteps.keepingDone(
                after, before: before,
                locked: SessionSteps.lockedKeys(before, intervals: intervals, currentIndex: currentStepIndex))
        }
        if before == after {
            // Saving also accepts the plan's steps in place of stored ones that could not be read.
            stepsUnreadable = false
            return
        }
        let rows = try SessionSteps.rows(after, sport: cardio.sport, units: cardio.units)
        let old = intervals
        for (id, name) in names { cardio.movementNames[id.wire] = name }
        let new = CardioPlan.intervals(rows: rows, names: cardio.names)
        let changes = SessionSteps.deviations(
            before: before, after: after, reason: reason, sport: cardio.sport, units: cardio.units,
            planned: Set(cardio.rows.map(\.id)), newId: newId)
        let followed = StepTracker.afterEdit(tracker, from: old, to: new, now: now)
        self.cardio = cardio
        steps = after
        stepsUnreadable = false
        deviations.append(contentsOf: changes)
        tracker = followed.tracker
    }

    /// Takes the plan, names and clock of a freshly loaded live view. What was recorded stays.
    public mutating func refresh(from view: LiveCardioView) {
        guard view.session.id == sessionId else { return }
        var plan = CardioLogPlan(view)
        // Edited steps are typed in the units they were loaded in.
        if steps != nil, let cardio {
            plan.distanceUnit = cardio.distanceUnit
            plan.paceUnit = cardio.paceUnit
            // The view may not name an exercise that was picked here.
            plan.movementNames.merge(cardio.movementNames) { read, _ in read }
        }
        cardio = plan
        info = ServerLogState(view).info
    }

    /// "Changes from the plan" of a cardio session: changes to steps are read only.
    public var cardioChanges: [LogChange] {
        deviations.map { change in
            let isStep = SessionSteps.isStepChange(change.details)
            let described =
                isStep
                ? SessionText.describeStepChange(
                    change.details, distanceUnit: cardio?.distanceUnit ?? .km, paceUnit: cardio?.paceUnit ?? .km,
                    sport: cardio?.sport) : nil
            return LogChange(
                id: change.id, title: described ?? SessionText.deviationLabel(.known(change.kind)), target: nil,
                replacement: nil, reason: change.reason, replacementLoggedSets: 0, canDelete: !isStep)
        }
    }

    /// The steps to send with Finish: nil when they were not edited. Edited steps that cannot be sent
    /// are refused, never replaced by the plan's.
    public func finishSteps() throws(StepProblems) -> [FinishStep]? {
        if stepsUnreadable {
            throw StepProblems(lines: [
                "The step changes stored on this phone could not be read. Open Edit, make your changes again "
                    + "and save, then finish."
            ])
        }
        guard let steps else { return nil }
        guard let cardio else {
            throw StepProblems(lines: [
                "Your edited steps cannot be checked until this workout has loaded. Try again with a connection."
            ])
        }
        let rows: [SessionStepRow]
        do throws(StepProblems) {
            rows = try SessionSteps.rows(steps, sport: cardio.sport, units: cardio.units)
        } catch {
            throw StepProblems(lines: [
                "Your edited steps cannot be sent: \(error.lines.first ?? "they are not valid") "
                    + "Open Edit and fix them."
            ])
        }
        let sent = rows.compactMap(\.finishStep)
        guard sent.count == rows.count else {
            throw StepProblems(lines: ["A step has a type this version of the app does not know. Finish in the web app."])
        }
        return sent
    }
}

extension SessionLogStore {
    /// "Start step" or "Next" of the Live Activity, in one step: what the app's button does. Nothing happens
    /// when the current step is not the one the button was drawn for, or there is none after it.
    /// - Returns: whether the log changed.
    @discardableResult
    public func moveShownStep(sessionId: UUID, stepKey: String, now: Date) throws -> Bool {
        try update(sessionId, now: now) { log in
            guard !log.isOver, log.currentStepKey == stepKey else { return false }
            return log.moveStep(.forward, now: now)
        } ?? false
    }
}

/// The texts of the cardio session.
public enum CardioText {
    public static let finishPrompt = "Finish this workout?"
    public static let unsavedSteps =
        "Your step changes are not saved. Press Save in the step editor first, or they are not kept."
    public static let unsavedResults =
        "The results you typed are not saved. Press Save results first, or they are not kept."
    public static let startedElsewhere =
        "This workout was not started on this phone. Changes and notes made for it elsewhere may exist only "
        + "there, and finishing here saves only what is recorded on this phone."
    public static let noSteps =
        "No steps planned. Use the clock above and enter your results below, or add steps."
    public static let resultsSaved = "Results saved."
    public static let resultsUnreachable =
        "The results were not saved because the server could not be reached. Check your connection and try again."
    public static let resultsHint = "Enter what you did, or leave blank. Empty fields are saved as not entered."
}
