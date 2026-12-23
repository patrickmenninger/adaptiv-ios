import AdaptivKit
import SwiftUI

/// Title, start, and the three figures of the web app's stat card. The time is also the pause button.
struct LoggerHeader: View {
    let log: SessionLog
    let togglePause: () -> Void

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
            if let date {
                Text(date)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.muted)
            }
            ChipView(log.isPaused ? "Paused" : "In progress", color: log.isPaused ? Theme.muted : Theme.accentText)
        }
    }

    private var date: String? {
        guard let info = log.info, let zone = info.timezone else { return nil }
        return SessionText.cardioDateLabel(info.startedAt.date, timeZone: zone)
    }

    private var stats: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 4))
        let totals = log.stats
        return layout {
            pauseButton
            stat("Exercises", LoggerText.exercises(totals), AccessibilityID.loggerExercises)
            stat("Total volume", LoggerText.volume(totals, unit: log.unit), AccessibilityID.loggerVolume)
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .card()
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
            .accessibilityIdentifier(AccessibilityID.loggerPause)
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
