import AdaptivKit
import SwiftUI

/// Last night: Garmin's sleep score on a 270 degree arc, time asleep, HRV and resting heart rate.
struct RecoverySection: View {
    let summary: RecoverySummary
    @Environment(AppNavigator.self) var navigator
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        switch summary {
        case .message(let text, let destination):
            message(text, destination: destination)
        case .reading(let reading):
            card(reading)
        }
    }

    @ViewBuilder private func message(_ text: String, destination: RecoverySummary.Destination?) -> some View {
        let label = Text(text)
            .font(.app(.subheadline))
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        if let destination {
            Button {
                navigator.open(destination == .integrations ? .integrations : .recovery)
            } label: {
                label.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.recoveryHero)
        } else {
            label
                .accessibilityIdentifier(AccessibilityID.recoveryHero)
        }
    }

    private func card(_ reading: RecoverySummary.Reading) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let older = reading.olderNight {
                Text(older.uppercased())
                    .font(.app(.caption, .heavy))
                    .foregroundStyle(Theme.muted2)
            }
            Button {
                navigator.open(.recovery)
            } label: {
                layout {
                    SleepArc(score: reading.score, fraction: reading.scoreFraction, qualifier: reading.qualifier)
                    values(reading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                [reading.olderNight, reading.accessibilityLabel].compactMap { $0 }.joined(separator: ". "))
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier(AccessibilityID.recoveryHero)
        }
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(spacing: 18))
    }

    private func values(_ reading: RecoverySummary.Reading) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(reading.asleep ?? "—")
                    .font(.system(.largeTitle, weight: .light).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                Text("asleep")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            if let delta = reading.delta {
                Text("\(Text(delta).foregroundStyle(reading.deltaIsUp ? Theme.good : Theme.muted)) vs last 7 nights")
                    .font(.app(.caption, .semibold))
                    .foregroundStyle(Theme.muted2)
            }
            pairs(reading)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func pairs(_ reading: RecoverySummary.Reading) -> some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 22))
        return layout {
            pair("HRV", color: Theme.mHrv, unit: "ms", text: reading.hrv)
            pair("Resting", color: Theme.mRhr, unit: "bpm", text: reading.restingHeartRate)
        }
    }

    private func pair(_ label: String, color: Color, unit: String, text: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color)
                    .frame(width: 6, height: 6)
                Text(label)
                    .font(.app(.caption, .medium))
                    .foregroundStyle(Theme.muted)
            }
            Text(text.map { "\($0) \(unit)" } ?? "—")
                .font(.app(.title2).monospacedDigit())
                .foregroundStyle(Theme.foreground)
        }
    }
}

/// With no score only the track shows.
private struct SleepArc: View {
    let score: String?
    let fraction: Double?
    let qualifier: String?
    @ScaledMetric private var size: CGFloat = 140

    var body: some View {
        ZStack {
            arc(1, color: Theme.faint)
            if let fraction, fraction > 0 {
                arc(fraction, color: Theme.mSleep)
            }
            VStack(spacing: 0) {
                Text(score ?? "—")
                    .font(.system(.largeTitle, weight: .light).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                Text("sleep score")
                    .font(.app(.caption2))
                    .foregroundStyle(Theme.muted)
                if score != nil, let qualifier {
                    Text(qualifier.uppercased())
                        .font(.app(.caption2, .bold))
                        .foregroundStyle(Theme.muted2)
                }
            }
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .frame(width: min(size, 220), height: min(size, 220))
    }

    private func arc(_ share: Double, color: Color) -> some View {
        Circle()
            .trim(from: 0, to: 0.75 * share)
            .stroke(color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
            .rotationEffect(.degrees(135))
            .padding(4)
    }
}
