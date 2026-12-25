import AdaptivKit
import SwiftUI

/// Every current record, one sport at a time. Holds Garmin values, so kept in memory only.
struct RecordsScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var model = RemoteViewModel<RecordsViewData>(request: .records)
    @State private var sport = RecordSport.lifting

    var body: some View {
        SettingsScaffold(title: "Records") {
            content
        }
        .refreshable { await refresh() }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
    }

    @ViewBuilder private var content: some View {
        let state = model.state
        if let view = state.value {
            if let error = state.error {
                NoticeView(tone: .warning, text: "\(error.title). \(error.message)")
            }
            records(RecordsContent(view))
        } else if let error = state.error {
            ErrorView(title: error.title, message: error.message, retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards()
        }
    }

    @ViewBuilder private func records(_ content: RecordsContent) -> some View {
        if content.isEmpty {
            Text(RecordsContent.emptyTitle)
                .font(.dm(18, .bold))
                .foregroundStyle(Theme.foreground)
                .padding(.top, 8)
            SettingsNote(text: RecordsContent.emptyHint)
            if let since = content.since { SettingsNote(text: since) }
        } else {
            FilterPills(options: RecordSport.allCases.map { ($0, $0.title) }, selection: $sport)
            if sport == .lifting {
                if content.lifting.isEmpty {
                    SettingsNote(text: RecordsContent.noStrength)
                }
                ForEach(content.lifting) { lift($0) }
            } else {
                ForEach(content.cardio(sport)) { effort($0) }
            }
            SettingsNote(text: RecordsContent.closing)
            if let since = content.since { SettingsNote(text: since) }
        }
    }

    private func lift(_ record: LiftRecord) -> some View {
        let group = record.id.uuidString.lowercased()
        let layout =
            typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
        return VStack(alignment: .leading, spacing: 8) {
            ExerciseName(name: record.name, equipment: record.equipment, size: 17, weight: .semibold)
                .foregroundStyle(Theme.foreground)
                .accessibilityAddTraits(.isHeader)
            layout {
                cell(record.oneRep, label: RecordsContent.oneRep)
                    .accessibilityIdentifier(AccessibilityID.recordLine(group, StrengthKind.oneRepMax.rawValue))
                cell(record.bestSet, label: RecordsContent.bestSet)
                    .accessibilityIdentifier(AccessibilityID.recordLine(group, StrengthKind.setVolume.rawValue))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Hairline() }
    }

    private func cell(_ cell: RecordCell?, label: String) -> some View {
        link(cell?.destination) {
            VStack(alignment: .leading, spacing: 2) {
                Text(cell?.value ?? RecordsContent.noRecord)
                    .font(.dm(23))
                    .foregroundStyle(cell == nil ? Theme.muted : Theme.foreground)
                Text(cell.map { "\(label), \($0.date)" } ?? label)
                    .font(.dm(14))
                    .foregroundStyle(Theme.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
    }

    private func effort(_ record: CardioRecord) -> some View {
        link(record.record?.destination) {
            SettingsLine(
                title: record.title, subtitle: record.record?.date,
                titleColor: record.record == nil ? Theme.muted : Theme.foreground, height: 68
            ) {
                Text(record.record?.value ?? RecordsContent.noRecord)
                    .font(.dm(record.record == nil ? 15 : 25))
                    .foregroundStyle(record.record == nil ? Theme.muted : Theme.foreground)
            }
            .accessibilityElement(children: .combine)
        }
        .accessibilityIdentifier(AccessibilityID.recordLine(sport.rawValue, record.id))
    }

    /// Opens the workout or activity a record is from, where there is one.
    @ViewBuilder private func link<Label: View>(
        _ destination: RecordDestination?, @ViewBuilder label: () -> Label
    ) -> some View {
        switch destination {
        case .session(let id)?:
            NavigationLink(value: AppRoute.session(id), label: label).buttonStyle(.plain)
        case .activity(let id)?:
            NavigationLink(value: AppRoute.activity(id), label: label).buttonStyle(.plain)
        case nil:
            label()
        }
    }

    private var loadKey: LoadKey? {
        guard case .signedIn(let userId, _) = session.state else { return nil }
        return LoadKey(userId: userId, revision: changes.revision)
    }

    private func load() async {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        await model.load(userId: userId, api: dependencies.api)
    }

    /// Not tied to the gesture's task, which SwiftUI may cancel when the page redraws.
    private func refresh() async {
        await Task { await load() }.value
    }

    private func retry() {
        Task { await load() }
    }
}
