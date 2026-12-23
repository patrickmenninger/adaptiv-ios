import AdaptivKit
import Foundation
import Observation
import os

/// The Export page's one download at a time and the file it hands to the share sheet. The exported data
/// is never logged or cached; the file is removed when the sheet is done with it.
@MainActor
@Observable
final class ExportModel {
    struct Shared: Equatable, Identifiable {
        let id = UUID()
        let url: URL
    }

    /// The key of the dataset on its way.
    private(set) var downloading: String?
    /// By dataset key.
    private(set) var problems: [String: String] = [:]
    private(set) var shared: Shared?
    @ObservationIgnored private var task: Task<Void, Never>?
    /// Only the newest download may change anything.
    @ObservationIgnored private var latest = 0

    func download(_ dataset: String, userId: String, dependencies: AppDependencies) {
        guard downloading == nil else { return }
        downloading = dataset
        problems[dataset] = nil
        shared = nil
        latest += 1
        let request = latest
        task = Task { await run(dataset, request: request, userId: userId, dependencies: dependencies) }
    }

    /// The share sheet is finished or dismissed.
    func finishSharing(_ id: UUID, files: ExportFiles) {
        guard let shared, shared.id == id else { return }
        remove(shared.url, files: files)
        self.shared = nil
    }

    /// The page is left: a download stops quietly. A file that is being shared stays until the sheet is
    /// done with it.
    func leave() {
        latest += 1
        task?.cancel()
        downloading = nil
    }

    private func run(_ dataset: String, request: Int, userId: String, dependencies: AppDependencies) async {
        defer { if request == latest { downloading = nil } }
        // Tells a sign-out or another user apart from the one who asked.
        guard let ticket = await dependencies.cache.ticket(for: userId) else { return }
        let files = dependencies.exports
        do {
            // What an earlier export left behind.
            try files.removeAll()
        } catch {
            Self.logFailure("Removing old exports", error)
        }
        do {
            let file = try await dependencies.api.exportCSV(dataset)
            guard await dependencies.cache.isCurrent(ticket), request == latest, !Task.isCancelled else { return }
            let url: URL
            do {
                url = try files.write(file)
            } catch {
                Self.logFailure("Writing an export", error)
                problems[dataset] = ExportText.fileFailed
                return
            }
            guard await dependencies.cache.isCurrent(ticket), request == latest, !Task.isCancelled else {
                remove(url, files: files)
                return
            }
            shared = Shared(url: url)
        } catch {
            guard request == latest, !Task.isCancelled else { return }
            problems[dataset] = UserFacingError(error)?.message
        }
    }

    private func remove(_ url: URL, files: ExportFiles) {
        do {
            try files.remove(url)
        } catch {
            Self.logFailure("Removing an export", error)
        }
    }

    /// The type only: nothing of a file or an answer goes into the log.
    private static func logFailure(_ what: String, _ error: any Error) {
        Logger(subsystem: "Adaptiv", category: "export")
            .error("\(what, privacy: .public) failed: \(String(describing: type(of: error)), privacy: .public)")
    }
}
