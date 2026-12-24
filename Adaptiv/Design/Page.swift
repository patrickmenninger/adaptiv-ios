import SwiftUI
import UIKit

/// The top of a page opened from another: a round back button, and what else the page offers on the right.
/// The system's bar is hidden; swiping back still works.
struct PageTop<Trailing: View>: View {
    var back: (() -> Void)?
    var backIcon = Icon.chevronLeft
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.dismiss) private var dismiss
    @Environment(\.leavePage) private var leavePage

    var body: some View {
        HStack(spacing: 8) {
            CircleButton(icon: backIcon, label: "Back", identifier: "page.back") {
                if let leavePage { leavePage.action() } else if let back { back() } else { dismiss() }
            }
            Spacer()
            trailing()
        }
    }
}

extension PageTop where Trailing == EmptyView {
    init(back: (() -> Void)? = nil) {
        self.init(back: back) { EmptyView() }
    }
}

/// A page's icon, name and date.
struct PageTitle: View {
    let icon: Icon
    let color: Color
    let title: String
    let subtitle: String?

    var body: some View {
        HStack(spacing: 14) {
            icon.view(36).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.dm(28, .bold)).foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                if let subtitle {
                    Text(subtitle).font(.dm(14)).foregroundStyle(Theme.muted)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A big light number with its unit, over a small label.
struct Stat: View {
    let value: String
    var unit: String?
    let label: String
    var size: CGFloat = 28
    var color = Theme.foreground
    var quiet = Theme.muted

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            (Text(value).font(.dm(size, .light)).foregroundStyle(color)
                + Text(unit.map { " \($0)" } ?? "").font(.dm(size > 24 ? 16 : 14)).foregroundStyle(quiet))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label).font(.dm(14)).foregroundStyle(quiet)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A part's title, with what belongs to it on the right.
struct SectionTitle: View {
    let title: String
    var detail: String?
    var size: CGFloat = 18

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.dm(size, .bold)).foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let detail {
                Text(detail).font(.dm(14)).foregroundStyle(Theme.muted)
            }
        }
    }
}

extension View {
    /// A page that draws its own top.
    func ownTop() -> some View {
        toolbar(.hidden, for: .navigationBar)
    }
}

/// Whether the clock at the top stands on the blue sky.
@MainActor
enum StatusBar {
    /// The pages on the sky that are showing. One page appears before the other is gone.
    private static var pages: Set<UUID> = []

    static func set(_ page: UUID, onSky: Bool) {
        let before = pages.isEmpty
        if onSky { pages.insert(page) } else { pages.remove(page) }
        guard pages.isEmpty != before else { return }
        // SwiftUI's own controllers decide the style otherwise, and they do not ask the page.
        UIApplication.shared.setStatusBarStyle(pages.isEmpty ? .default : .lightContent, animated: true)
    }
}

private struct OnSky: ViewModifier {
    let isOn: Bool
    @State private var page = UUID()

    init(isOn: Bool) {
        self.isOn = isOn
    }

    func body(content: Content) -> some View {
        content
            .onAppear { StatusBar.set(page, onSky: isOn) }
            .onChange(of: isOn) { StatusBar.set(page, onSky: isOn) }
            .onDisappear { StatusBar.set(page, onSky: false) }
    }
}

extension View {
    /// The top of this page is the sky or a picture, so the clock is white.
    func topOnSky(_ isOn: Bool = true) -> some View { modifier(OnSky(isOn: isOn)) }
}

/// The system's navigation bar, where a page still has one, in the design's typeface.
@MainActor
enum NavigationBarLook {
    static func apply() {
        func font(_ name: String, _ size: CGFloat, _ style: UIFont.TextStyle) -> UIFont {
            let font = UIFont(name: name, size: size) ?? .systemFont(ofSize: size, weight: .bold)
            return UIFontMetrics(forTextStyle: style).scaledFont(for: font)
        }
        let bar = UINavigationBar.appearance()
        bar.largeTitleTextAttributes = [.font: font("DMSans-Bold", 32, .largeTitle)]
        bar.titleTextAttributes = [.font: font("DMSans-Bold", 17, .headline)]
    }
}

/// Hiding the navigation bar turns the swipe back off; this keeps it.
@MainActor
enum SwipeBack {
    /// Set while a page has something to lose.
    static var isBlocked = false
}

extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1 && !SwipeBack.isBlocked
    }
}
