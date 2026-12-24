import AdaptivKit
import SwiftUI

/// A choice as an icon in a circle over its name.
struct CircleChoice<Picture: View>: View {
    let title: String
    let identifier: String
    let action: () -> Void
    @ViewBuilder let picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                picture
                    .frame(width: 76, height: 76)
                    .background(Theme.soft, in: Circle())
                Text(title).font(.dm(16, .semibold)).foregroundStyle(Theme.foreground)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// Lifting, Run, Bike, Swim or Other. In a popup it closes the popup first.
struct TypeChoice: View {
    let choose: (PlanType) -> Void
    @Environment(\.closePopup) private var closePopup
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(spacing: 14) { ForEach(PlanType.allCases, id: \.self, content: choice) }
        } else {
            VStack(spacing: 18) {
                HStack(spacing: 0) { ForEach([PlanType.strength, .run, .bike], id: \.self, content: choice) }
                HStack(spacing: 0) {
                    Spacer(minLength: 0).frame(maxWidth: 50)
                    ForEach([PlanType.swim, .other], id: \.self, content: choice)
                    Spacer(minLength: 0).frame(maxWidth: 50)
                }
            }
            .padding(.bottom, 6)
        }
    }

    private func choice(_ type: PlanType) -> some View {
        CircleChoice(
            title: type == .strength ? "Lifting" : type.label,
            identifier: AccessibilityID.newWorkoutType(type.rawValue)
        ) {
            closePopup()
            choose(type)
        } picture: {
            WorkoutStyle.icon(type.rawValue).view(32).foregroundStyle(WorkoutStyle.color(type.rawValue))
        }
    }
}
