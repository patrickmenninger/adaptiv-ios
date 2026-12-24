import Foundation

// Port of `domain/plan/step-list.ts` and the repeat moves of `cardio-builder.ts`, by the step's key.
// `locked` are the done steps of a running session, which never move and which nothing unlocked may end
// up above; the builder has none.

/// Where the step is: a top-level step, or the child of the repeat at `parent`.
private struct StepPlace {
    var parent: Int?
    var index: Int
}

public enum RepeatDirection: Sendable, Equatable {
    case above, below
}

extension CardioDraft {
    private func place(_ key: UUID) -> StepPlace? {
        for (index, step) in steps.enumerated() {
            if step.key == key { return StepPlace(parent: nil, index: index) }
            if let child = step.children.firstIndex(where: { $0.key == key }) {
                return StepPlace(parent: index, index: child)
            }
        }
        return nil
    }

    public func step(_ key: UUID) -> DraftStep? {
        place(key).map { place in
            place.parent.map { steps[$0].children[place.index] } ?? steps[place.index]
        }
    }

    /// Replaces the step with the same key; nothing when it is gone.
    public mutating func update(_ step: DraftStep) {
        guard let place = place(step.key) else { return }
        if let parent = place.parent {
            steps[parent].children[place.index] = step
        } else {
            steps[place.index] = step
        }
    }

    /// What a sport's efforts are aimed at.
    public static func mainMetric(_ sport: Sport) -> TargetMetric {
        switch sport {
        case .run, .swim: .paceSPerKm
        case .bike: .powerW
        case .other: .hrZone
        }
    }

    /// A step as "Add a step" adds it: an effort with the sport's own target still to fill in, a repeat
    /// with an effort and a recovery.
    public func newStep(_ type: StepType) -> DraftStep {
        if type == .repeat {
            return DraftStep(stepType: .known(.repeat), repeatCount: "3", children: [newStep(.active), newStep(.recovery)])
        }
        let metric = type == .active ? Self.mainMetric(sport) : .hrZone
        return DraftStep(stepType: .known(type), targets: type == .rest ? [] : [DraftTarget(metric: .known(metric))])
    }

    /// Adds a step or a repeat at the end, or a step at the end of the repeat `key`.
    @discardableResult
    public mutating func add(_ type: StepType, toRepeat key: UUID? = nil) -> UUID? {
        let step = newStep(type)
        if let key {
            guard type != .repeat, let index = steps.firstIndex(where: { $0.key == key && $0.isRepeat }) else {
                return nil
            }
            steps[index].children.append(step)
        } else {
            steps.append(step)
        }
        return step.key
    }

    /// A copy right below, as a new row.
    public mutating func duplicate(_ key: UUID) {
        guard let place = place(key), let step = step(key) else { return }
        func copy(_ step: DraftStep) -> DraftStep {
            var copy = step
            copy.key = UUID()
            copy.rowId = nil
            copy.children = step.children.map(copy(_:))
            copy.targets = step.targets.map {
                var target = $0
                target.key = UUID()
                return target
            }
            return copy
        }
        if let parent = place.parent {
            steps[parent].children.insert(copy(step), at: place.index + 1)
        } else {
            steps.insert(copy(step), at: place.index + 1)
        }
    }

    /// A repeat goes with its last step.
    public mutating func remove(_ key: UUID) {
        guard let place = place(key) else { return }
        guard let parent = place.parent else {
            steps.remove(at: place.index)
            return
        }
        steps[parent].children.remove(at: place.index)
        if steps[parent].children.isEmpty { steps.remove(at: parent) }
    }

    /// Locked itself, or a repeat holding a locked step.
    private func isFixed(_ step: DraftStep, _ locked: Set<UUID>) -> Bool {
        locked.contains(step.key) || step.children.contains { locked.contains($0.key) }
    }

    public func canMove(_ key: UUID, by offset: Int, locked: Set<UUID> = []) -> Bool {
        guard let place = place(key) else { return false }
        let list = place.parent.map { steps[$0].children } ?? steps
        let other = place.index + offset
        guard list.indices.contains(other) else { return false }
        return !isFixed(list[place.index], locked) && !isFixed(list[other], locked)
    }

