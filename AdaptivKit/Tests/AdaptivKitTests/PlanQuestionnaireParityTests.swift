import Foundation
import Testing

@testable import AdaptivKit

/// Compares the questions and their checking with what the web app's own `questionnaires.ts` gives
/// (`plan-questionnaire-expected.json`, see Fixtures/README.md).
private struct Expected: Decodable {
    struct Questionnaire: Decodable {
        struct Step: Decodable {
            let id: String
            let title: String
            let questions: [String]
        }

        let steps: [Step]
        let questions: [Question]
    }

    struct Question: Decodable {
        struct Option: Decodable {
            let value: String
            let label: String
        }

        struct Condition: Decodable {
            let question: String
            let equals: String
        }

        let id: String
        let label: String
        let help: String?
        let step: String
        let required: Bool
        let showIf: Condition?
        let kind: String
        let unit: String?
        let min: Double?
        let max: Double?
        let increment: Double?
        let options: [Option]?
        let future: Bool?
        let maxLength: Int?
    }

    enum Raw: Decodable {
        case text(String)
        case list([String])

        init(from decoder: any Decoder) throws {
            let value = try decoder.singleValueContainer()
            if let text = try? value.decode(String.self) {
                self = .text(text)
            } else {
                self = .list(try value.decode([String].self))
            }
        }

        var raw: PlanRaw {
            switch self {
            case .text(let text): .text(text)
            case .list(let items): .list(items)
            }
        }
    }

    struct Case: Decodable {
        struct Outcome: Decodable {
            let ok: Bool
            let answers: [String: AnswerValue]?
            let fieldErrors: [String: [String]]?
        }

        let name: String
        let type: String
        let raw: [String: Raw]
        let result: Outcome
    }

    struct Prefill: Decodable {
        let targetDate: CalendarDate?
        let answers: [String: AnswerValue]
    }

    struct Differs: Decodable {
        let mode: String
        let date: String?
        let targetDate: CalendarDate?
        let differs: Bool
    }

    let version: Int
    let today: CalendarDate
    let goalTypes: [String]
    let questionnaires: [String: Questionnaire]
    let cases: [Case]
    let prefill: [Prefill]
    let differs: [Differs]
}

private func expected() throws -> Expected {
    try decodeFixture(Expected.self, "plan-questionnaire-expected")
}

private func describe(_ kind: PlanQuestion.Kind) -> String {
    switch kind {
    case .number(let unit, let min, let max, let increment): "number \(unit ?? "-") \(min) \(max) \(increment)"
    case .single(let options): "single \(options.map { "\($0.value)=\($0.label)" })"
    case .multi(let options): "multi \(options.map { "\($0.value)=\($0.label)" })"
    case .date(let future): "date \(future)"
    case .text(let maxLength): "text \(maxLength)"
    }
}

private func describe(_ question: Expected.Question) -> String {
    let options = question.options.map { "\($0.map { "\($0.value)=\($0.label)" })" } ?? ""
    switch question.kind {
    case "number":
        return "number \(question.unit ?? "-") \(question.min ?? .nan) \(question.max ?? .nan) "
            + "\(question.increment ?? .nan)"
    case "single", "multi": return "\(question.kind) \(options)"
    case "date": return "date \(question.future ?? false)"
    default: return "\(question.kind) \(question.maxLength ?? -1)"
    }
}

@Suite struct PlanQuestionnaireParityTests {
    @Test func versionAndTypes() throws {
        let web = try expected()
        #expect(web.version == Questionnaire.version)
        #expect(web.goalTypes == GoalForm.types.map(\.rawValue))
    }

    @Test func questionsOfEveryGoalType() throws {
        let web = try expected()
        for type in GoalForm.types {
            let theirs = try #require(web.questionnaires[type.rawValue])
            let ours = Questionnaire.questions(for: type)
            #expect(ours.map(\.id) == theirs.questions.map(\.id), "\(type)")
            for (question, other) in zip(ours, theirs.questions) {
                #expect(question.label == other.label, "\(type) \(other.id)")
                #expect(question.help == other.help, "\(type) \(other.id)")
                #expect(question.step.rawValue == other.step, "\(type) \(other.id)")
                #expect(question.required == other.required, "\(type) \(other.id)")
                #expect(question.showIf?.question == other.showIf?.question, "\(type) \(other.id)")
                #expect(question.showIf?.equals == other.showIf?.equals, "\(type) \(other.id)")
                #expect(describe(question.kind) == describe(other), "\(type) \(other.id)")
            }
            let steps = Questionnaire.steps(for: type)
            #expect(steps.map(\.step.rawValue) == theirs.steps.map(\.id))
            #expect(steps.map(\.step.title) == theirs.steps.map(\.title))
            #expect(steps.map { $0.questions.map(\.id) } == theirs.steps.map(\.questions))
        }
    }

    @Test func answersAsTheWebAppChecksThem() throws {
        let web = try expected()
        #expect(web.cases.count > 150)
        for item in web.cases {
            let type = try #require(GoalType(rawValue: item.type))
            let result = PlanAnswerRules.validate(type, item.raw.mapValues(\.raw), today: web.today)
            let context = Comment(rawValue: "\(item.type): \(item.name)")
            if item.result.ok {
                #expect(result.errors.isEmpty, context)
                #expect(result.answers == item.result.answers, context)
            } else {
                #expect(result.errors.mapValues { [$0] } == item.result.fieldErrors, context)
            }
        }
    }

    @Test func prefillAndTheDateNote() throws {
        let web = try expected()
        // The server prefills; the form takes what it sends.
        for item in web.prefill {
            let form = try #require(try planForm(target: item.targetDate, initial: item.answers))
            #expect(form.text("event_date") == (item.answers.isEmpty ? "" : item.targetDate?.description ?? ""))
        }
        for item in web.differs {
            var initial: [String: AnswerValue] = ["target_mode": .string(item.mode)]
            if let date = item.date { initial["event_date"] = .string(date) }
            let form = try #require(try planForm(target: item.targetDate, initial: initial))
            #expect((form.eventDateNote != nil) == item.differs)
        }
    }
}

/// The recorded form with another target date and other starting answers.
private func planForm(target: CalendarDate?, initial: [String: AnswerValue]) throws -> PlanRequestForm? {
    let answers = try JSONSerialization.jsonObject(with: JSONEncoder().encode(initial))
    let data = try edited("plan-request-form") { object in
        object["initial"] = answers
        edit(&object, "goal") { $0["target_date"] = target.map { $0.description as Any } ?? NSNull() }
    }
    guard case .form(let form) = try decoded(PlanRequestViewData.self, from: data) else { return nil }
    return PlanRequestForm(form)
}
