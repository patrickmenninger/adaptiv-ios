import AdaptivKit
import SwiftUI

enum LiveTab: Hashable {
    case workout, notes

    static let all: [(value: LiveTab, title: String)] = [(.workout, "Workout"), (.notes, "Notes")]
}

/// The workout in progress: a card over the whole height that the arrow makes small again. Its top row, name,
/// big numbers and tabs are the same for lifting and cardio.
struct LiveCard<Options: View, Stats: View, Page: View, Bottom: View>: View {
    let type: String
    let title: String
    let date: String?
    let isPaused: Bool
    /// Nil while there is no log to act on.
    let togglePause: (() -> Void)?
    let finish: () -> Void
    let isBusy: Bool
    @Binding var tab: LiveTab
    let refresh: () async -> Void
    @ViewBuilder let options: Options
    @ViewBuilder let stats: Stats
    @ViewBuilder let page: (ScrollViewProxy) -> Page
    @ViewBuilder let bottom: Bottom

    @Environment(AppNavigator.self) var navigator
    @Environment(\.dismiss) var dismiss

    var body: some View {
        VStack(spacing: 0) {
            top
            ScrollViewReader { proxy in
                ScrollView {
                    // A plain stack, so that every part exists for VoiceOver.
                    VStack(alignment: .leading, spacing: 0) {
                        PageTitle(
                            icon: WorkoutStyle.icon(type), color: WorkoutStyle.color(type), title: title, subtitle: date)
                        if togglePause != nil {
                            stats.padding(.top, 18)
                            UnderlineTabs(tabs: LiveTab.all, selection: $tab).padding(.top, 14)
                        }
                        page(proxy)
                    }
                    .padding(.horizontal, 22)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
                .refreshable { await refresh() }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 34, topTrailingRadius: 34, style: .continuous)
                .fill(Theme.bg)
                .ignoresSafeArea(edges: .bottom)
        }
        .padding(.top, 6)
        .background {
            ZStack {
                Sky()
                Theme.scrim.ignoresSafeArea()
            }
        }
        .ownTop()
        .topOnSky()
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { Keyboard.hide() }
            }
        }
        .onAppear { navigator.hidesBar = true }
        .onDisappear { navigator.hidesBar = false }
    }

    private var top: some View {
        HStack(spacing: 10) {
            CircleButton(icon: .chevronDown, label: "Make small", identifier: "live.minimise") { dismiss() }
            Spacer()
            if let togglePause {
                Menu { options } label: { CircleIcon(icon: .more) }
                    .accessibilityLabel("Workout options")
                    .accessibilityIdentifier(AccessibilityID.loggerOptions)
                CircleButton(
                    icon: isPaused ? .play : .pause, label: isPaused ? "Resume workout" : "Pause workout",
                    identifier: AccessibilityID.loggerPause, action: togglePause)
                Button("Finish", action: finish)
                    .buttonStyle(.pill())
                    .accessibilityIdentifier(AccessibilityID.loggerFinish)
            }
        }
        .disabled(isBusy)
        .padding(.horizontal, 22)
        .padding(.top, 14)
        .padding(.bottom, 4)
    }
}

/// The time the workout has run, counting.
struct ElapsedStat: View {
    let log: SessionLog

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            Stat(
                value: SessionClock.clock(log.elapsedSeconds(now: context.date)),
                label: log.isPaused ? "paused" : "elapsed")
        }
        .monospacedDigit()
    }
}

/// The black bar at the bottom of a workout in progress.
struct LiveBar<Content: View>: View {
    var note: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 6) {
            if let note {
                Text(note)
                    .font(.dm(13, .medium))
                    .foregroundStyle(Theme.muted)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier(AccessibilityID.restNote)
            }
            HStack(spacing: 10) { content }
                .foregroundStyle(.white)
                .padding(.leading, 24)
                .padding(.trailing, 9)
                .frame(minHeight: 62)
                .background(Theme.nav, in: Capsule())
                .shadow(color: .black.opacity(0.24), radius: 13, y: 10)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 8)
        .background(alignment: .bottom) { BottomFade() }
        // The bar must leave room for the workout at the largest text sizes.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}

/// White words on the black bar.
struct LiveBarButton: View {
    let title: String
    let label: String
    let identifier: String
    var isMain = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.dm(isMain ? 15 : 16, isMain ? .semibold : .medium))
                .foregroundStyle(isMain ? Color(red: 27 / 255, green: 30 / 255, blue: 36 / 255) : .white)
                .padding(.horizontal, isMain ? 19 : 8)
                .frame(minWidth: 44, minHeight: 44)
                .background(isMain ? .white : .clear, in: Capsule())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .lineLimit(1)
        .fixedSize()
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}
