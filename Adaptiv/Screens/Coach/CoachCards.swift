import AdaptivKit
import SwiftUI

extension AppRoute {
    init(_ target: CoachProposalTarget) {
        switch target {
        case .planReview(let goalID, let proposalID): self = .planReview(goalID: goalID, proposalID: proposalID)
        case .proposal(let id): self = .coachProposal(id)
        }
    }
}

struct CoachHeading: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        SectionTitle(title: title)
    }
}

/// A text link to another screen.
struct CoachLink: View {
    let title: String
    let route: AppRoute

    var body: some View {
        NavigationLink(value: route) {
            Text(title)
                .font(.dm(15, .semibold))
                .foregroundStyle(Theme.structureText)
                .multilineTextAlignment(.leading)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// "Weekly coaching is paused", with the reason.
struct CoachStatusCard: View {
    let status: CoachPage.Status
    // Not private, or the memberwise initializer would be.
    @Environment(AppNavigator.self) var navigator

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoachHeading(CoachPage.pausedTitle)
            if let text = status.text {
                Text(text)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            if let link = status.link {
                SettingsLink(title: link.title) { navigator.open(route(link.target)) }
                    .accessibilityIdentifier(AccessibilityID.coachStatusLink)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func route(_ target: CoachPage.Status.Target) -> AppRoute {
        switch target {
        case .settings: .settings
        case .goals: .goals
        case .goal(let id): .goal(id)
        }
    }
}

/// A proposal's kind, and "Minor" or "Major" in words.
private struct CoachClassification: View {
    let title: String
    let label: String
    let isMinor: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            Text(title)
                .font(.dm(17, .semibold))
                .foregroundStyle(Theme.foreground)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(label)
                .font(.dm(14, .semibold))
                .foregroundStyle(isMinor ? Theme.info : Theme.warn)
        }
    }
}

struct CoachPendingCard: View {
    let row: CoachPage.Pending

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CoachClassification(title: row.title, label: row.classification, isMinor: row.isMinor)
            Text(row.subject)
                .font(.dm(16))
                .foregroundStyle(Theme.foreground)
            if let blocked = row.blocked {
                Text(blocked)
                    .font(.dm(15))
                    .foregroundStyle(Theme.warn)
            }
            Text(row.rationale)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
                .lineLimit(3)
            CoachLink(title: row.linkTitle, route: AppRoute(row.target))
                .accessibilityIdentifier(AccessibilityID.coachProposal(row.id.uuidString.lowercased()))
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

struct CoachDecidedCard: View {
    let row: CoachPage.Decided

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CoachClassification(title: row.title, label: row.classification, isMinor: row.isMinor)
            status
                .font(.dm(14))
            Text(row.subject)
                .font(.dm(16))
                .foregroundStyle(Theme.foreground)
            if let note = row.note {
                Text(note)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            CoachLink(title: CoachPage.detailsLink, route: AppRoute(row.target))
                .accessibilityIdentifier(AccessibilityID.coachProposal(row.id.uuidString.lowercased()))
            ForEach(row.workouts) { workout in
                CoachLink(title: workout.title, route: .workout(workout.id))
            }
        }
        .padding(.top, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private var status: Text {
        let word = Text(row.status).fontWeight(.medium).foregroundStyle(Theme.foreground)
        guard let time = row.time else { return word }
        return Text("\(word) \(Text(time).foregroundStyle(Theme.muted))")
    }
}
