import Foundation
import Testing

@testable import AdaptivKit

@Suite struct BundledConfigurationTests {
    private let anonKey = "anon-placeholder"

    private func info(_ changes: [ConfigurationError.Key: Any?] = [:]) -> [String: Any] {
        var info: [String: Any] = [
            "AdaptivEnvironment": "dev",
            "AdaptivAPIURL": "https://project.example.test/functions/v1/api",
            "AdaptivSupabaseURL": "https://project.example.test",
            "AdaptivSupabaseAnonKey": anonKey,
        ]
        for (key, value) in changes {
            info[key.rawValue] = value
        }
        return info
    }

    private func failure(_ info: [String: Any]) -> ConfigurationError? {
        do throws(ConfigurationError) {
            _ = try BundledConfiguration(info: info)
            return nil
        } catch {
            return error
        }
    }

    @Test func loadsEveryValue() throws {
        let loaded = try BundledConfiguration(info: info())
        #expect(loaded.environment == .dev)
        #expect(loaded.configuration.apiBaseURL.absoluteString == "https://project.example.test/functions/v1/api")
        #expect(loaded.configuration.supabaseURL.absoluteString == "https://project.example.test")
        #expect(loaded.configuration.anonKey == anonKey)
    }

    @Test func loadsProd() throws {
        let loaded = try BundledConfiguration(info: info([.environment: "prod"]))
        #expect(loaded.environment == .prod)
    }

    @Test(arguments: ConfigurationError.Key.allCases)
    func namesAMissingOrNonStringValue(key: ConfigurationError.Key) {
        #expect(failure(info([key: nil as Any?])) == ConfigurationError(key: key, problem: .missing))
        #expect(failure(info([key: ""])) == ConfigurationError(key: key, problem: .missing))
        #expect(failure(info([key: 1])) == ConfigurationError(key: key, problem: .missing))
    }

    @Test(arguments: ConfigurationError.Key.allCases)
    func refusesAnUnresolvedBuildSetting(key: ConfigurationError.Key) {
        #expect(failure(info([key: "$(APP_VALUE)"])) == ConfigurationError(key: key, problem: .unresolved))
        #expect(failure(info([key: "https:/$()/host"])) == ConfigurationError(key: key, problem: .unresolved))
    }

    @Test(arguments: ConfigurationError.Key.allCases)
    func refusesWhitespace(key: ConfigurationError.Key) {
        #expect(failure(info([key: "dev\n"])) == ConfigurationError(key: key, problem: .invalid))
    }

    @Test func refusesAnUnknownEnvironment() {
        #expect(failure(info([.environment: "staging"])) == ConfigurationError(key: .environment, problem: .invalid))
    }

    @Test(arguments: [
        "http://project.example.test", "project.example.test", "https:", "https:///path",
        "https://user@project.example.test", "https://project.example.test?a=1",
        "https://project.example.test#x",
    ])
    func refusesABadURL(text: String) {
        #expect(failure(info([.apiURL: text])) == ConfigurationError(key: .apiURL, problem: .invalid))
        #expect(failure(info([.supabaseURL: text])) == ConfigurationError(key: .supabaseURL, problem: .invalid))
    }

    @Test func refusesATrailingSlashOrSupabasePath() {
        #expect(
            failure(info([.apiURL: "https://project.example.test/api/"]))
                == ConfigurationError(key: .apiURL, problem: .invalid))
        #expect(
            failure(info([.supabaseURL: "https://project.example.test/"]))
                == ConfigurationError(key: .supabaseURL, problem: .invalid))
    }

    @Test func theErrorNamesTheKeyWithoutItsValue() throws {
        let error = try #require(failure(info([.anonKey: "do not show"])))
        #expect(error.description.contains("AdaptivSupabaseAnonKey"))
        #expect(!error.description.contains("do not show"))
        #expect(error.localizedDescription == error.description)
    }
}
