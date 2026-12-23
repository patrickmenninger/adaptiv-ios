import Foundation

// The updates of the log. A change that does not apply leaves the log equal to what it was. Times and
// ids are passed in or defaulted.

extension SessionLog {
    public func block(_ blockId: UUID) -> LogBlock? {
        blocks.first { $0.id == blockId }
    }

    public func row(_ blockId: UUID, _ rowKey: UUID) -> LogRow? {
        block(blockId)?.rows.first { $0.key == rowKey }
    }

    private mutating func mapBlock(_ blockId: UUID, _ change: (inout LogBlock) -> Void) {
        for index in blocks.indices where blocks[index].id == blockId { change(&blocks[index]) }
    }

    /// Changes one row, such as a typed value.
    public mutating func patchRow(_ blockId: UUID, _ rowKey: UUID, _ change: (inout LogRow) -> Void) {
        mapBlock(blockId) { block in
            for index in block.rows.indices where block.rows[index].key == rowKey { change(&block.rows[index]) }
        }
    }

    /// Marks a row logged. It does not check the values: `SetLogger` does.
    public mutating func logRow(_ blockId: UUID, _ rowKey: UUID, setId: UUID = UUID(), now: Date) {
        patchRow(blockId, rowKey) { row in
            row.setId = setId
            row.loggedAt = Instant(logging: now)
        }
    }

    /// Back to an open row, its values kept. The rest it started stops.
    public mutating func unlogRow(_ blockId: UUID, _ rowKey: UUID) {
        patchRow(blockId, rowKey) { row in
            row.setId = nil
            row.loggedAt = nil
        }
        if restTimer?.rowKey == rowKey { restTimer = nil }
    }

    public mutating func toggleLogged(_ blockId: UUID, _ rowKey: UUID, setId: UUID = UUID(), now: Date) {
        guard let row = row(blockId, rowKey) else { return }
        if row.loggedAt != nil {
            unlogRow(blockId, rowKey)
        } else {
            logRow(blockId, rowKey, setId: setId, now: now)
        }
    }

    public mutating func addRow(_ blockId: UUID, _ row: LogRow) {
        mapBlock(blockId) { $0.rows.append(row) }
    }

    /// The logger's "add set": the last row's reps and weight.
    public mutating func addExtraRow(_ blockId: UUID, key: UUID = UUID()) {
        let last = block(blockId)?.rows.last
        addRow(blockId, LogRow(key: key, reps: last?.reps ?? "", weight: last?.weight ?? ""))
    }

    public mutating func removeRow(_ blockId: UUID, _ rowKey: UUID) {
        mapBlock(blockId) { $0.rows.removeAll { $0.key == rowKey } }
        if restTimer?.rowKey == rowKey { restTimer = nil }
    }

    /// Appends blocks and renumbers the positions.
    public mutating func addBlocks(_ added: [LogBlock]) {
        blocks = Superset.renumbered(blocks + added)
    }

    /// Removes a block with its rest override and timer; a superset member left alone loses its mark.
    public mutating func removeBlock(_ blockId: UUID) {
        guard let gone = block(blockId) else { return }
        var left = blocks.filter { $0.id != blockId }
        if let superset = gone.supersetId, left.filter({ $0.supersetId == superset }).count < 2 {
            for index in left.indices where left[index].supersetId == superset { left[index].supersetId = nil }
        }
        rest[blockId] = nil
        if restTimer?.blockId == blockId { restTimer = nil }
        blocks = Superset.renumbered(left)
    }

    private func replacementBlock(
        for old: LogBlock, exerciseId: UUID, blockId: UUID, rowKey: UUID, note: String
    ) -> LogBlock {
        LogBlock(
            id: blockId, exerciseId: exerciseId, supersetId: old.supersetId, notes: note,
            rows: [LogRow(key: rowKey)])
    }

    /// Replaces a planned exercise: one `removed_exercise` change naming the replacement, and a new block
    /// right after the old one, which keeps its logged rows. False, and nothing changes, when the block is
    /// unknown, not planned or already removed, or the reason is missing or too long.
    @discardableResult
    public mutating func replacePlannedBlock(
        _ blockId: UUID, with exerciseId: UUID, reason: String, note: String = "", newBlockId: UUID = UUID(),
        rowKey: UUID = UUID(), deviationId: UUID = UUID()
    ) -> Bool {
        guard let index = blocks.firstIndex(where: { $0.id == blockId }),
            let planned = blocks[index].plannedExerciseId,
            let reason = try? DeviationRules.requiredReason(reason),
            !removals.exercises.contains(planned)
        else { return false }
        let new = replacementBlock(
            for: blocks[index], exerciseId: exerciseId, blockId: newBlockId, rowKey: rowKey, note: note)
        blocks.insert(new, at: index + 1)
        blocks = Superset.renumbered(blocks)
        deviations.append(
            LogDeviation(
                id: deviationId, kind: .removedExercise, plannedExerciseId: planned, reason: reason,
                details: [
                    "replaced_by_exercise_id": .string(exerciseId.wire),
                    "replacement_block_id": .string(newBlockId.wire),
                ]))
        return true
    }

