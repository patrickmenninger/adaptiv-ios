import AdaptivKit
import SwiftUI
import UIKit

/// A page under the Settings tab: a link back that names the page before, a big title, the content.
struct SettingsScaffold<Trailing: View, Content: View>: View {
    let title: String
    /// Something is on its way that leaving would lose.
    var isLocked = false
    @ViewBuilder var trailing: () -> Trailing
    @ViewBuilder var content: () -> Content

    // Not private, or the memberwise initializer would be.
    @Environment(\.dismiss) var dismiss
    @Environment(AppNavigator.self) var navigator
    /// Kept from when the page appeared: the path changes while it is under another one.
    @State var parent: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                backLink
                Spacer(minLength: 0)
                trailing()
            }
            .padding(.horizontal, 22)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text(title)
                        .font(.dm(30, .bold))
                        .foregroundStyle(Theme.foreground)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.bottom, 10)
                    content()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .screenBackground()
        .ownTop()
        .swipeBack(isOff: isLocked)
        .onAppear { if parent == nil { parent = parentName } }
    }

    private var backLink: some View {
        Button {
            dismiss()
        } label: {
            HStack(spacing: 4) {
                Icon.chevronLeft.view(20)
                Text(parent ?? parentName)
                    .font(.dm(17, .medium))
            }
            .foregroundStyle(Theme.structureText)
            .padding(.leading, -6)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isLocked)
        .opacity(isLocked ? 0.5 : 1)
        .accessibilityLabel("Back to \(parent ?? parentName)")
        .accessibilityIdentifier("page.back")
    }

    private var parentName: String {
        let path = navigator.path
        guard path.count > 1 else { return navigator.tab == .settings ? "Settings" : "Back" }
        return switch path[path.count - 2] {
        case .settingsPage(let page): page.title
        case .settings: SettingsPage.coach.title
        case .coach: "Coach"
        case .integrations: "Connections"
        case .export: ExportText.title
        default: "Back"
        }
    }
}

extension SettingsScaffold where Trailing == EmptyView {
    init(title: String, isLocked: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.init(title: title, isLocked: isLocked, trailing: { EmptyView() }, content: content)
    }
}

/// Turns the swipe back off, which the hidden navigation bar would otherwise keep.
private struct SwipeBackSwitch: UIViewControllerRepresentable {
    let isOff: Bool

    final class Controller: UIViewController {
        var isOff = false { didSet { apply() } }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        func apply() {
            guard let navigation = navigationController else { return }
            navigation.interactivePopGestureRecognizer?.isEnabled = !isOff
            if #available(iOS 26, *) {
                navigation.interactiveContentPopGestureRecognizer?.isEnabled = !isOff
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            isOff = false
        }
    }

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) { controller.isOff = isOff }
}

extension View {
    fileprivate func swipeBack(isOff: Bool) -> some View {
        background { SwipeBackSwitch(isOff: isOff).frame(width: 0, height: 0).accessibilityHidden(true) }
    }
}

/// A row: its name with a line under it, and at the end what it is set to. A hairline closes it. At the
/// largest text sizes the end goes under the name.
struct SettingsLine<Trailing: View>: View {
    let title: String
    var subtitle: String?
    var titleColor = Theme.foreground
    var height: CGFloat = 56
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dynamicTypeSize) var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 14))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dm(17, .medium)).foregroundStyle(titleColor)
                if let subtitle {
                    Text(subtitle).font(.dm(14)).foregroundStyle(Theme.muted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) { Hairline() }
    }
}

extension SettingsLine where Trailing == EmptyView {
    init(title: String, subtitle: String? = nil, titleColor: Color = Theme.foreground, height: CGFloat = 56) {
        self.init(title: title, subtitle: subtitle, titleColor: titleColor, height: height) { EmptyView() }
    }
}

/// What a row is set to, and the chevron of a row that opens something.
struct SettingsValue: View {
    var text: String?
    var color = Theme.muted
    var isSaving = false
    var opens = true

    var body: some View {
        HStack(spacing: 8) {
            if isSaving {
                ProgressView().accessibilityLabel("Saving…")
            }
            if let text {
                Text(text).font(.dm(16)).foregroundStyle(color).multilineTextAlignment(.trailing)
            }
            if opens {
                Icon.chevronRight.view(14).foregroundStyle(Theme.muted)
            }
        }
    }
}

/// A short remark under rows.
struct SettingsNote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.dm(14))
            .foregroundStyle(Theme.muted)
            .padding(.top, 14)
    }
}

/// A blue text button on its own line.
struct SettingsLink: View {
    let title: String
    var color = Theme.structureText
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.dm(16, .semibold))
                .foregroundStyle(color)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Saved data shown while the newest could not be read.
struct SettingsStaleNotice: View {
    let text: String
    let retry: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            NoticeView(tone: .warning, text: text)
            if let retry {
                SettingsLink(title: "Try again", action: retry)
                    .accessibilityIdentifier(AccessibilityID.errorRetry)
            }
        }
        .padding(.bottom, 8)
    }
}
