import Foundation

// The plan-request questions: the web app's `domain/coaching/questionnaires.ts`, version 2.

public enum PlanStep: String, CaseIterable, Sendable {
    case target, schedule, fitness, setup

    public var title: String {
        switch self {
        case .target: "What are you training for?"
        case .schedule: "Experience and time"
        case .fitness: "Current fitness"
        case .setup: "Limits and equipment"
        }
    }
}

public struct PlanQuestion: Sendable, Equatable, Identifiable {
    public struct Option: Sendable, Equatable, Identifiable {
        public let value: String
        public let label: String
        public var id: String { value }
    }

    public enum Kind: Sendable, Equatable {
        case number(unit: String?, min: Double, max: Double, increment: Double)
        case single([Option])
        case multi([Option])
        case date(future: Bool)
        case text(maxLength: Int)
    }

    /// Shown only when the single-choice answer to `question` is `equals`.
    public struct Condition: Sendable, Equatable {
        public let question: String
        public let equals: String
    }

    public let id: String
    public let label: String
    public let help: String?
    public let step: PlanStep
    public let required: Bool
    public let showIf: Condition?
    public let kind: Kind

    init(
        _ id: String, _ step: PlanStep, _ label: String, _ kind: Kind, required: Bool = false, help: String? = nil,
        showIf: Condition? = nil
    ) {
        self.id = id
        self.step = step
        self.label = label
        self.kind = kind
        self.required = required
        self.help = help
        self.showIf = showIf
    }

    /// With its unit, for a number: "Longest recent run (km)".
    public var title: String {
        if case .number(let unit?, _, _, _) = kind { "\(label) (\(unit))" } else { label }
    }
}

public enum Questionnaire {
    /// Another version on the server means other questions: the app then asks nothing.
    public static let version = 2

    public static func questions(for type: GoalType) -> [PlanQuestion] {
        target(type) + schedule + fitness(type) + setup(type)
    }

    /// The steps that have questions, in order.
    public static func steps(for type: GoalType) -> [(step: PlanStep, questions: [PlanQuestion])] {
        let all = questions(for: type)
        return PlanStep.allCases.map { step in (step, all.filter { $0.step == step }) }
            .filter { !$0.1.isEmpty }
    }

    private typealias Option = PlanQuestion.Option

    private static func options(_ pairs: [(String, String)]) -> [Option] {
        pairs.map { Option(value: $0.0, label: $0.1) }
    }

    private static let noPreference = "Leave blank if you have no preference."
    private static let unknown = "Leave blank if you don't know."

    private static let weekdays = options([
        ("mon", "Monday"), ("tue", "Tuesday"), ("wed", "Wednesday"), ("thu", "Thursday"), ("fri", "Friday"),
        ("sat", "Saturday"), ("sun", "Sunday"),
    ])

    private static func target(_ type: GoalType) -> [PlanQuestion] {
        let loose = type == .strength || type == .generalFitness || type == .custom
        let isEvent = PlanQuestion.Condition(question: "target_mode", equals: "event")
        return [
            PlanQuestion(
                "target_mode", .target, "What are you training for?",
                .single(options([
                    ("event", loose ? "A specific event or date" : "A specific event"),
                    ("general", "Training in general"),
                ])), required: true),
            PlanQuestion(
                "event_name", .target, loose ? "Event or target name" : "Event name", .text(maxLength: 120),
                required: true, showIf: isEvent),
            PlanQuestion(
                "event_date", .target, loose ? "Event or target date" : "Event date", .date(future: true),
                required: true, showIf: isEvent),
            PlanQuestion(
                "event_location", .target, "Location (optional)", .text(maxLength: 120), showIf: isEvent),
            PlanQuestion(
                "plan_weeks", .target, "How long should the plan run?",
                .single(options([("8", "8 weeks"), ("12", "12 weeks"), ("16", "16 weeks"), ("24", "24 weeks")])),
                required: true, showIf: PlanQuestion.Condition(question: "target_mode", equals: "general")),
        ]
    }