    /// Replaces an added exercise; no change is recorded. Without logged sets in place, else the old block
    /// keeps only those and the new one follows it. False for an unknown or planned block.
    @discardableResult
    public mutating func replaceAddedBlock(
        _ blockId: UUID, with exerciseId: UUID, note: String = "", newBlockId: UUID = UUID(), rowKey: UUID = UUID()
    ) -> Bool {
        guard let index = blocks.firstIndex(where: { $0.id == blockId }), blocks[index].plannedExerciseId == nil
        else { return false }
        let new = replacementBlock(
            for: blocks[index], exerciseId: exerciseId, blockId: newBlockId, rowKey: rowKey, note: note)
        let logged = blocks[index].rows.filter(\.isLogged)
        if logged.isEmpty {
            rest[blockId] = nil
            if restTimer?.blockId == blockId { restTimer = nil }
            blocks[index] = new
        } else {
            blocks[index].rows = logged
            blocks.insert(new, at: index + 1)
        }
        blocks = Superset.renumbered(blocks)
        return true
    }

    /// Removes a planned replace: the change and the block it added.
    @discardableResult
    public mutating func undoReplace(_ deviationId: UUID) -> Bool {
        guard let change = deviations.first(where: { $0.id == deviationId }), change.kind == .removedExercise,
            let added = DeviationRules.replacementBlockId(change.details)
        else { return false }
        if let id = UUID(uuidString: added) { removeBlock(id) }
        removeDeviation(deviationId)
        return true
    }

    /// Moves a block one place up (-1) or down (1), a superset as one.
    public mutating func moveBlock(_ blockId: UUID, by direction: Int) {
        blocks = Superset.moveUnit(blocks, blockId, direction)
    }

    public mutating func createSuperset(_ blockIds: [UUID], id: UUID = UUID()) {
        blocks = Superset.group(blocks, blockIds, as: id)
    }

    public mutating func removeFromSuperset(_ blockId: UUID) {
        blocks = Superset.ungroup(blocks, blockId)
    }

    public mutating func addDeviation(_ deviation: LogDeviation) {
        deviations.append(deviation)
    }

    public mutating func removeDeviation(_ id: UUID) {
        deviations.removeAll { $0.id == id }
    }

    /// The note is about the exercise, so every block of the same exercise gets it.
    public mutating func setBlockNote(_ blockId: UUID, _ note: String) {
        guard let exerciseId = block(blockId)?.exerciseId else { return }
        for index in blocks.indices where blocks[index].exerciseId == exerciseId { blocks[index].notes = note }
    }

    /// Sets a block's rest override (clamped; 0 is off), or removes it with nil.
    public mutating func setRest(_ blockId: UUID, seconds: Int?) {
        rest[blockId] = seconds.map { Rest.clamp(Double($0)) }
    }

    // MARK: - Pause and resume

    /// The last local event decides, else the server's status.
    public func isPaused(serverStatus: SessionStatus) -> Bool {
        events.last.map { $0.event == .pause } ?? (serverStatus == .paused)
    }

    /// Unchanged when already paused, so that the events alternate.
    public mutating func pause(now: Date, serverStatus: SessionStatus) {
        if !isPaused(serverStatus: serverStatus) { events.append(LogEvent(event: .pause, at: Instant(logging: now))) }
    }

    public mutating func resume(now: Date, serverStatus: SessionStatus) {
        if isPaused(serverStatus: serverStatus) { events.append(LogEvent(event: .resume, at: Instant(logging: now))) }
    }

    /// The server's start, pause and resume plus this device's. An open interval counts up to `now`, or
    /// not at all when nil.
    public func activeSeconds(_ serverEvents: [SessionEvent], now: Date?) -> Int {
        let server = serverEvents.map { SessionClockEvent(event: $0.event.rawValue, at: $0.at.date) }
        let local = events.map { SessionClockEvent(event: $0.event.rawValue, at: $0.at.date) }
        return SessionClock.activeSeconds(server + local, now: now)
    }
}
