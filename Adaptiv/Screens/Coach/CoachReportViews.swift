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
                .font(.app(.caption))
                .foregroundStyle(Theme.muted)
            Text(summary)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.foreground)
            if let reportID {
                CoachLink(title: CoachPage.fullReportLink, route: .coachReport(reportID))
                    .accessibilityIdentifier(AccessibilityID.coachFullReport)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
    }
}

/// Reviews, newest first; each opens its page. For use inside a card.
struct CoachReviewRows: View {
    let rows: [CoachReviewRow]

    var body: some View {
        ForEach(rows) { row in
            if row.id != rows.first?.id { RowDivider() }
            NavigationLink(value: AppRoute.coachReport(row.id)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(row.covers)
                        .font(.app(.subheadline, .medium))
                        .foregroundStyle(Theme.foreground)
                    if let summary = row.summary {
                        Text(summary)
                            .font(.app(.subheadline))
                            .foregroundStyle(Theme.muted)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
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
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
            }
            ForEach(recommendations.other) { card in
                CoachRecommendationCard(card: card)
            }
            if !recommendations.eating.isEmpty {
                Text(CoachRecommendations.eatingTitle)
                    .font(.app(.subheadline, .semibold))
                    .foregroundStyle(Theme.foreground)
                    .accessibilityAddTraits(.isHeader)
                ForEach(recommendations.eating) { card in
                    CoachRecommendationCard(card: card)
                }
            }
        }
    }
}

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
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                badge
                if let date = card.date {
                    Text(date)
                        .font(.app(.caption))
                        .foregroundStyle(Theme.muted)
                }
            }
            Text(card.title)
                .font(.app(.subheadline, .medium))
                .foregroundStyle(Theme.foreground)
            Text(card.body)
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
            if let link = card.link {
                CoachLink(title: link.title, route: route(link))
            }
        }
        .padding(12)
        .padding(.leading, 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.soft)
        .overlay(alignment: .leading) {
            Rectangle()
                .fill(color)
                .frame(width: 4)
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var badge: some View {
        HStack(spacing: 4) {
            Text(card.glyph)
                .accessibilityHidden(true)
            Text(card.label)
        }
        .font(.app(.caption, .semibold))
        .foregroundStyle(color)
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(color.opacity(0.15), in: Capsule())
    }

    private func route(_ link: CoachRecommendations.Link) -> AppRoute {
        switch link {
        case .workout(let id): .workout(id)
        case .session(let id): .session(id)
        }
    }
}
