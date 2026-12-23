import Foundation

/// Port of `checkTemplateAssignable` (`domain/plan/template.ts`): a stored general workout is checked
/// before it is copied onto days. The server checks again.
public enum TemplateRules {
    public static let emptyRepeatMessage = "This workout has an empty repeat. Edit it before assigning."
    public static let invalidMessage = "This workout is not valid. Edit it before assigning."

    /// Nil when it can be assigned.
    public static func assignRefusal(_ workout: WorkoutDraft, units: Units) -> String? {
        let date = CalendarDate.epoch
        do throws(PlanProblems) {
            switch workout.content {
            case .strength:
                _ = try StrengthDraft(template: workout, units: units, date: date)
                    .template(units: units, names: [:])
            case .cardio(let sport, let steps):
                if steps.contains(where: { $0.isRepeat && $0.children.isEmpty }) { return emptyRepeatMessage }
                // A sport of a newer version is left to the server to judge.
                guard sport.value != nil else { return nil }
                _ = try CardioDraft(template: workout, units: units, date: date)?
                    .template(units: units, names: [:])
            }
        } catch {
            return invalidMessage
        }
        return nil
    }
}
