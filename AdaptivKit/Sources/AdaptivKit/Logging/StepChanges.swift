import Foundation

// What one round of editing the steps changed: `stepRoundDeviations`, `needsReason` and `isStepChange`
// of `domain/sessions/step-edits.ts`. Untouched values come from the draft's loaded values, so a change
// is only what was changed, and `from` is the plan's exact number.

extension SessionSteps {
    private struct Flat {
        let step: DraftStep
        let id: String
        let parent: String?
        /// Its place in the depth-first order.
        let flat: Int
    }

    private static func flatten(_ steps: [DraftStep]) -> [Flat] {
        var out: [Flat] = []
        for step in steps {
            out.append(Flat(step: step, id: step.stepId, parent: nil, flat: out.count))
            for child in step.children {
                out.append(Flat(step: child, id: child.stepId, parent: step.stepId, flat: out.count))
            }
        }
        return out
    }

    /// One step's values as the server would store them.
    private struct Stored {
        let type: String
        let repeatCount: Double?
        let durationS: Double?
        let distanceM: Double?
        let targets: [JSONValue]
        let notes: String?
        let exerciseId: UUID?

        var fields: [(name: String, value: JSONValue)] {
            [
                ("step_type", .string(type)), ("repeat_count", SessionSteps.json(repeatCount)),
                ("duration_s", SessionSteps.json(durationS)), ("distance_m", SessionSteps.json(distanceM)),
                ("targets", .array(targets)), ("notes", notes.map(JSONValue.string) ?? .null),
                ("exercise_id", exerciseId.map { .string($0.wire) } ?? .null),
            ]
        }

        var brief: JSONValue {
            .object([
                "step_type": .string(type), "duration_s": SessionSteps.json(durationS),
                "distance_m": SessionSteps.json(distanceM),
            ])
        }
    }

    /// A number as it reads back from the log file.
    static func json(_ value: Double?) -> JSONValue {
        guard let value, value.isFinite else { return .null }
        if value == value.rounded(), abs(value) < 1e15 { return .int(Int(value)) }
        return .double(value)
    }

    private static func stored(_ step: DraftStep, sport: String?, units: Units) -> Stored {
        let draft = CardioDraft(
            details: PlanDetails(title: "session", date: .epoch),
            sport: self.sport(sport))
        let payload = draft.payload(step, units: units, isChild: false)
        func number(_ value: PlanNumber) -> Double? {
            if case .number(let number) = value { number } else { nil }
        }
        let notes = payload.notes.map(jsTrim).flatMap { $0.isEmpty ? nil : $0 }
        return Stored(
            type: payload.stepType.rawValue, repeatCount: number(payload.repeatCount),
            durationS: number(payload.durationS), distanceM: number(payload.distanceM),
            targets: payload.targets.map { target in
                .object([
                    "metric": .string(target.metric.rawValue), "low": json(number(target.low)),
                    "high": json(number(target.high)),
                ])
            }, notes: notes, exerciseId: payload.exerciseId)
    }

    /// Indices of `sequence` that are not in its first longest increasing subsequence.
    private static func outOfOrder(_ sequence: [Int]) -> Set<Int> {
        var length = [Int](repeating: 1, count: sequence.count)
        var previous = [Int](repeating: -1, count: sequence.count)
        var best = -1
        for i in sequence.indices {
            for j in 0..<i where sequence[j] < sequence[i] && length[j] + 1 > length[i] {
                length[i] = length[j] + 1
                previous[i] = j
            }
            if best < 0 || length[i] > length[best] { best = i }
        }
        var keep: Set<Int> = []
        var index = best
        while index >= 0 {
            keep.insert(index)
            index = previous[index]
        }
        return Set(sequence.indices.filter { !keep.contains($0) })
    }

