import AdaptivKit
import SwiftUI

/// The running rest. It is gone when the time is up.
struct LoggerRestBar: View {
    /// "Bench Press" or "after round 2".
    let label: String
    let timer: RestTimer
    /// Why there will be no alert.
    let note: String?
    let adjust: (Int) -> Void
    let skip: () -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            if timer.endsAt > context.date {
                bar(Rest.clock(Rest.secondsLeft(timer, now: context.date)))
            }
        }
        // A timeline takes all the height it is offered.
        .fixedSize(horizontal: false, vertical: true)
    }

    private func bar(_ time: String) -> some View {
        LiveBar(note: note) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(time).font(.dm(26)).monospacedDigit().accessibilityIdentifier(AccessibilityID.restTime)
                Text("rest").font(.dm(15)).opacity(0.7)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Rest, \(label), \(time)")
            Spacer(minLength: 0)
            LiveBarButton(title: "−15", label: "15 seconds less rest", identifier: AccessibilityID.restSubtract) {
                adjust(-Rest.stepSeconds)
            }
            LiveBarButton(title: "+15", label: "15 seconds more rest", identifier: AccessibilityID.restAdd) {
                adjust(Rest.stepSeconds)
            }
            LiveBarButton(
                title: "Skip", label: "Skip rest", identifier: AccessibilityID.restSkip, isMain: true, action: skip)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityID.restBar)
    }
}
