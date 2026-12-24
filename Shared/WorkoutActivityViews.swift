import AdaptivKit
import AppIntents
import SwiftUI
import UIKit

// What the workout's Live Activity draws. Shared so that the app can render it for screenshots.

/// The app's colour tokens, for the activity, which cannot use the app's `Theme`.
enum ActivityColor {
    static let background = color(.bg)
    static let text = color(.text)
    static let muted = color(.muted)
    static let line = color(.line)
    static let structure = color(.structure)
    static let structureText = color(.structureText)

    private static func color(_ token: ThemeToken) -> Color {
        let dark = token.dark
        let light = token.light
        return Color(
            uiColor: UIColor { traits in
                let value = traits.userInterfaceStyle == .dark ? dark : light
                return UIColor(red: value.red, green: value.green, blue: value.blue, alpha: value.alpha)
            })
    }
}

enum ActivityIdentifier {
    static let restOver = "activity.restOver"
    static let logSet = "activity.logSet"
    static let openToLog = "activity.openToLog"
    static let nextStep = "activity.nextStep"
    static let stepDone = "activity.stepDone"
}

/// The countdown of the rest. It ticks by itself.
struct ActivityCountdown: View {
    let resting: WorkoutActivityContent.Resting

    var body: some View {
        Text(timerInterval: resting.interval, countsDown: true)
            .monospacedDigit()
    }
}

/// The active time of the workout: counting up, or still while paused.
struct ActivityElapsed: View {
    let content: WorkoutActivityContent

    var body: some View {
        if let paused = content.pausedSeconds {
            Text(SessionClock.clock(paused))
                .monospacedDigit()
        } else {
            Text(timerInterval: content.clockStart...content.clockStart.addingTimeInterval(172_800), countsDown: false)
                .monospacedDigit()
        }
    }
}

/// "Log set", or "Open to log" for a set that cannot be logged as it stands.
struct ActivitySetButton: View {
    let current: WorkoutActivityContent.CurrentSet
    let sessionId: UUID

    var body: some View {
        Group {
            if current.canLog {
                Button(intent: LogSetIntent(sessionId: sessionId, blockId: current.blockId, rowKey: current.rowKey)) {
                    label("Log set")
                }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken("Log set"))
                .accessibilityIdentifier(ActivityIdentifier.logSet)
            } else if let url = AppLink.session(sessionId).url {
                Link(destination: url) {
                    label("Open to log")
                }
                .accessibilityLabel(spoken("Open to log"))
                .accessibilityIdentifier(ActivityIdentifier.openToLog)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(.subheadline.weight(.heavy))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .frame(minHeight: 44)
            .background(ActivityColor.structure, in: Capsule())
            .contentShape(Capsule())
    }

    private func spoken(_ action: String) -> String {
        let set = "\(action): \(current.exercise), set \(current.number) of \(current.count)"
        return current.values.map { "\(set), \($0)" } ?? set
    }
}

/// The set to do next: the exercise, its values and the button.
struct ActivitySetBlock: View {
    let current: WorkoutActivityContent.CurrentSet
    let sessionId: UUID

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(current.exercise)
                    .lineLimit(1)
                Text("· \(current.place)")
                    .lineLimit(1)
                    .fixedSize()
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(ActivityColor.muted)
            HStack(spacing: 10) {
                values
                    .frame(maxWidth: .infinity, alignment: .leading)
                ActivitySetButton(current: current, sessionId: sessionId)
            }
        }
    }

    /// A target is a sentence, which may take two lines; what would be logged stays on one. Without either
    /// the empty text keeps the button at the right.
    private var values: some View {
        Text(current.values ?? "")
            .font(current.canLog ? .title3.weight(.heavy) : .subheadline.weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(current.canLog ? ActivityColor.text : ActivityColor.muted)
            .lineLimit(current.canLog ? 1 : 2)
            .minimumScaleFactor(0.6)
    }
}

/// "Next: Bench Press · Set 2 of 3", or that nothing is left.
struct ActivityNextLine: View {
    let content: WorkoutActivityContent

    var body: some View {
        if let text {
            Text(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ActivityColor.muted)
                .lineLimit(2)
        }
    }

    private var text: String? {
        if let next = content.next { return "Next: \(next)" }
        return content.isDone ? WorkoutNotification.allDone : nil
    }
}