    public func canRemove(_ key: UUID, locked: Set<UUID> = []) -> Bool {
        guard let step = step(key) else { return false }
        return !isFixed(step, locked)
    }

    /// Whether "Move up" (-1) or "Move down" (1) does something: past the edge of a repeat a step leaves
    /// it, and onto a repeat it joins it. Nothing passes a done step.
    public func canShift(_ key: UUID, by offset: Int, locked: Set<UUID> = []) -> Bool {
        guard let place = place(key), !locked.contains(key) else { return false }
        if let parent = place.parent {
            if steps[parent].children.indices.contains(place.index + offset) {
                return canMove(key, by: offset, locked: locked)
            }
            let neighbour = parent + offset
            return !steps.indices.contains(neighbour) || !isFixed(steps[neighbour], locked)
        }
        let repeats = repeatsNextTo(key, locked: locked)
        if joinsRepeat(at: place.index, by: offset) { return offset < 0 ? repeats.above : repeats.below }
        return canMove(key, by: offset, locked: locked)
    }

    private func joinsRepeat(at index: Int, by offset: Int) -> Bool {
        steps.indices.contains(index + offset) && steps[index + offset].isRepeat && !steps[index].isRepeat
    }

    public mutating func shift(_ key: UUID, by offset: Int) {
        guard canShift(key, by: offset), let place = place(key) else { return }
        guard let parent = place.parent else {
            if joinsRepeat(at: place.index, by: offset) {
                moveIntoRepeat(key, offset < 0 ? .above : .below)
            } else {
                move(key, by: offset)
            }
            return
        }
        if steps[parent].children.indices.contains(place.index + offset) {
            move(key, by: offset)
            return
        }
        let step = steps[parent].children.remove(at: place.index)
        steps.insert(step, at: offset < 0 ? parent : parent + 1)
        steps.removeAll { $0.isRepeat && $0.children.isEmpty }
    }

    /// Moves a step one place up (-1) or down (1) within its list; nothing at either end.
    public mutating func move(_ key: UUID, by offset: Int) {
        guard canMove(key, by: offset), let place = place(key) else { return }
        if let parent = place.parent {
            steps[parent].children.swapAt(place.index, place.index + offset)
        } else {
            steps.swapAt(place.index, place.index + offset)
        }
    }

    /// Which repeat next to a top-level step it can join.
    public func repeatsNextTo(_ key: UUID, locked: Set<UUID> = []) -> (above: Bool, below: Bool) {
        guard let place = place(key), place.parent == nil, !steps[place.index].isRepeat,
            !locked.contains(key)
        else { return (false, false) }
        let index = place.index
        return (
            index > 0 && steps[index - 1].isRepeat && !locked.contains(steps[index - 1].key),
            index + 1 < steps.count && steps[index + 1].isRepeat && !isFixed(steps[index + 1], locked))
    }

    /// Into the repeat above as its last step, or into the one below as its first.
    public mutating func moveIntoRepeat(_ key: UUID, _ direction: RepeatDirection) {
        let targets = repeatsNextTo(key)
        guard direction == .above ? targets.above : targets.below, let index = place(key)?.index else { return }
        let step = steps.remove(at: index)
        if direction == .above {
            steps[index - 1].children.append(step)
        } else {
            steps[index].children.insert(step, at: 0)
        }
    }

    /// A save is blocked while a repeat has no steps.
    public var hasEmptyRepeat: Bool {
        steps.contains { $0.isRepeat && $0.children.isEmpty }
    }
}

extension Array where Element == DraftStep {
    /// The exercise of one step, also within a repeat.
    public func choosing(_ exerciseId: UUID, for key: UUID) -> [DraftStep] {
        map { step in
            var step = step
            if step.key == key { step.exerciseId = exerciseId }
            step.children = step.children.choosing(exerciseId, for: key)
            return step
        }
    }
}
