import AdaptivKit
import SwiftUI

/// Swim: the pool length counter. The count is kept in the log on this device.
struct SwimCounterView: View {
    let counter: SwimCounter
    /// The saved result distance, in metres.
    let saved: Double?
    let change: @MainActor ((inout SwimCounter) -> Void) -> Void
    let use: (Double) -> Void

    // Not private: a private property would make the memberwise initializer private.
    @Environment(\.dynamicTypeSize) var typeSize
    @State var added = 0

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                Text("LENGTHS")
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(WorkoutStyle.color("swim"))
                pools
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            add
            figures
            actions
            if let saved {
                Text("Saved result: \(distance(saved))")
                    .font(.app(.caption))
                    .foregroundStyle(Theme.muted)
            }
        }
        .padding(16)
        .card()
        .sensoryFeedback(.impact, trigger: added)
    }

    private func distance(_ metres: Double) -> String {
        UnitFormat.formatSportDistance(metres, sport: "swim", .km)
    }

    private var pools: some View {
        HStack(spacing: 6) {
            ForEach(SwimCounter.Pool.allCases) { pool in
                let isOn = pool == counter.pool
                Button {
                    change { $0.pool = pool }
                } label: {
                    Text(pool.label)
                        .font(.app(.footnote, isOn ? .bold : .regular))
                        .foregroundStyle(isOn ? Color.white : Theme.foreground)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(isOn ? Theme.structure : Theme.cell, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pool length \(pool.label)")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier(AccessibilityID.cardioPool(pool.rawValue))
            }
        }
    }

    private var add: some View {
        Button {
            change { $0.lengths += 1 }
            added += 1
        } label: {
            VStack(spacing: 4) {
                Text("\(counter.lengths)")
                    .font(.system(.largeTitle, design: .monospaced, weight: .semibold))
                    .foregroundStyle(Theme.foreground)
                Text("tap +1 length")
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            .frame(width: 190, height: 190)
            .background(Theme.cell, in: Circle())
            .overlay(Circle().strokeBorder(WorkoutStyle.color("swim").opacity(0.4), lineWidth: 4))
            .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add a length. \(counter.lengths) so far")
        .accessibilityIdentifier(AccessibilityID.cardioAddLength)
    }

    private var figures: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 4))
        return layout {
            figure(
                "Distance", counter.metres > 0 ? distance(counter.metres) : "0 m",
                AccessibilityID.cardioSwimDistance)
            figure("Laps (×2)", "\(counter.laps)", nil)
            figure("Pool", counter.pool.label, nil)
        }
    }

    private func figure(_ label: String, _ value: String, _ id: String?) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
            Text(value)
                .font(.app(.headline).monospacedDigit())
                .foregroundStyle(Theme.foreground)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(value)")
        .accessibilityIdentifier(id ?? "")
    }

    private var actions: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: 8))
            : AnyLayout(HStackLayout(spacing: 8))
        return layout {
            Button {
                change { $0.lengths = max(0, $0.lengths - 1) }
            } label: {
                Text("−1 length")
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .overlay(Capsule().strokeBorder(Theme.line, lineWidth: 1))
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(counter.lengths == 0)
            .opacity(counter.lengths == 0 ? 0.4 : 1)
            .accessibilityIdentifier(AccessibilityID.cardioRemoveLength)
            Button {
                use(counter.metres)
            } label: {
                Text("Use as result distance")
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Theme.onPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Theme.primary, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(counter.metres == 0)
            .opacity(counter.metres == 0 ? 0.4 : 1)
            .accessibilityIdentifier(AccessibilityID.cardioUseDistance)
        }
    }
}
