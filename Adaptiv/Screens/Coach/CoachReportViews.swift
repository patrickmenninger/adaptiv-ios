import AdaptivKit
import SwiftUI

/// What a review covers and its summary.
struct CoachReportSummary: View {
    let title: String
    let covers: String
    let summary: String
    /// Set where the full report can be opened.
    var reportID: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            CoachHeading(title)
            Text(covers)
                .font(.dm(14))
                .foregroundStyle(Theme.muted)
            Text(summary)
                .font(.dm(16))
                .foregroundStyle(Theme.foreground)
            if let reportID {
                CoachLink(title: CoachPage.fullReportLink, route: .coachReport(reportID))
                    .accessibilityIdentifier(AccessibilityID.coachFullReport)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Reviews, newest first, each closed by a hairline; each opens its page.
struct CoachReviewRows: View {
    let rows: [CoachReviewRow]

    var body: some View {
        ForEach(rows) { row in
            NavigationLink(value: AppRoute.coachReport(row.id)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.covers)
                        .font(.dm(16, .semibold))
                        .foregroundStyle(Theme.foreground)
                    if let summary = row.summary {
                        Text(summary)
                            .font(.dm(15))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .overlay(alignment: .bottom) { Hairline() }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier(AccessibilityID.coachReview(row.id.uuidString.lowercased()))
        }
    }
}

struct CoachRecommendationsView: View {
    let recommendations: CoachRecommendations

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            CoachHeading(CoachRecommendations.title)
            if recommendations.isEmpty {
                Text(CoachRecommendations.noneText)
                    .font(.dm(15))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(recommendations.other) { card in
                CoachRecommendationCard(card: card)
            }
            if !recommendations.eating.isEmpty {
                Text(CoachRecommendations.eatingTitle)
                    .font(.dm(16, .bold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, 6)
                ForEach(recommendations.eating) { card in
                    CoachRecommendationCard(card: card)
                }
            }
        }
    }
}

/// One recommendation: a line of its severity's colour at the left.
private struct CoachRecommendationCard: View {
    let card: CoachRecommendations.Card

    private var color: Color {
        switch card.style {
        case .info: Theme.info
        case .caution: Theme.warn
        case .important: Theme.danger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 8) {
                badge
                if let date = card.date {
                    Text(date)
                        .font(.dm(13))
                        .foregroundStyle(Theme.muted)
                }
            }
            Text(card.title)
                .font(.dm(16, .semibold))
                .foregroundStyle(Theme.foreground)
            Text(card.body)
                .font(.dm(15))
                .foregroundStyle(Theme.muted)
            if let link = card.link {
                CoachLink(title: link.title, route: route(link))
            }
        }
        .padding(.leading, 15)
        .padding(.vertical, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5).fill(color).frame(width: 3)
        }
    }

    private var badge: some View {
        HStack(spacing: 4) {
            Text(card.glyph)
                .accessibilityHidden(true)
            Text(card.label)
        }
        .font(.dm(13, .semibold))
        .foregroundStyle(color)
    }

    private func route(_ link: CoachRecommendations.Link) -> AppRoute {
        switch link {
        case .workout(let id): .workout(id)
        case .session(let id): .session(id)
        }
    }
}
