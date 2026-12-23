import Foundation

// What the logger's change actions record (the handlers of the web app's `logger.tsx`) and how the
// recorded changes read. An action that returns false left the log as it was.

extension SessionLog {
    // MARK: - Actions

    /// Exercises picked during the workout: each is its own block at the end with one empty set. `notes`
    /// holds the latest note of an exercise, by id. The same exercise may be picked more than once.
    public mutating func addExercises(_ added: [LogExercise], notes: [UUID: String] = [:], id: () -> UUID = UUID.init) {
        guard !added.isEmpty else { return }
        remember(added)
        addBlocks(
            added.map { exercise in
                LogBlock(id: id(), exerciseId: exercise.id, notes: notes[exercise.id] ?? "", rows: [LogRow(key: id())])
            })
    }

    /// A planned exercise needs a reason, an added one is replaced without.
    public mutating func replaceExercise(
        _ blockId: UUID, with exercise: LogExercise, reason: String = "", note: String = "", newBlockId: UUID = UUID(),
        rowKey: UUID = UUID(), deviationId: UUID = UUID()
    ) -> Bool {
        guard let old = block(blockId) else { return false }
        let applied =
            old.plannedExerciseId == nil
            ? replaceAddedBlock(blockId, with: exercise.id, note: note, newBlockId: newBlockId, rowKey: rowKey)
            : replacePlannedBlock(
                blockId, with: exercise.id, reason: reason, note: note, newBlockId: newBlockId, rowKey: rowKey,
                deviationId: deviationId)
        if applied { remember([exercise]) }
        return applied
    }

    /// Takes an added exercise out, with what was logged for it. A planned one is not removed this way.
    public mutating func removeAddedBlock(_ blockId: UUID) -> Bool {
        guard let old = block(blockId), old.plannedExerciseId == nil else { return false }
        removeBlock(blockId)
        return true
    }

    /// Records that a planned exercise was left out. Its block and logged sets stay.
    public mutating func removePlannedExercise(_ blockId: UUID, reason: String, deviationId: UUID = UUID()) -> Bool {
        guard let planned = block(blockId)?.plannedExerciseId, !removals.exercises.contains(planned),
            let reason = try? DeviationRules.requiredReason(reason)
        else { return false }
        addDeviation(
            LogDeviation(id: deviationId, kind: .removedExercise, plannedExerciseId: planned, reason: reason))
        return true
    }

    /// Records that a planned set was left out; a logged one is unticked, since the removal replaces it.
    public mutating func removePlannedSet(
        _ blockId: UUID, _ rowKey: UUID, reason: String, deviationId: UUID = UUID()
    ) -> Bool {
        guard let block = block(blockId), let planned = row(blockId, rowKey)?.plannedSetId,
            !removals.sets.contains(planned), let reason = try? DeviationRules.requiredReason(reason)
        else { return false }
        SetLogger.unlogSet(&self, blockId: blockId, rowKey: rowKey)
        addDeviation(
            LogDeviation(
                id: deviationId, kind: .removedSet, plannedExerciseId: block.plannedExerciseId,
                plannedSetId: planned, reason: reason))
        return true
    }

    /// A note about a change from the plan, for one planned exercise or the whole workout.
    public mutating func noteChange(
        _ kind: DeviationKind, plannedExerciseId: UUID?, text: String, deviationId: UUID = UUID()
    ) -> Bool {
        guard DeviationKind.noteKinds.contains(kind), let text = try? DeviationRules.requiredNote(text) else {
            return false
        }
        addDeviation(LogDeviation(id: deviationId, kind: kind, plannedExerciseId: plannedExerciseId, reason: text))
        return true
    }

    // MARK: - What the cards show

    public func exerciseName(_ exerciseId: UUID) -> String {
        exercise(exerciseId)?.name ?? "Unknown exercise"
    }

    /// The name with the number of a repeated exercise.
    public func blockName(_ blockId: UUID) -> String {
        guard let block = block(blockId) else { return "Unknown exercise" }
        return SessionBlocks.label(
            exerciseName(block.exerciseId), occurrence: SessionBlocks.occurrenceNumbers(blocks)[blockId] ?? 1)
    }

    /// The change that removed or replaced this planned exercise.
    public func removal(of block: LogBlock) -> LogDeviation? {
        guard let planned = block.plannedExerciseId else { return nil }
        return deviations.last { $0.kind == .removedExercise && $0.plannedExerciseId == planned }
    }

    public func removal(ofSet plannedSetId: UUID?) -> LogDeviation? {
        guard let plannedSetId else { return nil }
        return deviations.last { $0.kind == .removedSet && $0.plannedSetId == plannedSetId }
    }

    /// The name of what replaced the exercise; nil when the change is not a replacement.
    public func replacementName(_ change: LogDeviation) -> String? {
        guard change.kind == .removedExercise, let id = DeviationRules.replacedBy(change.details) else { return nil }
        return UUID(uuidString: id).flatMap { exercise($0)?.name } ?? "another exercise"
    }

    /// The block a replacement added, while it is there.
    public func replacementBlock(_ change: LogDeviation) -> LogBlock? {
        DeviationRules.replacementBlockId(change.details).flatMap { UUID(uuidString: $0) }.flatMap { block($0) }
    }

    public func replacementLoggedSets(_ change: LogDeviation) -> Int {
        replacementBlock(change)?.rows.filter(\.isLogged).count ?? 0
    }

    /// For a replacement block, the name of the planned exercise it stands in for.
    public func replacedName(by blockId: UUID) -> String? {
        for change in deviations where change.kind == .removedExercise && replacementBlock(change)?.id == blockId {
            if let old = blocks.first(where: {
                $0.plannedExerciseId != nil && $0.plannedExerciseId == change.plannedExerciseId
            }) {
                return blockName(old.id)
            }
        }
        return nil
    }

    // MARK: - The list of changes

    /// "Squat · set 2": what a change is about; nil for the whole workout.
    public func targetText(_ change: LogDeviation) -> String? {
        let block = blocks.first { block in
            guard block.plannedExerciseId != nil else { return false }
            if let set = change.plannedSetId { return block.rows.contains { $0.plannedSetId == set } }
            return block.plannedExerciseId == change.plannedExerciseId
        }
        guard let block else { return nil }
        let name = exerciseName(block.exerciseId)
        guard let set = change.plannedSetId, let index = block.rows.firstIndex(where: { $0.plannedSetId == set }) else {
            return name
        }
        return "\(name) · set \(index + 1)"
    }

    public var changes: [LogChange] {
        deviations.map { change in
            let replacement = replacementName(change)
            return LogChange(
                id: change.id,
                title: replacement == nil
                    ? SessionText.deviationLabel(.known(change.kind)) : "Replaced exercise",
                target: targetText(change), replacement: replacement, reason: change.reason,
                replacementLoggedSets: replacement == nil ? 0 : replacementLoggedSets(change))
        }
    }
}

/// One line of "Changes from the plan".
public struct LogChange: Sendable, Equatable, Identifiable {
    public let id: UUID
    public let title: String
    public let target: String?
    /// The new exercise of a replacement; nil for any other change.
    public let replacement: String?
    public let reason: String?
    /// Logged sets that undoing the replacement would remove.
    public let replacementLoggedSets: Int
    /// Changes to cardio steps are read only.
    public var canDelete = true

    public var isReplacement: Bool { replacement != nil }

    /// "Removed set · Squat · set 2".
    public var headline: String {
        [title, target].compactMap { $0 }.joined(separator: " · ") + (replacement.map { " → \($0)" } ?? "")
    }
}
