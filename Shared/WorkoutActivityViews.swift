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
        return content.isDone ? RestNotification.allDone : nil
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

/// The activity on the Lock Screen: the rest while resting, else the set to do next with its button.
struct WorkoutLockScreenView: View {
    let content: WorkoutActivityContent
    let sessionId: UUID
    /// The system marks the content stale when the rest ends, which changes what is drawn.
    let isStale: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let resting = content.resting, !isStale {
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
        // The system allows 160 points of height.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
            if let resting = content.resting, !isStale {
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
}

/// The expanded island's first line: "Rest · Bench Press", "Rest over" or the workout's title.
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
        guard let resting = content.resting else { return content.title }
        return isStale ? "Rest over" : "Rest · \(resting.label)"
    }
}

/// The left side of the compact island.
struct ActivityIslandSymbol: View {
    let content: WorkoutActivityContent

    var body: some View {
        Image(systemName: content.resting == nil ? "dumbbell.fill" : "timer")
            .foregroundStyle(ActivityColor.structureText)
            .accessibilityLabel(content.resting == nil ? "Workout" : "Rest")
    }
}

/// The island when another activity shares it: the countdown while resting, else the symbol.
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
        } else if content.resting == nil {
            ActivityIslandSymbol(content: content)
        } else {
            ActivityIslandTime(content: content, isStale: isStale)
                .font(.caption2)
        }
    }
}
