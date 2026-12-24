import Foundation

// The rules around the one write that sends a log (`finishLocal` of the web app's session controls).

public enum SessionFinish {
    /// The web app's sentence for a finish that could not be made or may be repeated.
    public static let retryMessage =
        "Couldn't finish — no connection. Your workout is kept on this phone. Try again."

    /// Why nothing is sent.
    public struct Refusal: Error, Sendable, Equatable {
        public let message: String
    }

    /// The body to send. A log the server would refuse is named here, by exercise and set.
    public static func body(_ log: SessionLog, outcome: FinishOutcome, reason: String? = nil) throws(Refusal)
        -> FinishBody
    {
        var sent: String?
        if outcome == .incomplete {
            do {
                sent = try DeviationRules.requiredReason(reason ?? "")
            } catch {
                throw Refusal(message: error.message)
            }
        }
        var steps: [FinishStep]?
        if log.info?.isStrength != true {
            do {
                steps = try log.finishSteps()
            } catch {
                throw Refusal(message: error.lines.joined(separator: " "))
            }
        }
        let finish = log.finishLog(steps: steps)
        if let message = refusal(finish, of: log) { throw Refusal(message: message) }
        return FinishBody(outcome: outcome, reason: sent, log: finish)
    }

    /// `FinishCheck`'s first problem, with a set counted as its card shows it and not among the logged ones.
    private static func refusal(_ finish: FinishLog, of log: SessionLog) -> String? {
        guard let problem = FinishCheck.problems(finish).first else { return nil }
        var path = problem.path
        if path.count == 5, path[0] == .key("blocks"), case .index(let block) = path[1], path[2] == .key("sets"),
            case .index(let set) = path[3], log.blocks.indices.contains(block)
        {
            let logged = log.blocks[block].rows.indices.filter { log.blocks[block].rows[$0].isLogged }
            if logged.indices.contains(set) { path[3] = .index(logged[set]) }
        }
        let state = LoggerState(log)
        return FinishCheck.describe(FinishProblem(path: path), unit: log.unit) { index in
            log.blocks.indices.contains(index) ? state.name(of: log.blocks[index]) : nil
        }
    }

    /// What a failed finish says. The log is kept whatever the reason.
    public static func failureMessage(_ failure: WriteFailure) -> String {
        switch failure {
        case .notSent(.some(.encoding)): failure.userFacingError.message
        case .notSent, .uncertain: retryMessage
        case .refused(let message, _, _):
            message ?? "The server did not accept the workout. It is kept on this phone."
        case .conflict: failure.userFacingError.message
        case .gone: "This workout no longer exists on the server. What you logged is kept on this phone."
        case .signedOut: "You were signed out. Your workout is kept on this phone. Sign in again."
        }
    }

    /// A finished session answers with its stored status and writes nothing: another status than the one
    /// sent means that this log was not stored. Nil when they agree.
    public static func alreadyFinished(sent: FinishOutcome, stored: ServerValue<SessionStatus>) -> String? {
        if stored.rawValue == sent.rawValue { return nil }
        return "This workout had already been finished as \(stored.rawValue), so what you logged here "
            + "was not saved."
    }
}

/// A log left on this device for a session that is no longer running.
public enum LeftoverLog {
    /// Whether everything on this device is in the finished session, such as after a finish whose answer
    /// got lost.
    public static func isSaved(_ log: SessionLog, in view: FinishedStrengthView) -> Bool {
        func text(_ value: String?) -> String { jsTrim(value ?? "") }
        let stored = Set(view.sets.map(\.id))
        let logged = log.blocks.flatMap(\.rows).compactMap(\.setId)
        guard logged.allSatisfy(stored.contains) else { return false }
        guard Set(log.deviations.map(\.id)).isSubset(of: view.deviations.map(\.id)) else { return false }
        var mine = log.notes
        mine.notes = text(mine.notes)
        var theirs = SessionNotesInput(view.session)
        theirs.notes = text(theirs.notes)
        guard mine == theirs else { return false }
        return log.blocks.allSatisfy { block in
            text(block.notes) == text(view.blocks.first { $0.id == block.id }?.notes)
        }
    }

    /// The same for a cardio session: its changes, notes, pauses and edited steps.
    public static func isSaved(_ log: SessionLog, in view: FinishedCardioView) -> Bool {
        func text(_ value: String?) -> String { jsTrim(value ?? "") }
        guard Set(log.deviations.map(\.id)).isSubset(of: view.deviations.map(\.id)) else { return false }
        var mine = log.notes
        mine.notes = text(mine.notes)
        var theirs = SessionNotesInput(view.session)
        theirs.notes = text(theirs.notes)
        guard mine == theirs, !log.stepsUnreadable else { return false }
        if !log.events.isEmpty {
            // The view lists no pauses; the active time shows whether they were stored.
            guard let ended = view.session.endedAt, let active = view.session.activeDurationS,
                abs(log.elapsedSeconds(now: ended.date) - active) <= 2
            else { return false }
        }
        guard log.steps != nil else { return true }
        guard view.doneSteps.edited, let rows = log.editedRows, rows.count == view.doneSteps.steps.count
        else { return false }
        let stored = Dictionary(view.doneSteps.steps.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return rows.allSatisfy { row in
            guard let step = stored[row.id] else { return false }
            let sameDistance =
                switch (row.distanceM, step.distanceM) {
                case (nil, nil): true
                case (let a?, let b?): abs(a - b) < 0.05
                default: false
                }
            return sameDistance && row.parentStepId == step.parentStepId && row.stepType == step.stepType
                && row.repeatCount == step.repeatCount && row.durationS == step.durationS
                && row.targets == step.targets && text(row.notes) == text(step.notes)
                && row.exerciseId == step.exerciseId
                && (step.position == nil || step.position == row.position)
        }
    }

    /// The finished session could not be read, so nothing is known about what it holds.
    public static let unchecked =
        "Could not check that the server has everything logged on this phone. It is still stored here."

    public static func message(_ log: SessionLog) -> String {
        if log.info?.isStrength == false {
            return "This workout is no longer running. Changes, notes or pauses recorded on this phone may not "
                + "be in it. They are still stored here."
        }
        let sets = log.blocks.flatMap(\.rows).filter(\.isLogged).count
        let what =
            switch sets {
            case 0: "Notes or changes made on this phone"
            case 1: "1 set logged on this phone"
            default: "\(sets) sets logged on this phone"
            }
        let stored = sets == 1 ? "It is" : "They are"
        return "This workout is no longer running. \(what) may not be in it. \(stored) still stored here."
    }
}