    private static let schedule: [PlanQuestion] = [
        PlanQuestion(
            "experience", .schedule, "Experience level",
            .single(options([
                ("beginner", "Beginner (under 1 year)"), ("intermediate", "Intermediate (1 to 3 years)"),
                ("advanced", "Advanced (3+ years)"),
            ])), help: unknown),
        PlanQuestion(
            "days_per_week", .schedule, "Days per week you can train",
            .number(unit: "days", min: 1, max: 7, increment: 1), help: noPreference),
        PlanQuestion(
            "hours_per_week", .schedule, "Hours per week you can train",
            .number(unit: "h", min: 1, max: 40, increment: 0.5), help: noPreference),
        PlanQuestion(
            "longest_session_min", .schedule, "Longest single session you can fit in",
            .number(unit: "min", min: 15, max: 600, increment: 5), help: noPreference),
        PlanQuestion("long_session_day", .schedule, "Preferred long-session day (optional)", .single(weekdays)),
    ]

    private static func distance(_ id: String, _ label: String, max: Double) -> PlanQuestion {
        PlanQuestion(id, .fitness, label, .number(unit: "km", min: 0, max: max, increment: 0.5), help: unknown)
    }

    private static func fitness(_ type: GoalType) -> [PlanQuestion] {
        switch type {
        case .ironman, .halfIronman:
            [
                PlanQuestion(
                    "longest_swim_m", .fitness, "Longest recent swim",
                    .number(unit: "m", min: 0, max: 10_000, increment: 50), help: unknown),
                distance("longest_bike_km", "Longest recent ride", max: 400),
                distance("longest_run_km", "Longest recent run", max: 60),
                PlanQuestion(
                    "open_water", .fitness, "Open-water swimming experience",
                    .single(options([("none", "None"), ("some", "A few swims"), ("regular", "Regular")])),
                    help: unknown),
            ]
        case .marathon, .halfMarathon, .fiveToTenK:
            [
                distance("longest_run_km", "Longest recent run", max: 60),
                PlanQuestion(
                    "recent_race", .fitness, "Recent race result (optional)", .text(maxLength: 200),
                    help: "For example: 10K in 52:30, March 2026"),
            ]
        case .cyclingEvent:
            [
                distance("longest_ride_km", "Longest recent ride", max: 400),
                PlanQuestion(
                    "indoor_trainer", .fitness, "Do you have an indoor trainer?",
                    .single(options([("yes", "Yes"), ("no", "No")])), help: unknown),
            ]
        case .strength:
            // Weights are kg, as in the goal's lifts, whatever the display unit.
            ["squat", "bench", "deadlift", "press"].map { lift in
                PlanQuestion(
                    "best_\(lift)_kg", .fitness, "Current best \(lift == "press" ? "overhead press" : lift) (optional)",
                    .number(unit: "kg", min: 0, max: 1000, increment: 0.5))
            }
        case .custom:
            [
                PlanQuestion(
                    "custom_focus", .fitness, "What do you want to achieve?", .text(maxLength: 500), required: true)
            ]
        case .generalFitness:
            []
        }
    }

    private static func equipment(_ type: GoalType) -> [Option] {
        switch type {
        case .ironman, .halfIronman:
            options([
                ("pool", "Pool"), ("open_water", "Open water"), ("road_bike", "Road bike"),
                ("indoor_trainer", "Indoor trainer"), ("treadmill", "Treadmill"), ("gym", "Gym"),
            ])
        case .marathon, .halfMarathon, .fiveToTenK:
            options([("treadmill", "Treadmill"), ("track", "Track"), ("hills", "Hills nearby"), ("gym", "Gym")])
        case .cyclingEvent:
            options([("road_bike", "Road bike"), ("indoor_trainer", "Indoor trainer"), ("gym", "Gym")])
        case .strength:
            options([
                ("barbell", "Barbell and rack"), ("dumbbells", "Dumbbells"), ("machines", "Machines"),
                ("gym", "Full gym"),
            ])
        case .generalFitness, .custom:
            options([
                ("gym", "Gym"), ("pool", "Pool"), ("bike", "Bike"), ("treadmill", "Treadmill"),
                ("outdoors", "Outdoors"), ("home", "Home equipment"),
            ])
        }
    }

    private static func setup(_ type: GoalType) -> [PlanQuestion] {
        [
            PlanQuestion("injuries", .setup, "Injuries or limitations (optional)", .text(maxLength: 1000)),
            PlanQuestion("equipment", .setup, "Equipment and facilities you can use", .multi(equipment(type))),
            PlanQuestion(
                "other_events", .setup, "Other events or commitments to plan around (optional)",
                .text(maxLength: 500)),
        ]
    }
}
