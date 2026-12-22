import AdaptivKit
import Observation

/// Sends one change to the library and reads the screen again. A write is never sent twice.
@MainActor
@Observable
final class ExerciseWriteModel {
    enum Outcome {
        case saved
        case failed(WriteFailure)
        /// Another write is running, so this one was not sent.
        case ignored
    }

    private(set) var running: ExerciseWrite?
    /// The revision of `DataChanges` for which the screen was already read here.
    @ObservationIgnored private var loadedRevision: Int?

    /// Whether the screen can skip reading for this revision. True once.
    func takeLoaded(revision: Int?) -> Bool {
        guard let revision, revision == loadedRevision else { return false }
        loadedRevision = nil
        return true
    }

    /// - Parameter reload: Reads the screen's view again; false if that failed.
    func perform(
        _ write: ExerciseWrite, api: APIClient, changes: DataChanges, reload: @MainActor () async -> Bool
    ) async -> Outcome {
        guard running == nil else { return .ignored }
        running = write
        defer { running = nil }

        do throws(WriteFailure) {
            try await send(write, api: api)
        } catch {
            var isDone = false
            // No answer came: the library, archived ones included, says whether it was saved. If it
            // cannot be read, that cannot be told and the failure is shown.
            if case .uncertain = error,
                let library = try? await api.read(ViewRequest.exercises(includeArchived: true))
            {
                isDone = write.tookEffect(in: library.exercises)
            }
            if error.requiresReload { await reloadAndMark(reload, changes: changes) }
            return isDone ? .saved : .failed(error)
        }
        await reloadAndMark(reload, changes: changes)
        return .saved
    }

    private func reloadAndMark(_ reload: @MainActor () async -> Bool, changes: DataChanges) async {
        let isLoaded = await reload()
        changes.changed()
        // After a failed read the screen's own load still tries.
        if isLoaded { loadedRevision = changes.revision }
    }

    private func send(_ write: ExerciseWrite, api: APIClient) async throws(WriteFailure) {
        switch write {
        case .create(let body):
            _ = try await api.createExercise(body)
        case .update(let id, let body):
            _ = try await api.updateExercise(id, body)
        case .archive(let id):
            _ = try await api.archiveExercise(id)
        case .restore(let id):
            _ = try await api.restoreExercise(id)
        }
    }
}
