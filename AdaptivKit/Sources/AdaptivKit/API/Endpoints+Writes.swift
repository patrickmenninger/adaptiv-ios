import Foundation

// Every write throws `WriteFailure`, which says whether it may have happened.

extension APIClient {
    // MARK: - Planned workouts

    public func createWorkout(_ body: CreateWorkoutBody) async throws(WriteFailure) -> PlannedDates {
        try await write("v1/workouts/create", body: body)
    }

    public func startAdhoc(_ body: StartAdhocBody) async throws(WriteFailure) -> SessionStarted {
        try await write("v1/workouts/start-adhoc", body: body)
    }

    public func reviseWorkout(_ id: UUID, _ body: ReviseBody) async throws(WriteFailure) -> RevisionResult {
        try await write("v1/workouts/\(id.wire)/revise", body: body)
    }

    public func rescheduleWorkout(_ id: UUID, _ body: RescheduleBody) async throws(WriteFailure) -> RevisionResult {
        try await write("v1/workouts/\(id.wire)/reschedule", body: body)
    }

    public func deleteWorkout(_ id: UUID, _ body: DeleteBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/workouts/\(id.wire)/delete", body: body)
    }

    public func skipWorkout(_ id: UUID, _ body: SkipBody) async throws(WriteFailure) -> WorkoutStatusResult {
        try await write("v1/workouts/\(id.wire)/skip", body: body)
    }

    public func unskipWorkout(_ id: UUID) async throws(WriteFailure) -> WorkoutStatusResult {
        try await write("v1/workouts/\(id.wire)/unskip", body: EmptyBody())
    }

    // MARK: - Sessions

    public func startSession(plannedWorkoutId: UUID) async throws(WriteFailure) -> StartSessionResult {
        try await write("v1/sessions/start", body: PlannedWorkoutBody(plannedWorkoutId: plannedWorkoutId))
    }

    public func discardSession(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/sessions/\(id.wire)/discard", body: EmptyBody())
    }

    /// Sends the whole log. Safe to repeat: a finished session answers with its stored status.
    public func finishSession(_ id: UUID, _ body: FinishBody) async throws(WriteFailure) -> FinishResult {
        try await write("v1/sessions/\(id.wire)/finish", body: body)
    }

    public func saveSessionNotes(_ id: UUID, _ notes: SessionNotesInput) async throws(WriteFailure) -> IDResult {
        try await write("v1/sessions/\(id.wire)/notes", body: notes)
    }

    public func saveSessionTimes(_ id: UUID, _ body: TimesBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/sessions/\(id.wire)/times", body: body)
    }

    public func saveCardioResults(_ id: UUID, _ results: CardioResults) async throws(WriteFailure) -> IDResult {
        try await write("v1/sessions/\(id.wire)/cardio-results", body: results)
    }

    /// A new workout for today from a finished session.
    public func copySession(_ id: UUID) async throws(WriteFailure) -> SessionStarted {
        try await write("v1/sessions/\(id.wire)/copy", body: EmptyBody())
    }

    // MARK: - General workouts

    public func createTemplate(_ body: TemplateBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/templates/create", body: body)
    }

    public func updateTemplate(_ id: UUID, _ body: TemplateBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/templates/\(id.wire)/update", body: body)
    }

    public func archiveTemplate(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/templates/\(id.wire)/archive", body: EmptyBody())
    }

    public func restoreTemplate(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/templates/\(id.wire)/restore", body: EmptyBody())
    }

    public func assignTemplate(_ id: UUID, _ body: AssignBody) async throws(WriteFailure) -> AssignResult {
        try await write("v1/templates/\(id.wire)/assign", body: body)
    }

    public func startTemplate(_ id: UUID) async throws(WriteFailure) -> SessionStarted {
        try await write("v1/templates/\(id.wire)/start", body: EmptyBody())
    }

    // MARK: - Exercises

    public func addFromCatalog(_ body: AddFromCatalogBody) async throws(WriteFailure) -> AddedExercises {
        try await write("v1/exercises/add-from-catalog", body: body)
    }

    // MARK: - Garmin activities

    public func completeFromActivity(
        _ activityId: UUID, plannedWorkoutId: UUID
    ) async throws(WriteFailure) -> ActivityWritten {
        try await write(
            "v1/activities/\(activityId.wire)/complete",
            body: PlannedWorkoutBody(plannedWorkoutId: plannedWorkoutId))
    }

    public func addWorkoutFromActivity(_ activityId: UUID) async throws(WriteFailure) -> ActivityAdded {
        try await write("v1/activities/\(activityId.wire)/add-workout", body: EmptyBody())
    }

    public func replaceWithActivity(
        _ activityId: UUID, plannedWorkoutId: UUID
    ) async throws(WriteFailure) -> ActivityAdded {
        try await write(
            "v1/activities/\(activityId.wire)/replace",
            body: PlannedWorkoutBody(plannedWorkoutId: plannedWorkoutId))
    }

    public func dismissActivity(_ activityId: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/activities/\(activityId.wire)/dismiss", body: EmptyBody())
    }
}
