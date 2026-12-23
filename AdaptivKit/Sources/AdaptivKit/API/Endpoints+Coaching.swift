import Foundation

// Recovery, goals, plans and the coach: their reads and writes.

extension RecoveryViewData: APIView {
    public static var path: String { "v1/views/recovery" }
}

extension GoalsViewData: APIView {
    public static var path: String { "v1/views/goals" }
}

extension CoachViewData: APIView {
    public static var path: String { "v1/views/coach" }
}

extension ViewRequest where Response == RecoveryViewData {
    public static func recovery(_ range: RecoveryRange = .month) -> Self {
        Self(path: RecoveryViewData.path, query: rangeQuery(range))
    }
}

extension ViewRequest where Response == RecoveryGarminViewData {
    public static func recoveryGarmin(_ range: RecoveryRange = .month) -> Self {
        Self(path: "v1/views/recovery/garmin", query: rangeQuery(range))
    }
}

extension ViewRequest where Response == GoalViewData {
    public static func goal(_ id: UUID) -> Self {
        Self(path: "v1/views/goals/\(id.wire)")
    }
}

extension ViewRequest where Response == PlanRequestViewData {
    public static func planRequest(goalID: UUID) -> Self {
        Self(path: "v1/views/goals/\(goalID.wire)/plan")
    }
}

extension ViewRequest where Response == PlanReviewViewData {
    public static func planReview(goalID: UUID, proposalID: UUID) -> Self {
        Self(path: "v1/views/goals/\(goalID.wire)/plan/\(proposalID.wire)")
    }
}

extension ViewRequest where Response == ReportsViewData {
    /// - Parameter before: `nextCursor` of the page before, for older reviews.
    public static func coachReports(before: String? = nil) -> Self {
        Self(path: "v1/views/coach/reports", query: before.map { [URLQueryItem(name: "before", value: $0)] } ?? [])
    }
}

extension ViewRequest where Response == ReportViewData {
    public static func coachReport(_ id: UUID) -> Self {
        Self(path: "v1/views/coach/reports/\(id.wire)")
    }
}

extension ViewRequest where Response == ProposalViewData {
    public static func coachProposal(_ id: UUID) -> Self {
        Self(path: "v1/views/coach/proposals/\(id.wire)")
    }
}

extension ViewRequest where Response == MemoryViewData {
    public static var coachMemory: Self { Self(path: "v1/views/coach/memory") }
}

private func rangeQuery(_ range: RecoveryRange) -> [URLQueryItem] {
    [URLQueryItem(name: "range", value: String(range.rawValue))]
}

extension APIClient {
    // MARK: - Goals

    /// Not safe to repeat: a second call adds a second goal.
    public func createGoal(_ body: GoalBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/goals/create", body: body)
    }

    public func updateGoal(_ id: UUID, _ body: GoalUpdateBody) async throws(WriteFailure) -> GoalUpdated {
        try await write("v1/goals/\(id.wire)/update", body: body)
    }

    public func setGoalStatus(_ id: UUID, _ status: GoalStatus) async throws(WriteFailure) -> GoalStatusResult {
        try await write("v1/goals/\(id.wire)/status", body: GoalStatusBody(status: status))
    }

    public func makeGoalPrimary(_ id: UUID) async throws(WriteFailure) -> MadePrimary {
        try await write("v1/goals/\(id.wire)/make-primary", body: EmptyBody())
    }

    /// Not safe to repeat: a second call adds a second milestone.
    public func createMilestone(goalID: UUID, _ body: MilestoneBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/goals/\(goalID.wire)/milestones/create", body: body)
    }

    public func updateMilestone(
        goalID: UUID, milestoneID: UUID, _ body: MilestoneBody
    ) async throws(WriteFailure) -> IDResult {
        try await write("v1/goals/\(goalID.wire)/milestones/\(milestoneID.wire)/update", body: body)
    }

    public func deleteMilestone(goalID: UUID, milestoneID: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/goals/\(goalID.wire)/milestones/\(milestoneID.wire)/delete", body: EmptyBody())
    }

    // MARK: - Plan requests, plans and plan proposals

    public func requestPlan(goalID: UUID, _ body: PlanRequestBody) async throws(WriteFailure) -> CoachStarted {
        try await write("v1/goals/\(goalID.wire)/plan-requests/create", body: body)
    }

    public func cancelPlanRequest(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/plan-requests/\(id.wire)/cancel", body: EmptyBody())
    }

    public func retryPlanRequest(_ id: UUID) async throws(WriteFailure) -> CoachStarted {
        try await write("v1/plan-requests/\(id.wire)/retry", body: EmptyBody())
    }

    public func cancelPlan(_ id: UUID, _ body: PlanCancelBody) async throws(WriteFailure) -> PlanCancelled {
        try await write("v1/plans/\(id.wire)/cancel", body: body)
    }

    public func applyPlanProposal(_ id: UUID, _ body: PlanDecisions) async throws(WriteFailure) -> PlanApplied {
        try await write("v1/plan-proposals/\(id.wire)/apply", body: body)
    }

    public func rejectPlanProposal(_ id: UUID, _ body: PlanRejectBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/plan-proposals/\(id.wire)/reject", body: body)
    }

    /// The id answered is the new request's.
    public func requestPlanChanges(_ id: UUID, _ body: PlanChangesBody) async throws(WriteFailure) -> CoachStarted {
        try await write("v1/plan-proposals/\(id.wire)/request-changes", body: body)
    }

    // MARK: - Coach proposals and memory

    public func approveCoachProposal(_ id: UUID) async throws(WriteFailure) -> ProposalApproved {
        try await write("v1/coach/proposals/\(id.wire)/approve", body: EmptyBody())
    }

    public func rejectCoachProposal(_ id: UUID, _ body: ProposalRejectBody) async throws(WriteFailure) -> IDResult {
        try await write("v1/coach/proposals/\(id.wire)/reject", body: body)
    }

    public func deleteCoachMemory(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/coach/memory/\(id.wire)/delete", body: EmptyBody())
    }
}
