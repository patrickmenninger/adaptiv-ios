import Foundation

/// An answer as typed or picked: text for a number, date, text or single choice; a list for a multiple choice.
public enum PlanRaw: Sendable, Equatable {
    case text(String)
    case list([String])
}

/// The web app's `validateAnswers`, with its messages.
public enum PlanAnswerRules {
    /// What the web app's server says about a required text or date that was left out.
    public static let missingText = "Invalid input: expected string, received undefined"

    public struct Result: Sendable, Equatable {
        /// What would be sent; only meaningful without errors.
        public let answers: [String: AnswerValue]
        /// The first message of each refused question.
        public let errors: [String: String]
    }

    public static func isVisible(_ question: PlanQuestion, _ values: [String: PlanRaw]) -> Bool {
        guard let condition = question.showIf else { return true }
        return values[condition.question] == .text(condition.equals)
    }

    /// Required only when shown, hidden answers and unknown keys dropped, a blank is unanswered.
    public static func validate(_ type: GoalType, _ raw: [String: PlanRaw], today: CalendarDate) -> Result {
        var answers: [String: AnswerValue] = [:]
        var errors: [String: String] = [:]
        for question in Questionnaire.questions(for: type) {
            if let condition = question.showIf, answers[condition.question] != .string(condition.equals) { continue }
            switch check(question, raw[question.id], today: today) {
            case .success(let value): if let value { answers[question.id] = value }
            case .failure(let problem): errors[question.id] = problem.message
            }
        }
        return Result(answers: answers, errors: errors)
    }

    private struct Problem: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    /// Nil: unanswered.
    private static func check(
        _ question: PlanQuestion, _ raw: PlanRaw?, today: CalendarDate
    ) -> Swift.Result<AnswerValue?, Problem> {
        if case .multi(let options) = question.kind {
            guard case .list(let picked)? = raw, !picked.isEmpty else {
                return question.required ? .failure(Problem("Choose at least one")) : .success(nil)
            }
            let allowed = options.map(\.value)
            guard picked.allSatisfy(allowed.contains) else {
                let list = allowed.map { "\"\($0)\"" }.joined(separator: "|")
                return .failure(Problem("Invalid option: expected one of \(list)"))
            }
            var seen: Set<String> = []
            return .success(.list(picked.filter { seen.insert($0).inserted }))
        }

        var typed: String?
        if case .text(let text)? = raw, !jsTrim(text).isEmpty { typed = text }
        guard let text = typed else {
            guard question.required else { return .success(nil) }
            if case .single = question.kind { return .failure(Problem("Choose an option")) }
            if case .number = question.kind { return .failure(Problem("Enter a number")) }
            return .failure(Problem(missingText))
        }

        switch question.kind {
        case .number(_, let min, let max, let increment):
            // A decimal comma, as the goal form takes it.
            guard let value = Double(jsTrim(text).replacingOccurrences(of: ",", with: ".")), value.isFinite else {
                return .failure(Problem("Enter a number"))
            }
            if value < min { return .failure(Problem("At least \(JSNumber.string(min))")) }
            if value > max { return .failure(Problem("At most \(JSNumber.string(max))")) }
            if increment == 1, value != value.rounded() { return .failure(Problem("Enter a whole number")) }
            return .success(.number(value))
        case .single(let options):
            guard options.contains(where: { $0.value == text }) else { return .failure(Problem("Choose an option")) }
            return .success(.string(text))
        case .date(let future):
            guard let date = CalendarDate(text) else { return .failure(Problem("Enter a valid date")) }
            if future, date <= today { return .failure(Problem("Must be a future date")) }
            return .success(.string(text))
        case .text(let maxLength):
            let trimmed = jsTrim(text)
            // The web app's check counts code points.
            if trimmed.unicodeScalars.count > maxLength { return .failure(Problem("At most \(maxLength) characters")) }
            return .success(.string(trimmed))
        case .multi:
            return .success(nil)
        }
    }
}

/// What the plan-request screen holds: the web app's `plan-form.tsx`. Kept in memory only.
public struct PlanRequestForm: Sendable, Equatable {
    public static let title = "Plan with your coach"
    public static let subtitle = "A few questions so your coach can build a plan that fits your life."
    public static let closedText = "Plans can only be requested for an open goal."
    public static let openText = "A plan request is already open for this goal."
    public static let unknownText = "This version of the app can't show this. Update the app to plan with your coach."
    /// Other questions than this build knows: no form.
    public static let unsupportedText =
        "Your coach's questions have changed. Update the app to plan with your coach."
    /// What a browser says about a required field.
    public static let requiredText = "Please fill out this field."
    public static let sendLabel = "Send to my coach"
    public static let sendingLabel = "Sending…"
    public static let notSent = "The plan request was not sent."

    public let goalType: GoalType
    public let goalName: String
    public let startDate: CalendarDate?
    public let targetDate: CalendarDate?
    public let today: CalendarDate
    /// The earliest event date to offer.
    public let minEventDate: CalendarDate
    private let initial: [String: PlanRaw]
    public private(set) var values: [String: PlanRaw]

