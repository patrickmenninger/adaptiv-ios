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

    /// Adds a step or a repeat at the end.
    @discardableResult
    public mutating func addStep(_ type: StepType) -> UUID {
        let step = DraftStep.blank(type)
        steps.append(step)
        return step.key
    }

    /// Adds a step at the end of a repeat; nil when there is no such repeat.
    @discardableResult
    public mutating func addChild(to repeatKey: UUID) -> UUID? {
        guard let index = steps.firstIndex(where: { $0.key == repeatKey && $0.isRepeat }) else { return nil }
        let step = DraftStep.blank()
        steps[index].children.append(step)
        return step.key
    }

    public mutating func remove(_ key: UUID) {
        guard let place = place(key) else { return }
        if let parent = place.parent {
            steps[parent].children.remove(at: place.index)
        } else {
            steps.remove(at: place.index)
        }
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

    /// The first step of a repeat leaves it upwards, any other downwards; it must not pass a done step.
    public func canMoveOut(_ key: UUID, locked: Set<UUID> = []) -> Bool {
        guard let place = place(key), let parent = place.parent, !locked.contains(key) else { return false }
        let neighbour = place.index == 0 ? parent - 1 : parent + 1
        return !steps.indices.contains(neighbour) || !isFixed(steps[neighbour], locked)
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

    /// Takes a step out of its repeat: the first goes right above the repeat, any other right below.
    public mutating func moveOutOfRepeat(_ key: UUID) {
        guard let place = place(key), let parent = place.parent, steps[parent].isRepeat else { return }
        let step = steps[parent].children.remove(at: place.index)
        steps.insert(step, at: place.index == 0 ? parent : parent + 1)
    }

    /// A save is blocked while a repeat has no steps.
    public var hasEmptyRepeat: Bool {
        steps.contains { $0.isRepeat && $0.children.isEmpty }
    }
}
