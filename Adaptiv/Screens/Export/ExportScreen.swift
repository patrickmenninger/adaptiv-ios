import AdaptivKit
import SwiftUI

/// The web app's Export page: the CSV datasets, each handed to the share sheet as a file.
struct ExportScreen: View {
    @Environment(SessionModel.self) private var session
    @Environment(DataChanges.self) private var changes
    @State private var model = RemoteViewModel<ExportViewData>()
    @State private var downloads = ExportModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text(ExportText.subtitle)
                    .font(.app(.subheadline))
                    .foregroundStyle(Theme.muted)
                Text(
                    "\(ExportText.introStart)\(Text(ExportText.introColumn).monospaced())\(ExportText.introEnd)"
                )
                .font(.app(.subheadline))
                .foregroundStyle(Theme.muted)
                content
            }
            .padding(16)
        }
        .refreshable { await refresh() }
        .screenBackground()
        .navigationTitle(ExportText.title)
        .navigationBarTitleDisplayMode(.inline)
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
                VStack(alignment: .leading, spacing: 4) {
                    NoticeView(tone: .warning, text: "\(ExportText.loadFailed) \(error.message)")
                    if error.isRetryable {
                        Button("Try again") { retry() }
                            .font(.app(.subheadline, .medium))
                            .foregroundStyle(Theme.structureText)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier(AccessibilityID.errorRetry)
                    }
                }
            }
            list(value.datasets)
        } else if let error = model.state.error {
            ErrorView(
                title: ExportText.loadFailed, message: error.message,
                retry: error.isRetryable ? { retry() } : nil)
        } else {
            LoadingCards(count: 4)
        }
    }

    private func list(_ datasets: [ExportViewData.Dataset]) -> some View {
        VStack(spacing: 0) {
            ForEach(datasets) { dataset in
                if dataset.id != datasets.first?.id { RowDivider() }
                row(dataset)
            }
        }
        .padding(.horizontal, 16)
        .card()
    }

    private func row(_ dataset: ExportViewData.Dataset) -> some View {
        let isDownloading = downloads.downloading == dataset.key
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                download(dataset.key)
            } label: {
                HStack(spacing: 14) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(dataset.title)
                            .font(.app(.subheadline, .medium))
                            .foregroundStyle(Theme.foreground)
                        Text(dataset.description)
                            .font(.app(.footnote))
                            .foregroundStyle(Theme.muted)
                    }
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    Group {
                        if isDownloading {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.down.to.line")
                                .fontWeight(.semibold)
                                .foregroundStyle(Theme.structureText)
                        }
                    }
                    .frame(width: 40, height: 40)
                    .background(Theme.structure.opacity(0.25), in: Circle())
                }
                .padding(.vertical, 12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(downloads.downloading != nil)
            .accessibilityLabel(ExportText.downloadLabel(dataset.title))
            .accessibilityValue(isDownloading ? "Downloading" : "")
            .accessibilityHint(dataset.description)
            .accessibilityIdentifier(AccessibilityID.exportRow(dataset.key))
            if let problem = downloads.problems[dataset.key] {
                Text(problem)
                    .font(.app(.footnote))
                    .foregroundStyle(Theme.danger)
                    .accessibilityIdentifier(AccessibilityID.exportProblem(dataset.key))
                Button("Try again") { download(dataset.key) }
                    .font(.app(.subheadline, .medium))
                    .foregroundStyle(Theme.structureText)
                    .frame(minHeight: 44)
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
