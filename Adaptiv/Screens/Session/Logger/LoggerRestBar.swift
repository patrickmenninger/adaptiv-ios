import AdaptivKit
import SwiftUI

/// The running rest, pinned above the tab bar: the web app's rest bar. It is gone when the time is up.
struct LoggerRestBar: View {
    /// "Bench Press" or "after round 2".
    let label: String
    let timer: RestTimer
    /// Why there will be no alert.
    let note: String?
    let adjust: (Int) -> Void
    let skip: () -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize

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
        // At accessibility sizes the buttons go below the time.
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return VStack(alignment: .leading, spacing: 6) {
            layout {
                figure(time)
                buttons
            }
            if let note {
                Text(note)
                    .font(.caption.weight(.semibold))
                    .accessibilityIdentifier(AccessibilityID.restNote)
            }
        }
        .foregroundStyle(Color.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Theme.structure, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Theme.bg)
        // The bar must leave room for the workout at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rest timer")
        .accessibilityIdentifier(AccessibilityID.restBar)
    }

    private func figure(_ time: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Rest · \(label)")
                .font(.caption.weight(.bold))
                .lineLimit(2)
                .accessibilityIdentifier(AccessibilityID.restLabel)
            Text(time)
                .font(.title.weight(.heavy).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityIdentifier(AccessibilityID.restTime)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var buttons: some View {
        HStack(spacing: 8) {
            step("−15 s", "Subtract 15 seconds", AccessibilityID.restSubtract, by: -Rest.stepSeconds)
            step("+15 s", "Add 15 seconds", AccessibilityID.restAdd, by: Rest.stepSeconds)
            Button(action: skip) {
                Text("Skip")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(Theme.structure)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Skip rest")
            .accessibilityIdentifier(AccessibilityID.restSkip)
        }
        // The label gives way, not the buttons' words.
        .lineLimit(1)
        .fixedSize()
    }

    private func step(_ text: String, _ spoken: String, _ id: String, by seconds: Int) -> some View {
        Button {
            adjust(seconds)
        } label: {
            Text(text)
                .font(.footnote.weight(.heavy))
                .padding(.horizontal, 10)
                .frame(minWidth: 44, minHeight: 44)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.4), lineWidth: 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(spoken)
        .accessibilityIdentifier(id)
    }
}