/// The next line while resting, with the values of the set when they fit beside it.
struct ActivityRestNext: View {
    let content: WorkoutActivityContent

    var body: some View {
        if let next = content.next, let current = content.current, current.canLog, let values = current.values {
            ViewThatFits(in: .horizontal) {
                Text("Next: \(next) · \(values)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(ActivityColor.muted)
                    .lineLimit(1)
                    .fixedSize()
                ActivityNextLine(content: content)
            }
        } else {
            ActivityNextLine(content: content)
        }
    }
}

/// +30 s and Skip.
struct ActivityRestButtons: View {
    let sessionId: UUID
    let timerKey: String

    var body: some View {
        HStack(spacing: 8) {
            Button(intent: AddRestIntent(sessionId: sessionId, timerKey: timerKey)) {
                Text("+30 s")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(ActivityColor.text)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .overlay(Capsule().strokeBorder(ActivityColor.line, lineWidth: 1.5))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add 30 seconds of rest")
            Button(intent: SkipRestIntent(sessionId: sessionId, timerKey: timerKey)) {
                Text("Skip")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 44)
                    .background(ActivityColor.structure, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip rest")
        }
        .lineLimit(1)
        .fixedSize()
    }
}

/// The sport's symbol, as the app draws it.
enum ActivitySport {
    static func symbol(_ sport: String) -> String {
        switch sport {
        case "run": "figure.run"
        case "swim": "figure.pool.swim"
        case "bike": "figure.outdoor.cycle"
        default: "figure.mixed.cardio"
        }
    }
}

/// The countdown of a timed step, or the time so far of one without a duration. It ticks by itself, also
/// while the workout is paused. Only for a started step.
struct ActivityStepClock: View {
    let step: WorkoutActivityContent.Step
    /// Adds "left" or "in step".
    var isLabelled = false

    var body: some View {
        if let since = step.since {
            if isLabelled {
                // One text: a timer reserves room for hours, which would push a separate label away.
                Text("\(clock(since)) \(label)")
            } else {
                clock(since)
            }
        }
    }

    private func clock(_ since: Date) -> Text {
        if let endsAt = step.endsAt {
            return Text(timerInterval: since...max(since, endsAt), countsDown: true).monospacedDigit()
        } else {
            return Text(timerInterval: since...since.addingTimeInterval(172_800), countsDown: false).monospacedDigit()
        }
    }

    private var label: Text {
        Text(step.endsAt == nil ? "in step" : "left")
            .font(.footnote.weight(.bold))
            .foregroundStyle(ActivityColor.muted)
    }
}

/// "Start step" or "Next".
struct ActivityStepButton: View {
    let step: WorkoutActivityContent.Step
    let sessionId: UUID

    var body: some View {
        Button(intent: NextStepIntent(sessionId: sessionId, stepKey: step.key)) {
            Text(step.isStarted ? "Next" : "Start step")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Color.white)
                .padding(.horizontal, 18)
                .frame(minHeight: 44)
                .background(ActivityColor.structure, in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(ActivityIdentifier.nextStep)
        .lineLimit(1)
        .fixedSize()
    }

    /// Names the step it goes to.
    private var spoken: String {
        guard step.isStarted else { return "Start step: \(step.name), \(step.place)" }
        return step.next.map { "Next step: \($0)" } ?? "Next step"
    }
}

/// "Next: Recovery · 2:00", or that this is the last step.
struct ActivityStepNext: View {
    let step: WorkoutActivityContent.Step

    var body: some View {
        if let text {
            Text(text)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(ActivityColor.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
    }

    private var text: String? {
        if let next = step.next { return "Next: \(next)" }
        return step.canMove ? nil : WorkoutNotification.lastStep
    }
}

/// The place in the steps, with "Paused" before it while the workout is paused.
struct ActivityStepPlace: View {
    let content: WorkoutActivityContent
    let step: WorkoutActivityContent.Step

    var body: some View {
        HStack(spacing: 8) {
            if content.pausedSeconds != nil {
                Text("Paused")
                    .foregroundStyle(ActivityColor.structureText)
            }
            Text(step.place)
                .foregroundStyle(ActivityColor.muted)
        }
        .font(.footnote.weight(.bold))
        .lineLimit(1)
        .fixedSize()
    }
}

/// The cardio step on the Lock Screen.
struct ActivityStepBlock: View {
    let content: WorkoutActivityContent
    let step: WorkoutActivityContent.Step
    let sessionId: UUID
    let isStale: Bool

    private var isOver: Bool { isStale || step.isOver }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Text(step.name)
                    .font(.headline)
                    .foregroundStyle(ActivityColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ActivityStepPlace(content: content, step: step)
            }
            HStack(spacing: 10) {
                figure
                    .frame(maxWidth: .infinity, alignment: .leading)
                if step.canMove {
                    ActivityStepButton(step: step, sessionId: sessionId)
                }
            }
            .frame(minHeight: 44)
            if let target = step.target {
                Text(target)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ActivityColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            ActivityStepNext(step: step)
        }
    }

    /// A step that was not started has neither a countdown nor a time.
    @ViewBuilder private var figure: some View {
        if !step.isStarted {
            Text("Not started")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(ActivityColor.muted)
                .lineLimit(1)
        } else if isOver {
            Text(WorkoutNotification.stepTitle)
                .font(.title.weight(.heavy))
                .foregroundStyle(ActivityColor.structureText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityIdentifier(ActivityIdentifier.stepDone)
        } else {
            ActivityStepClock(step: step, isLabelled: true)
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(ActivityColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

/// The activity on the Lock Screen: the cardio step, the rest while resting, else the set to do next with
/// its button.
struct WorkoutLockScreenView: View {
    let content: WorkoutActivityContent
    let sessionId: UUID
    /// The system marks the content stale when the rest ends, which changes what is drawn.
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let step = content.step {
                ActivityStepBlock(content: content, step: step, sessionId: sessionId, isStale: isStale)
            } else if let resting = content.resting, !isStale {
                rest(resting)
                ActivityRestNext(content: content)
            } else {
                if content.resting == nil {
                    working
                } else {
                    restOver
                }
                if let current = content.current {
                    ActivitySetBlock(current: current, sessionId: sessionId)
                } else {
                    ActivityNextLine(content: content)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        // The system allows 160 points of height; a step has one line more.
        .dynamicTypeSize(...(content.step == nil ? DynamicTypeSize.xxLarge : DynamicTypeSize.xLarge))
    }

    @ViewBuilder private func rest(_ resting: WorkoutActivityContent.Resting) -> some View {
        Text("Rest · \(resting.label)")
            .font(.footnote.weight(.bold))
            .foregroundStyle(ActivityColor.structureText)
            .lineLimit(1)
        HStack(spacing: 10) {
            ActivityCountdown(resting: resting)
                .font(.largeTitle.weight(.heavy))
                .foregroundStyle(ActivityColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, alignment: .leading)
            ActivityRestButtons(sessionId: sessionId, timerKey: resting.timerKey)
        }
    }

    private var restOver: some View {
        Text("Rest over")
            .font(.title.weight(.heavy))
            .foregroundStyle(ActivityColor.structureText)
            .accessibilityIdentifier(ActivityIdentifier.restOver)
    }

    /// The workout and its time on one line, so that the set and its button fit below.
    private var working: some View {
        HStack(spacing: 8) {
            Text(content.title)
                .font(.headline)
                .foregroundStyle(ActivityColor.text)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            if content.pausedSeconds != nil {
                Text("Paused")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(ActivityColor.muted)
                    .lineLimit(1)
                    .fixedSize()
            }
            ActivityElapsed(content: content)
                .font(.title3.weight(.heavy))
                .foregroundStyle(ActivityColor.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.trailing)
                // A timer text takes all the width it is offered.
                .frame(maxWidth: 100, alignment: .trailing)
        }
    }
}

/// The right side of the Dynamic Island: the countdown, else the workout's time.
struct ActivityIslandTime: View {
    let content: WorkoutActivityContent
    let isStale: Bool
    /// The expanded island has room for larger digits.
    var isExpanded = false

    var body: some View {
        time
            .lineLimit(1)
            // "1:02:41" is wider than the compact island's share.
            .minimumScaleFactor(0.6)
    }

    @ViewBuilder private var time: some View {
        if let resting = content.resting {
            if isStale {
                Text("Go")
                    .fontWeight(.heavy)
                    .foregroundStyle(ActivityColor.structureText)
                    .accessibilityLabel("Rest over")
            } else {
                ActivityCountdown(resting: resting)
                    .foregroundStyle(ActivityColor.structureText)
                    .multilineTextAlignment(.trailing)
                    // A timer text takes all the width it is offered.
                    .frame(maxWidth: isExpanded ? 110 : 44, alignment: .trailing)
            }
        } else if let step = content.step {
            if !step.isStarted {
                Text("—")
                    .foregroundStyle(ActivityColor.muted)
                    .accessibilityLabel("Step not started")
            } else if isStale || step.isOver {
                Text("Done")
                    .fontWeight(.heavy)
                    .foregroundStyle(ActivityColor.structureText)
                    .accessibilityLabel(WorkoutNotification.stepTitle)
            } else {
                ActivityStepClock(step: step)
                    .foregroundStyle(ActivityColor.structureText)
                    .multilineTextAlignment(.trailing)
                    .frame(maxWidth: isExpanded ? 110 : (step.endsAt == nil ? 52 : 44), alignment: .trailing)
            }
        } else {
            ActivityElapsed(content: content)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: isExpanded ? 110 : 52, alignment: .trailing)
        }
    }
}

/// The expanded island below its first line: while resting what comes next and the rest's buttons, else
/// the set to do next with its button.
struct ActivityIslandBottom: View {
    let content: WorkoutActivityContent
    let sessionId: UUID
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let step = content.step {
                cardio(step)
            } else if let resting = content.resting, !isStale {
                ActivityRestNext(content: content)
                ActivityRestButtons(sessionId: sessionId, timerKey: resting.timerKey)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            } else if let current = content.current {
                ActivitySetBlock(current: current, sessionId: sessionId)
            } else {
                ActivityNextLine(content: content)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    @ViewBuilder private func cardio(_ step: WorkoutActivityContent.Step) -> some View {
        HStack(spacing: 8) {
            ActivityStepPlace(content: content, step: step)
            if let target = step.target {
                Text(target)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(ActivityColor.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        HStack(spacing: 10) {
            ActivityStepNext(step: step)
                .frame(maxWidth: .infinity, alignment: .leading)
            if step.canMove {
                ActivityStepButton(step: step, sessionId: sessionId)
            }
        }
    }
}

/// The expanded island's first line: "Rest · Bench Press", "Rest over", the step's name, "Step done" or the
/// workout's title.
struct ActivityIslandTitle: View {
    let content: WorkoutActivityContent
    let isStale: Bool

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(ActivityColor.structureText)
            .lineLimit(2)
            .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    private var text: String {
        if let step = content.step { return isStale || step.isOver ? WorkoutNotification.stepTitle : step.name }
        guard let resting = content.resting else { return content.title }
        return isStale ? "Rest over" : "Rest · \(resting.label)"
    }
}

/// The left side of the compact island.
struct ActivityIslandSymbol: View {
    let content: WorkoutActivityContent

    var body: some View {
        Image(systemName: name)
            .foregroundStyle(ActivityColor.structureText)
            .accessibilityLabel(content.resting == nil ? "Workout" : "Rest")
    }

    private var name: String {
        if let sport = content.sport { return ActivitySport.symbol(sport) }
        return content.resting == nil ? "dumbbell.fill" : "timer"
    }
}

/// The island when another activity shares it: the countdown while resting, the step's clock once it was
/// started, else the symbol.
struct ActivityIslandMinimal: View {
    let content: WorkoutActivityContent
    let isStale: Bool

    var body: some View {
        if let resting = content.resting, !isStale {
            ActivityCountdown(resting: resting)
                .font(.caption2)
                .foregroundStyle(ActivityColor.structureText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // Centred in the circle, unlike the compact island's time.
                .multilineTextAlignment(.center)
                .frame(maxWidth: 34)
        } else if let step = content.step, step.isStarted, !(isStale || step.isOver) {
            ActivityStepClock(step: step)
                .font(.caption2)
                .foregroundStyle(ActivityColor.structureText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 34)
        } else if content.resting == nil && !(content.step?.isStarted == true) {
            ActivityIslandSymbol(content: content)
        } else {
            ActivityIslandTime(content: content, isStale: isStale)
                .font(.caption2)
        }
    }
}
