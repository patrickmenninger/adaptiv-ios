import AdaptivKit
import SwiftUI

/// What an amount is typed as.
enum AmountKind {
    case number, whole, zone
    /// Fills from the right as digits are typed: 1000 is 10:00.
    case time
}

/// A big light number to type into, as wide as what is in it.
struct AmountField: View {
    @Binding var text: String
    let kind: AmountKind
    var prompt = "0"
    var size: CGFloat = 23
    /// Something is still to be filled in here.
    var isMarked = false
    let label: String
    let identifier: String

    var body: some View {
        TextField(text: $text) {
            Text(prompt).font(.dm(prompt.first?.isLetter == true ? 17 : size, .light)).foregroundStyle(Theme.placeholder)
        }
        .font(.dm(size, .light))
        .foregroundStyle(Theme.foreground)
        .keyboardType(kind == .number ? .decimalPad : .numberPad)
        .fixedSize()
        .frame(minWidth: 14, minHeight: 34, alignment: .leading)
        .padding(.horizontal, isMarked && text.isEmpty ? 8 : 0)
        .background(
            isMarked && text.isEmpty ? Theme.soft : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
        .contentShape(Rectangle())
        .onChange(of: text) { _, new in
            let shown = tidy(new)
            if shown != new { text = shown }
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }

    private func tidy(_ typed: String) -> String {
        switch kind {
        case .number: typed.replacingOccurrences(of: ",", with: ".")
        case .whole: typed
        case .zone: String(typed.filter { "12345".contains($0) }.suffix(1))
        case .time: DurationTyping.text(typed)
        }
    }
}

/// The planned minutes, typed right in the row of big numbers.
struct MinutesStat: View {
    @Binding var minutes: String
    /// What the steps add up to, shown until something is typed.
    var calculated: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                TextField(text: $minutes) {
                    Text(calculated ?? "–").font(.dm(28, .light)).foregroundStyle(Theme.foreground)
                }
                .font(.dm(28, .light))
                .foregroundStyle(Theme.foreground)
                .keyboardType(.decimalPad)
                .fixedSize()
                .accessibilityLabel("Planned time, minutes")
                .accessibilityValue(minutes.isEmpty ? calculated ?? "not set" : minutes)
                .accessibilityIdentifier(AccessibilityID.builderDuration)
                Text("min").font(.dm(16, .medium)).foregroundStyle(Theme.structureText).accessibilityHidden(true)
            }
            Text("planned time").font(.dm(14)).foregroundStyle(Theme.muted).accessibilityHidden(true)
        }
    }
}

/// The three dots of a part.
struct MoreMenu<Items: View>: View {
    let label: String
    let identifier: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu {
            items
        } label: {
            Icon.more.view(22)
                .foregroundStyle(Theme.muted)
                .frame(width: 44, height: 40)
                .contentShape(Rectangle())
        }
        .padding(.trailing, -11)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// A round grey minus or plus.
struct StepperButton: View {
    let icon: Icon
    let label: String
    let identifier: String
    var size: CGFloat = 36
    let action: () -> Void

    var body: some View {
        Button {
            Keyboard.hide()
            action()
        } label: {
            icon.view(18)
                .foregroundStyle(Theme.foreground)
                .frame(width: size, height: size)
                .background(Theme.soft, in: Circle())
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

/// The workout as bars: wide is long, tall is hard.
struct WorkoutShapeView: View {
    let shape: WorkoutShape
    let color: Color
    @State private var selected: Int?

    private let height: CGFloat = 72

    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = shape.bars.count > 60 ? 0.6 : 1.4
            let room = max(0, proxy.size.width - gap * CGFloat(shape.bars.count - 1))
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(shape.bars.enumerated()), id: \.offset) { index, bar in
                    let width = room * bar.width
                    RoundedRectangle(cornerRadius: min(5, width * 0.28), style: .continuous)
                        .fill(fill(bar.tone))
                        .frame(width: width, height: height * bar.height)
                        .opacity(selected == nil || selected == index ? 1 : 0.4)
                }
            }
            .frame(height: height, alignment: .bottom)
        }
        .frame(height: height)
        .holdToRead($selected) { point, size in
            var end = 0.0
            for (index, bar) in shape.bars.enumerated() {
                end += bar.width
                if point.x <= size.width * end { return index }
            }
            return shape.bars.indices.last
        }
        .overlay(alignment: .top) { ReadingTip(text: reading).offset(y: -38) }
        .accessibilityElement()
        .accessibilityLabel("Shape of the workout, \(shape.bars.count) parts")
    }

    private var reading: String? {
        selected.flatMap { shape.bars.indices.contains($0) ? shape.bars[$0].reading : nil }
    }

    private func fill(_ tone: WorkoutShape.Tone) -> Color {
        switch tone {
        case .effort: color
        case .easy: color.opacity(0.26)
        case .rest: .clear
        }
    }
}

private struct KeyboardWatch: ViewModifier {
    @Binding var isShown: Bool

    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                isShown = true
            }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
                isShown = false
            }
    }
}

extension View {
    /// Whether the keyboard is up, for what floats at the bottom.
    func watchesKeyboard(_ isShown: Binding<Bool>) -> some View { modifier(KeyboardWatch(isShown: isShown)) }
}
