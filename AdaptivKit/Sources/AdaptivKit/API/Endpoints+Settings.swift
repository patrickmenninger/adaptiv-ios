import Foundation

// Settings, weight, integrations, export and the week summary: their reads and writes.

extension WeightViewData: APIView {
    public static var path: String { "v1/views/settings/weight" }
}

extension IntegrationsViewData: APIView {
    public static var path: String { "v1/views/integrations" }
}

extension ExportViewData: APIView {
    public static var path: String { "v1/views/export" }
}

extension WeekSummaryViewData: APIView {
    public static var path: String { "v1/views/week-summary" }
}

extension APIClient {
    public func weight() async throws -> WeightViewData {
        try await fetch(WeightViewData.self).value
    }

    public func integrations() async throws -> IntegrationsViewData {
        try await fetch(IntegrationsViewData.self).value
    }

    public func exportDatasets() async throws -> ExportViewData {
        try await fetch(ExportViewData.self).value
    }

    public func weekSummary() async throws -> WeekSummaryViewData {
        try await fetch(WeekSummaryViewData.self).value
    }

    /// One dataset as CSV. A key that could not be one is `notFound`, and nothing is sent.
    public func exportCSV(_ dataset: String) async throws -> CSVFile {
        guard CSVFile.isDatasetKey(dataset) else { throw APIError.notFound }
        let response = try await download("v1/export/\(dataset)", timeout: URLSessionTransport.longTimeout)
        let name = CSVFile.fileName(disposition: response.header("Content-Disposition"), dataset: dataset)
        return CSVFile(name: name, data: response.data)
    }

    // MARK: - Settings

    public func updateSettings(_ body: SettingsBody) async throws(WriteFailure) -> SettingsSaved {
        try await write("v1/settings/update", body: body)
    }

    public func setCoachAutoApply(_ enabled: Bool) async throws(WriteFailure) -> CoachSwitch {
        try await write("v1/settings/coach-auto-apply", body: CoachSwitch(enabled: enabled))
    }

    public func setCoachWeeklyReview(_ enabled: Bool) async throws(WriteFailure) -> CoachSwitch {
        try await write("v1/settings/coach-weekly-review", body: CoachSwitch(enabled: enabled))
    }

    public func setCoachNutrition(_ enabled: Bool) async throws(WriteFailure) -> CoachSwitch {
        try await write("v1/settings/coach-nutrition", body: CoachSwitch(enabled: enabled))
    }

    // MARK: - Coach tokens

    /// Not safe to repeat: a second call makes a second token.
    public func createCoachToken(_ body: CoachTokenBody) async throws(WriteFailure) -> CoachTokenCreated {
        try await write("v1/coach-tokens/create", body: body)
    }

    public func revokeCoachToken(_ id: UUID) async throws(WriteFailure) -> IDResult {
        try await write("v1/coach-tokens/\(id.wire)/revoke", body: EmptyBody())
    }

    // MARK: - Garmin

    public func setGarminKeyExpiry(_ date: CalendarDate?) async throws(WriteFailure) -> KeyExpiryDate {
        try await write("v1/integrations/garmin/key-expiry", body: KeyExpiryDate(keyExpiresOn: date))
    }

    /// Answers when the import has finished, which can take minutes.
    public func syncGarmin(_ trigger: GarminSyncBody.Trigger) async throws(WriteFailure) -> SyncNowResult {
        try await write(
            "v1/integrations/garmin/sync", body: GarminSyncBody(trigger: trigger),
            timeout: URLSessionTransport.longTimeout)
    }
}
