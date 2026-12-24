import AdaptivKit
import SwiftUI

/// Where "Add a step" puts it.
enum AddStepPlace: Hashable {
    case end
    /// The key of the repeat.
    case inRepeat(UUID)
}

/// The little bars that stand for a kind of step.
private struct StepPicture: View {
    let type: StepType
    let color: Color

    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(bars.enumerated()), id: \.offset) { _, bar in
                RoundedRectangle(cornerRadius: 3)
                    .fill(color.opacity(bar.isStrong ? 1 : 0.35))
                    .frame(width: bar.width, height: bar.height)
            }
        }
        .frame(height: 34, alignment: .bottom)
        .accessibilityHidden(true)
    }

    private var bars: [(width: CGFloat, height: CGFloat, isStrong: Bool)] {
        switch type {
        case .warmup: [(9, 10, false), (9, 17, false), (9, 26, true)]
        case .active: [(20, 34, true)]
        case .recovery: [(20, 14, false)]
        case .rest: [(24, 4, false)]
        case .cooldown: [(9, 26, true), (9, 17, false), (9, 10, false)]
        case .repeat: [(8, 32, true), (6, 10, false), (8, 32, true), (6, 10, false)]
        }
    }
}

private struct AddStepPopup: ViewModifier {
    @Binding var draft: CardioDraft
    @Binding var place: AddStepPlace?

    func body(content: Content) -> some View {
        content.popup(
            isPresented: Binding(get: { place != nil }, set: { if !$0 { place = nil } }), title: "Add a step",
            subtitle: place == .end || place == nil ? "Choose a type" : "Inside the repeat"
        ) {
            StepChoice(types: types, color: WorkoutStyle.color(draft.sport.rawValue)) { type in
                if case .inRepeat(let key) = place { draft.add(type, toRepeat: key) } else { draft.add(type) }
            }
        }
    }

    private var types: [StepType] {
        let types: [StepType] = [.warmup, .active, .recovery, .rest, .cooldown]
        if case .inRepeat = place { return types }
        return types + [.repeat]
    }
}

private struct StepChoice: View {
    let types: [StepType]
    let color: Color
    let choose: (StepType) -> Void
    @Environment(\.closePopup) private var closePopup
    @Environment(\.dynamicTypeSize) private var typeSize

    init(types: [StepType], color: Color, choose: @escaping (StepType) -> Void) {
        self.types = types
        self.color = color
        self.choose = choose
    }

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: typeSize.isAccessibilitySize ? 1 : 3)
        LazyVGrid(columns: columns, spacing: 18) {
            ForEach(types, id: \.self) { type in
                CircleChoice(
                    title: CardioPlan.stepTitle(type.rawValue),
                    identifier: AccessibilityID.builderStep("add", type.rawValue)
                ) {
                    choose(type)
                    closePopup()
                } picture: {
                    StepPicture(type: type, color: color)
                }
            }
        }
        .padding(.bottom, 6)
    }
}

extension View {
    /// The popup with the kinds of step, open while `place` is set.
    func addStepPopup(draft: Binding<CardioDraft>, place: Binding<AddStepPlace?>) -> some View {
        modifier(AddStepPopup(draft: draft, place: place))
    }
}
