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
        VStack(spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle(title: "Lengths")
                pools
            }
            add
            figures
            actions
            if let saved {
                Text("Saved result: \(distance(saved))")
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
        }
        .sensoryFeedback(.impact, trigger: added)
    }

    private func distance(_ metres: Double) -> String {
        UnitFormat.formatSportDistance(metres, sport: "swim", .km)
    }

    private var pools: some View {
        HStack(spacing: 0) {
            ForEach(SwimCounter.Pool.allCases) { pool in
                let isOn = pool == counter.pool
                Button {
                    change { $0.pool = pool }
                } label: {
                    Text(pool.label)
                        .font(.dm(15, isOn ? .bold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(isOn ? Theme.onPrimary : Theme.foreground)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(isOn ? Theme.primary : .clear, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Pool length \(pool.label)")
                .accessibilityAddTraits(isOn ? .isSelected : [])
                .accessibilityIdentifier(AccessibilityID.cardioPool(pool.rawValue))
            }
        }
        .background(Theme.soft, in: Capsule())
    }

    private var add: some View {
        Button {
            change { $0.lengths += 1 }
            added += 1
        } label: {
            VStack(spacing: 4) {
                Text("\(counter.lengths)")
                    .font(.dm(56, .light).monospacedDigit())
                    .foregroundStyle(Theme.foreground)
                Text("tap +1 length")
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            .frame(width: 190, height: 190)
            .background(Theme.soft, in: Circle())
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
        VStack(spacing: 3) {
            Text(value)
                .font(.dm(24, .light).monospacedDigit())
                .foregroundStyle(Theme.foreground)
            Text(label)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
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
            Button("−1 length") {
                change { $0.lengths = max(0, $0.lengths - 1) }
            }
            .buttonStyle(.pill(.largeQuiet))
            .disabled(counter.lengths == 0)
            .accessibilityIdentifier(AccessibilityID.cardioRemoveLength)
            Button("Use as result distance") { use(counter.metres) }
                .buttonStyle(.pill(.large))
                .disabled(counter.metres == 0)
                .accessibilityIdentifier(AccessibilityID.cardioUseDistance)
        }
    }
}