    /// The changes of one round: removed, then moved and edited (in the new order), then added. A step
    /// added during the session records nothing when it is changed or removed again.
    public static func deviations(
        before: [DraftStep], after: [DraftStep], reason: String?, sport: String?, units: Units,
        planned: Set<String>, newId: () -> UUID = UUID.init
    ) -> [LogDeviation] {
        let old = flatten(before)
        let new = flatten(after)
        let oldById = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let newById = Dictionary(new.map { ($0.id, $0) }, uniquingKeysWith: { _, last in last })
        let why = reason.map(jsTrim).flatMap { $0.isEmpty ? nil : $0 }
        /// A planned step: one the plan has, so that a step added in an earlier round stays one added.
        func plannedId(_ step: DraftStep) -> UUID? {
            step.rowId.flatMap { planned.contains($0.wire) ? $0 : nil }
        }
        func change(_ kind: DeviationKind, _ step: UUID?, _ details: [String: JSONValue]) -> LogDeviation {
            LogDeviation(id: newId(), kind: kind, plannedCardioStepId: step, reason: why, details: details)
        }
        var out: [LogDeviation] = []

        for item in old {
            guard let id = plannedId(item.step), newById[item.id] == nil else { continue }
            if let parent = item.parent, oldById[parent].flatMap({ plannedId($0.step) }) != nil,
                newById[parent] == nil
            {
                continue
            }
            out.append(
                change(
                    .other, id,
                    [
                        "change": .string("removed_step"),
                        "step": stored(item.step, sport: sport, units: units).brief,
                    ]))
        }

        // The order within each parent, among the steps that stayed there.
        let stayed = new.filter { item in oldById[item.id].map { $0.parent == item.parent } ?? false }
        var moved = Set(
            new.filter { item in oldById[item.id].map { $0.parent != item.parent } ?? false }.map(\.id))
        for parent in Set(stayed.map(\.parent)) {
            let group = stayed.filter { $0.parent == parent }
                .sorted { (oldById[$0.id]?.flat ?? 0) < (oldById[$1.id]?.flat ?? 0) }
            let afterOrder = group.sorted { $0.flat < $1.flat }
            let sequence = group.map { item in afterOrder.firstIndex { $0.id == item.id } ?? 0 }
            for index in outOfOrder(sequence) { moved.insert(group[index].id) }
        }

        for item in new {
            guard let was = oldById[item.id], let id = plannedId(item.step) else { continue }
            let from = stored(was.step, sport: sport, units: units)
            let now = stored(item.step, sport: sport, units: units)
            if moved.contains(item.id) {
                out.append(
                    change(
                        .other, id,
                        [
                            "change": .string("moved_step"), "step": from.brief,
                            "from_position": .int(was.flat), "to_position": .int(item.flat),
                        ]))
            }
            var fields: [String: JSONValue] = [:]
            for (old, new) in zip(from.fields, now.fields) where old.value != new.value {
                fields[old.name] = .object(["from": old.value, "to": new.value])
            }
            if fields.isEmpty { continue }
            var shorter = false
            if fields.count == 1, fields["duration_s"] != nil, let a = from.durationS, let b = now.durationS {
                shorter = b < a
            }
            out.append(
                change(
                    shorter ? .shortenedDuration : .other, id,
                    ["change": .string("edited_step"), "step": from.brief, "fields": .object(fields)]))
        }

        for item in new where plannedId(item.step) == nil && oldById[item.id] == nil {
            let now = stored(item.step, sport: sport, units: units)
            out.append(
                change(
                    .other, nil,
                    [
                        "change": .string("added_step"),
                        "step": .object([
                            "step_type": .string(now.type), "duration_s": json(now.durationS),
                            "distance_m": json(now.distanceM), "repeat_count": json(now.repeatCount),
                        ]),
                    ]))
        }
        return out
    }

    /// The round needs a reason: a planned step was removed, moved or changed.
    public static func needsReason(before: [DraftStep], after: [DraftStep], planned: Set<String>) -> Bool {
        // Units only scale values one to one, so any unit detects the same changes; "other" keeps exercises.
        deviations(
            before: before, after: after, reason: nil, sport: "other",
            units: Units(weight: .kg, distance: .km, pace: .km), planned: planned
        ).contains { $0.plannedCardioStepId != nil }
    }

    private static let stepChanges: Set<String> = ["removed_step", "edited_step", "moved_step", "added_step"]

    /// The details are a change to a step, shown read only.
    public static func isStepChange(_ details: [String: JSONValue]) -> Bool {
        details["change"]?.stringValue.map(stepChanges.contains) ?? false
    }
}

extension SessionText {
    /// `describeStepChange` for a change as the log holds it.
    public static func describeStepChange(
        _ details: [String: JSONValue], distanceUnit: DistanceUnit, paceUnit: PaceUnit, sport: String?
    ) -> String? {
        guard let data = try? JSONEncoder().encode(details),
            let decoded = try? JSONDecoder().decode(DeviationDetails.self, from: data)
        else { return nil }
        return describeStepChange(decoded, distanceUnit: distanceUnit, paceUnit: paceUnit, sport: sport)
    }
}