    /// Nil for another version of the questionnaire or a goal type this build does not know.
    public init?(_ form: PlanRequestViewData.Form) {
        guard form.questionnaireVersion == Questionnaire.version, let type = form.goal.goalType.value else {
            return nil
        }
        goalType = type
        goalName = form.goal.name
        startDate = form.goal.startDate
        targetDate = form.goal.targetDate
        today = form.today
        minEventDate = form.minEventDate
        var values: [String: PlanRaw] = [:]
        for question in Questionnaire.questions(for: type) {
            values[question.id] = Self.prefilled(question, form.initial[question.id])
        }
        initial = values
        self.values = values
    }

    /// What the web app's input would show of a starting answer.
    private static func prefilled(_ question: PlanQuestion, _ value: AnswerValue?) -> PlanRaw? {
        guard let value else { return nil }
        let texts: [String] =
            switch value {
            case .string(let text): [text]
            case .number(let number): [JSNumber.string(number)]
            case .list(let items): items
            }
        switch question.kind {
        case .single(let options):
            return options.first { texts.contains($0.value) }.map { PlanRaw.text($0.value) }
        case .multi(let options):
            let picked = options.map(\.value).filter(texts.contains)
            return picked.isEmpty ? nil : .list(picked)
        case .number:
            if case .list = value { return nil }
            return texts.first.flatMap { Double($0) == nil ? nil : PlanRaw.text($0) }
        case .date:
            guard case .string(let text) = value, CalendarDate(text) != nil else { return nil }
            return .text(text)
        case .text:
            guard case .string(let text) = value else { return nil }
            return .text(text)
        }
    }

    // MARK: - Reading

    public var stepCount: Int { Questionnaire.steps(for: goalType).count }

    public func stepTitle(_ index: Int) -> String {
        Questionnaire.steps(for: goalType)[index].step.title
    }

    /// The questions of a step that are shown now.
    public func questions(step index: Int) -> [PlanQuestion] {
        Questionnaire.steps(for: goalType)[index].questions.filter { PlanAnswerRules.isVisible($0, values) }
    }

    public func text(_ id: String) -> String {
        if case .text(let text)? = values[id] { text } else { "" }
    }

    public func isPicked(_ value: String, _ id: String) -> Bool {
        switch values[id] {
        case .text(let text)?: text == value
        case .list(let items)?: items.contains(value)
        case nil: false
        }
    }

    /// The day in a date question, if it holds one.
    public func date(_ id: String) -> CalendarDate? { CalendarDate(text(id)) }

    public var hasChanges: Bool { values != initial }

    /// Said under the event date when it is not the goal's target date.
    public var eventDateNote: String? {
        guard values["target_mode"] == .text("event"), let targetDate, !text("event_date").isEmpty,
            text("event_date") != targetDate.description
        else { return nil }
        let day = DateText.formatCalendarDate(targetDate.description)
        return "This differs from your goal's target date (\(day)). "
            + "Your goal is not changed; your coach sees both dates."
    }

    // MARK: - Typing

    /// Empty text removes the answer.
    public mutating func set(_ text: String, for id: String) {
        values[id] = text.isEmpty ? nil : .text(text)
        resetHidden()
    }

    /// Ticks or clears one option of a multiple choice.
    public mutating func toggle(_ value: String, for id: String) {
        var items: [String] = []
        if case .list(let picked)? = values[id] { items = picked }
        if let index = items.firstIndex(of: value) {
            items.remove(at: index)
        } else {
            items.append(value)
            // In the order of the options, as a web form sends them.
            if let question = Questionnaire.questions(for: goalType).first(where: { $0.id == id }),
                case .multi(let options) = question.kind
            {
                items = options.map(\.value).filter(items.contains)
            }
        }
        values[id] = items.isEmpty ? nil : .list(items)
    }

    /// A question that is no longer shown goes back to where it started, as the web app's page does.
    private mutating func resetHidden() {
        for question in Questionnaire.questions(for: goalType) where !PlanAnswerRules.isVisible(question, values) {
            values[question.id] = initial[question.id]
        }
    }

    // MARK: - Checking and sending

    /// What to show under each question; empty when it can be sent.
    public var problems: [String: String] {
        let result = PlanAnswerRules.validate(goalType, values, today: today)
        var problems = result.errors.mapValues { $0 == PlanAnswerRules.missingText ? Self.requiredText : $0 }
        // The server's own rule, which it checks once everything else is right.
        if problems.isEmpty, let startDate, case .string(let text)? = result.answers["event_date"],
            let date = CalendarDate(text), date < startDate
        {
            let day = DateText.formatShortDate(startDate.description)
            problems["event_date"] = "The event must be on or after the goal's start date (\(day))."
        }
        return problems
    }

    /// The problems of one step only, as "Next" checks them.
    public func problems(step index: Int) -> [String: String] {
        let ids = Set(questions(step: index).map(\.id))
        return problems.filter { ids.contains($0.key) }
    }

    /// The first step with one of these questions.
    public func firstStep(with ids: some Sequence<String>) -> Int? {
        let wanted = Set(ids)
        return (0..<stepCount).first { questions(step: $0).contains { wanted.contains($0.id) } }
    }

    /// Nil while something is refused.
    public var body: PlanRequestBody? {
        guard problems.isEmpty else { return nil }
        return PlanRequestBody(answers: PlanAnswerRules.validate(goalType, values, today: today).answers)
    }
}
