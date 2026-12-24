import SwiftUI

/// A page opened from another: its own top, a big title and what belongs to it, on the white page.
struct PlainPage<Trailing: View, Content: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                PageTop { trailing() }
                Text(title)
                    .font(.dm(28, .bold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 14)
                if let subtitle {
                    Text(subtitle)
                        .font(.dm(14))
                        .foregroundStyle(Theme.muted)
                        .padding(.top, 2)
                }
                content()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 22)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .screenBackground()
        .ownTop()
    }
}

extension PlainPage where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, subtitle: subtitle, trailing: { EmptyView() }, content: content)
    }
}

/// A form or a list in a sheet: a round close button, what saves it at the top right, and a big title.
struct SheetPage<Trailing: View, Content: View>: View {
    let title: String
    var subtitle: String?
    var closeLabel = "Cancel"
    var closeIdentifier: String
    /// Something is being sent, so there is no way out.
    var isLocked = false
    /// What the close button does where leaving is not free.
    var close: (() -> Void)?
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content
    // Not private, or the memberwise initializer would be.
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                CircleButton(icon: .close, label: closeLabel, identifier: closeIdentifier) {
                    if let close { close() } else { dismiss() }
                }
                .disabled(isLocked)
                .opacity(isLocked ? 0.5 : 1)
                Spacer()
                trailing()
            }
            .padding(.horizontal, 22)
            .padding(.top, 18)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.dm(26, .bold))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle)
                            .font(.dm(14))
                            .foregroundStyle(Theme.muted)
                            .padding(.top, 2)
                    }
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .background(Theme.sheet.ignoresSafeArea())
    }
}

extension SheetPage where Trailing == EmptyView {
    init(
        title: String, subtitle: String? = nil, closeLabel: String = "Cancel", closeIdentifier: String,
        isLocked: Bool = false, close: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content
    ) {
        self.init(
            title: title, subtitle: subtitle, closeLabel: closeLabel, closeIdentifier: closeIdentifier,
            isLocked: isLocked, close: close, trailing: { EmptyView() }, content: content)
    }
}

/// The mark of a row that can be picked: a ring, filled with a check when it is.
struct PickMark: View {
    let isOn: Bool

    var body: some View {
        ZStack {
            if isOn {
                Circle().fill(Theme.primary)
                Icon.check.view(14).foregroundStyle(Theme.onPrimary)
            } else {
                Circle().strokeBorder(Theme.muted2, lineWidth: 1.5)
            }
        }
        .frame(width: 22, height: 22)
        .accessibilityHidden(true)
    }
}

/// A line that can be picked, closed by a hairline.
struct PickRow: View {
    let title: String
    var detail: String?
    let isOn: Bool
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                PickMark(isOn: isOn)
                Text(title)
                    .font(.dm(16, isOn ? .semibold : .regular))
                    .foregroundStyle(Theme.foreground)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let detail {
                    Text(detail).font(.dm(14)).foregroundStyle(Theme.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 6)
            .frame(minHeight: 48)
            .overlay(alignment: .bottom) { Hairline() }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// A name, and under it what it is.
struct FactRow: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.dm(14)).foregroundStyle(Theme.muted)
            Text(value).font(.dm(16)).foregroundStyle(Theme.foreground)
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)
    }
}

/// A line that shows more when tapped.
struct DisclosureLine<Content: View>: View {
    let title: String
    let identifier: String
    @ViewBuilder let content: () -> Content
    @State var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                isOpen.toggle()
            } label: {
                HStack(spacing: 8) {
                    Text(title).font(.dm(16, .medium)).multilineTextAlignment(.leading)
                    Spacer(minLength: 8)
                    (isOpen ? Icon.chevronUp : Icon.chevronDown).view(16).foregroundStyle(Theme.structureText)
                }
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            .accessibilityIdentifier(identifier)
            if isOpen {
                content()
                    .padding(.bottom, 8)
            }
        }
        .overlay(alignment: .bottom) { Hairline() }
    }
}
