import AdaptivKit
import SwiftUI

/// The CSV datasets, each handed to the share sheet as a file.
struct ExportScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = RemoteViewModel<ExportViewData>()
    @State private var downloads = ExportModel()

    var body: some View {
        SettingsScaffold(title: ExportText.title) {
            content
        }
        .refreshable { await refresh() }
        .task(id: loadKey) { await load() }
        .onReturnToForeground { Task { await load() } }
        .onDisappear { downloads.leave() }
        .background {
            SharePresenter(item: downloads.shared, finished: { finish($0) })
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var content: some View {
        if let value = model.value {
            if let error = model.state.error {
                SettingsStaleNotice(
                    text: "\(ExportText.loadFailed) \(error.message)",
                    retry: error.isRetryable ? { retry() } : nil)
            }
            ForEach(value.datasets) { row($0) }
            SettingsNote(
                text: "\(ExportText.subtitle) \(ExportText.introStart)\(ExportText.introColumn)\(ExportText.introEnd)")
        } else if let error = model.state.error {
            ErrorView(
                title: ExportText.loadFailed, message: error.message,
                retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    private func row(_ dataset: ExportViewData.Dataset) -> some View {
        let isDownloading = downloads.downloading == dataset.key
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                download(dataset.key)
            } label: {
                SettingsLine(title: dataset.title) {
                    if isDownloading {
                        ProgressView()
                    } else {
                        Icon.download.view(20)
                            .foregroundStyle(Theme.structureText)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(downloads.downloading != nil)
            .accessibilityLabel(ExportText.downloadLabel(dataset.title))
            .accessibilityValue(isDownloading ? "Downloading" : "")
            .accessibilityHint(dataset.description)
            .accessibilityIdentifier(AccessibilityID.exportRow(dataset.key))
            if let problem = downloads.problems[dataset.key] {
                Text(problem)
                    .font(.dm(14))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.exportProblem(dataset.key))
                SettingsLink(title: "Try again") { download(dataset.key) }
                    .disabled(downloads.downloading != nil)
                    .accessibilityIdentifier(AccessibilityID.exportRetry(dataset.key))
            }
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

    private func download(_ key: String) {
        guard case .signedIn(let userId, _) = session.state, let dependencies = session.dependencies else { return }
        downloads.download(key, userId: userId, dependencies: dependencies)
    }

    private func finish(_ id: UUID) {
        guard let dependencies = session.dependencies else { return }
        downloads.finishSharing(id, files: dependencies.exports)
    }
}
