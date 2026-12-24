import AdaptivKit
import SwiftUI

/// Garmin's sleep score on its dial, time asleep, HRV and resting heart rate, in white on the sky.
struct LastNight: View {
    /// Nil while Home loads.
    let summary: RecoverySummary?
    @Environment(AppNavigator.self) private var navigator
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        switch summary {
        case .reading(let reading):
            VStack(alignment: .leading, spacing: 4) {
                layout {
                    SleepDial(score: reading.score, fraction: reading.scoreFraction, qualifier: reading.qualifier)
                    values(reading)
                }
                if let older = reading.olderNight {
                    Text(older).font(.dm(13, .medium)).foregroundStyle(Theme.skyLow)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                [reading.olderNight, reading.accessibilityLabel].compactMap { $0 }.joined(separator: ". "))
            .accessibilityIdentifier(AccessibilityID.recoveryHero)
        case .message(let text, let destination):
            Button {
                if destination == .integrations { navigator.open(.integrations) }
            } label: {
                Text(text)
                    .font(.dm(16))
                    .foregroundStyle(Theme.skyText)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
            }
            .buttonStyle(.plain)
            .disabled(destination != .integrations)
            .accessibilityIdentifier(AccessibilityID.recoveryHero)
        case nil:
            SleepDial(score: nil, fraction: nil, qualifier: nil)
                .accessibilityLabel("Loading")
        }
    }

    private var layout: AnyLayout {
        typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 20))
    }

    private func values(_ reading: RecoverySummary.Reading) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Stat.line(reading.asleep ?? "—", "asleep", size: 34)
            if let delta = reading.delta {
                Text("\(Text(delta).font(.dm(14, .semibold)).foregroundStyle(.white)) vs last 7 nights")
                    .font(.dm(14))
                    .foregroundStyle(Theme.skyText)
            }
            HStack(alignment: .top, spacing: 24) {
                value(reading.hrvIsLow ? "HRV, low" : "HRV", reading.hrv, "ms", dot: reading.hrvIsLow ? Theme.skyLow : Theme.heat2)
                value("Resting", reading.restingHeartRate, "bpm", dot: Theme.heat2)
            }
            .padding(.top, 11)
        }
        .padding(.top, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func value(_ name: String, _ text: String?, _ unit: String, dot: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle().fill(dot).frame(width: 7, height: 7)
                Text(name).font(.dm(14)).foregroundStyle(Theme.skyText).lineLimit(1)
            }
            Stat.line(text ?? "—", text == nil ? nil : unit, size: 25).fixedSize()
        }
    }
}

extension Stat {
    /// A white number with its unit, without a label.
    static func line(_ value: String, _ unit: String?, size: CGFloat) -> some View {
        (Text(value).font(.dm(size)).foregroundStyle(.white)
            + Text(unit.map { " \($0)" } ?? "").font(.dm(15)).foregroundStyle(Theme.skyText))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
    }
}

/// With no score only the track shows.
struct SleepDial: View {
    let score: String?
    let fraction: Double?
    let qualifier: String?
    @ScaledMetric private var size: CGFloat = 146

    var body: some View {
        ZStack {
            arc(1).opacity(0.2)
            if let fraction, fraction > 0 { arc(fraction) }
            VStack(spacing: 4) {
                Text(score ?? "—").font(.dm(46)).kerning(-1.6)
                Text("sleep score").font(.dm(13)).foregroundStyle(Theme.skyText)
                if score != nil, let qualifier {
                    Text(qualifier.uppercased()).font(.dm(12, .semibold)).tracking(1.2).foregroundStyle(Theme.skyText)
                }
            }
            .foregroundStyle(.white)
            .dynamicTypeSize(...DynamicTypeSize.xxLarge)
            .offset(y: 4)
        }
        .frame(width: min(size, 190), height: min(size, 190))
        // The dial is open at the bottom.
        .padding(.bottom, -18)
    }

    private func arc(_ share: Double) -> some View {
        Circle()
            .trim(from: 0, to: 0.75 * share)
            .stroke(.white, style: StrokeStyle(lineWidth: 9, lineCap: .round))
            .rotationEffect(.degrees(135))
            .padding(4.5)
    }
}
