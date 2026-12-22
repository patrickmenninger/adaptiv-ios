import AdaptivKit
import Foundation

/// The configuration built into this app's Info.plist.
enum AppConfiguration {
    static func load() -> Result<BundledConfiguration, ConfigurationError> {
        do throws(ConfigurationError) {
            return .success(try BundledConfiguration(info: Bundle.main.infoDictionary ?? [:]))
        } catch {
            return .failure(error)
        }
    }
}
