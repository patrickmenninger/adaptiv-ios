import SwiftUI

/// The blue pill: 44 points high beside a title, 62 as the page's one action at the bottom.
struct PillButtonStyle: ButtonStyle {
    enum Kind {
        case small, large, white, quiet
        /// Beside a large one.
        case largeQuiet
    }

    var kind = Kind.small
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.dm(kind == .large || kind == .largeQuiet ? 17 : 15, .semibold))
            .foregroundStyle(foreground)
            .padding(.horizontal, 19)
            .frame(maxWidth: kind == .small || kind == .quiet ? nil : .infinity)
            .frame(minHeight: height)
            .background(background, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(Capsule())
    }

    private var height: CGFloat {
        switch kind {
        case .small, .quiet: 44
        case .large, .largeQuiet: 62
        case .white: 50
        }
    }

    private var foreground: Color {
        guard isEnabled else { return Theme.muted }
        return switch kind {
        case .small, .large: Theme.onPrimary
        case .white: Color(red: 26 / 255, green: 95 / 255, blue: 184 / 255)
        case .quiet, .largeQuiet: Theme.foreground
        }
    }

    private var background: Color {
        guard isEnabled else { return Theme.soft }
        return switch kind {
        case .small, .large: Theme.primary
        case .white: .white
        case .quiet, .largeQuiet: Theme.soft
        }
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static func pill(_ kind: PillButtonStyle.Kind = .small) -> PillButtonStyle { PillButtonStyle(kind: kind) }
}

/// The round grey button of a page's top row.
struct CircleButton: View {
    let icon: Icon
    let label: String
    var identifier: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) { CircleIcon(icon: icon) }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
            .accessibilityIdentifier(identifier ?? label)
    }
}

/// For a menu's label too.
struct CircleIcon: View {
    let icon: Icon

    var body: some View {
        icon.view(20)
            .foregroundStyle(Theme.foreground)
            .frame(width: 44, height: 44)
            .background(Theme.soft, in: Circle())
            .contentShape(Circle())
    }
}

/// Tabs with a blue line under the selected one: spread over the width (`fills`), or beside each other.
struct UnderlineTabs<Value: Hashable>: View {
    let tabs: [(value: Value, title: String)]
    @Binding var selection: Value
    var fills = false
    @Namespace private var line

    var body: some View {
        HStack(spacing: fills ? 0 : 24) {
            ForEach(tabs, id: \.value) { tab in
                let isSelected = tab.value == selection
                Button {
                    withAnimation(.easeOut(duration: 0.2)) { selection = tab.value }
                } label: {
                    Text(tab.title)
                        .font(.dm(fills ? 22 : 16, isSelected ? .bold : .medium))
                        .foregroundStyle(isSelected ? Theme.structureText : Theme.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .frame(maxWidth: fills ? .infinity : nil)
                        .padding(.vertical, 11)
                        .overlay(alignment: .bottom) {
                            if isSelected {
                                Rectangle().fill(Theme.structureText).frame(height: fills ? 3 : 2)
                                    .matchedGeometryEffect(id: "line", in: line)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
                .accessibilityIdentifier("view.\(tab.title.lowercased())")
            }
            if !fills { Spacer(minLength: 0) }
        }
        .overlay(alignment: .bottom) { Hairline().zIndex(-1) }
    }
}

/// Words in a row that scrolls sideways, the selected one in a pale blue pill.
struct FilterPills<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    /// The page's side margin: the row runs to the edges of the screen.
    var margin: CGFloat = 22

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                ForEach(options, id: \.value) { option in
                    let isSelected = option.value == selection
                    Button {
                        selection = option.value
                    } label: {
                        Text(option.title)
                            .font(.dm(15, isSelected ? .bold : .medium))
                            .foregroundStyle(isSelected ? Theme.structureText : Theme.muted)
                            .padding(.horizontal, 14)
                            .frame(minHeight: 36)
                            .background(isSelected ? Theme.pill : .clear, in: Capsule())
                            .frame(minHeight: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                    .accessibilityIdentifier("filter.\(option.title.lowercased())")
                }
            }
            .padding(.horizontal, margin - 14)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -margin)
    }
}

/// A row of choices in one grey capsule, the chosen one blue. Nothing chosen means not recorded; a tap on
/// the chosen one clears it.
struct ChoiceBar<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value?
    /// What is chosen here, for VoiceOver.
    var name = ""

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { option in
                let isSelected = option.value == selection
                Button {
                    selection = isSelected ? nil : option.value
                } label: {
                    Text(option.title)
                        .font(.dm(15, isSelected ? .bold : .regular))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(isSelected ? Theme.onPrimary : Theme.foreground)
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(isSelected ? Theme.primary : .clear, in: Capsule())
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(name.isEmpty ? option.title : "\(name), \(option.title)")
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .background(Theme.soft, in: Capsule())
    }
}
