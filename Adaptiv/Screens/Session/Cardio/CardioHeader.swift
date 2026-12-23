import AdaptivKit
import SwiftUI

/// Title, start and the stat card: the time (also the pause button), then Step and Rep, or what was swum
/// and planned.
struct CardioHeader: View {
    let log: SessionLog
    let togglePause: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            title
            stats
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(LoggerText.title(log.info))
                .font(.title2.weight(.heavy))
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            if let info = log.info, let zone = info.timezone,
                let date = SessionText.cardioDateLabel(info.startedAt.date, timeZone: zone)
            {
                Text(date)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
            ChipView(log.isPaused ? "Paused" : "In progress", color: log.isPaused ? Theme.muted : Theme.accentText)
        }
    }

    private var stats: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            pauseButton
            if log.cardio?.sport == "swim" {
                swum
                stat("Planned", log.plannedText, AccessibilityID.cardioPlanned)
            } else {
                steps
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .card()
    }

    private var swum: some View {
        let counter = log.swim ?? SwimCounter()
        let value =
            counter.lengths > 0
            ? UnitFormat.formatSportDistance(counter.metres, sport: "swim", .km) : SessionText.missing
        return stat("Swum (counted)", value, AccessibilityID.cardioSwum)
    }

    @ViewBuilder private var steps: some View {
        let intervals = log.intervals
        let index = log.currentStepIndex
        stat(
            "Step",
            intervals.isEmpty ? SessionText.missing : "\(min(index + 1, intervals.count)) / \(intervals.count)",
            AccessibilityID.cardioStep)
        if let rep = LiveSteps.rep(intervals.indices.contains(index) ? intervals[index] : nil) {
            stat("Rep", "\(rep.round) / \(rep.rounds)", AccessibilityID.cardioRep)
        }
    }

    private var pauseButton: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let time = SessionClock.clock(log.elapsedSeconds(now: context.date))
            Button(action: togglePause) {
                figure(
                    log.isPaused ? "Paused" : "Elapsed", time, symbol: log.isPaused ? "play.fill" : "pause.fill"
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(log.isPaused ? "Resume workout, paused at \(time)" : "Pause workout, \(time)")
            .accessibilityIdentifier(AccessibilityID.cardioElapsed)
        }
    }

    private func stat(_ label: String, _ value: String, _ id: String) -> some View {
        figure(label, value, symbol: nil)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(label): \(value)")
            .accessibilityIdentifier(id)
    }

    private func figure(_ label: String, _ value: String, symbol: String?) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title3.weight(.heavy).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol).accessibilityHidden(true) }
                Text(label)
            }
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.muted)
        }
        .frame(maxWidth: .infinity, minHeight: 48)
    }
}
