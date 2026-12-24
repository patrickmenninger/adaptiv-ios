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
        Text(title)
            .font(.app(.headline))
            .foregroundStyle(Theme.foreground)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A text link to another screen.
struct CoachLink: View {
    let title: String
    let route: AppRoute

    var body: some View {
        NavigationLink(value: route) {
            Text(title)
                .font(.app(.subheadline, .medium))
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
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            if let link = status.link {
                Button {
                    navigator.open(route(link.target))
                } label: {
                    Text(link.title)
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.structureText)
                        .multilineTextAlignment(.leading)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(AccessibilityID.coachStatusLink)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private func route(_ target: CoachPage.Status.Target) -> AppRoute {
        switch target {
        case .settings: .settings
        case .goals: .goals
        case .goal(let id): .goal(id)
        }
    }
}

/// "Minor" or "Major", in words.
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
                .font(.app(.subheadline, .semibold))
                .foregroundStyle(Theme.foreground)
            ChipView(label, color: isMinor ? Theme.info : Theme.warn)
        }
    }
}

struct CoachPendingCard: View {
    let row: CoachPage.Pending

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoachClassification(title: row.title, label: row.classification, isMinor: row.isMinor)
            Text(row.subject)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
            if let blocked = row.blocked {
                Text(blocked)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.warn)
            }
            Text(row.rationale)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
                .lineLimit(3)
            CoachLink(title: row.linkTitle, route: AppRoute(row.target))
                .accessibilityIdentifier(AccessibilityID.coachProposal(row.id.uuidString.lowercased()))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

struct CoachDecidedCard: View {
    let row: CoachPage.Decided

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            CoachClassification(title: row.title, label: row.classification, isMinor: row.isMinor)
            status
                .font(.app(.subheadline))
            Text(row.subject)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
            if let note = row.note {
                Text(note)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            CoachLink(title: CoachPage.detailsLink, route: AppRoute(row.target))
                .accessibilityIdentifier(AccessibilityID.coachProposal(row.id.uuidString.lowercased()))
            ForEach(row.workouts) { workout in
                CoachLink(title: workout.title, route: .workout(workout.id))
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }

    private var status: Text {
        let word = Text(row.status).fontWeight(.medium).foregroundStyle(Theme.foreground)
        guard let time = row.time else { return word }
        return Text("\(word) \(Text(time).foregroundStyle(Theme.muted))")
    }
}
