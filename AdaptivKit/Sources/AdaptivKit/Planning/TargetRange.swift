import Foundation

// A target is typed as one value or as a range; the server always wants a low and a high.

extension DraftTarget {
    /// One value instead of the same one twice.
    var collapsed: DraftTarget {
        guard low == high, loadedLow?.stored == loadedHigh?.stored else { return self }
        var target = self
        target.high = ""
        target.loadedHigh = nil
        return target
    }

    /// Nil when nothing was typed. One value alone is both the low and the high.
    var filled: DraftTarget? {
        guard metric.value != nil else { return self }
        var target = self
        switch (jsTrim(low).isEmpty, jsTrim(high).isEmpty) {
        case (true, true): return nil
        case (false, true): (target.high, target.loadedHigh) = (low, loadedLow)
        case (true, false): (target.low, target.loadedLow) = (high, loadedHigh)
        case (false, false): break
        }
        return target
    }
}

extension DraftStep {
    fileprivate func mapTargets(_ change: ([DraftTarget]) -> [DraftTarget]) -> DraftStep {
        var step = self
        step.targets = change(targets)
        step.children = children.map { $0.mapTargets(change) }
        return step
    }
}

extension Array where Element == DraftStep {
    /// For the form: "Zone 2", not "Zone 2 to 2".
    public var forEditing: [DraftStep] { map { $0.mapTargets { $0.map(\.collapsed) } } }

    /// For the server: a target left empty is no target.
    public var forSaving: [DraftStep] { map { $0.mapTargets { $0.compactMap(\.filled) } } }
}

extension CardioDraft {
    public var forEditing: CardioDraft { with(steps.forEditing) }
    public var forSaving: CardioDraft { with(steps.forSaving) }

    private func with(_ steps: [DraftStep]) -> CardioDraft {
        var draft = self
        draft.steps = steps
        return draft
    }
}
