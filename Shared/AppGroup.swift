import Foundation

/// How the shared App Group identifier was found.
enum AppGroupMethod: String, Sendable {
    /// (a) from the entitlements in `embedded.mobileprovision`.
    case provisioningProfile = "a: embedded.mobileprovision"
    /// (b) compiled group ID + team suffix taken from the bundle ID.
    case bundleIDSuffix = "b: bundle ID suffix"
    /// (c) the compiled group ID, unchanged.
    case compiled = "c: compiled ID"
    /// No candidate had a usable container.
    case none = "none"
}

struct AppGroupCandidate: Sendable, Identifiable {
    let id: String
    let method: AppGroupMethod
    let hasContainer: Bool
}

struct AppGroupResolution: Sendable {
    let groupID: String?
    let method: AppGroupMethod
    let containerURL: URL?
    let candidates: [AppGroupCandidate]
    let bundleID: String
    let profileNote: String
}

/// SideStore re-signs the app with a new bundle ID and renames the app group to `<group>.<TEAMID>`.
/// This finds the real group at runtime. Compiled into both the app and the widget extension.
enum AppGroup {
    static let compiledGroupID = "group.io.github.patrickmenninger.adaptiv"
    static let compiledAppBundleID = "io.github.patrickmenninger.adaptiv"

    static func resolve(bundle: Bundle = .main) -> AppGroupResolution {
        let bundleID = bundle.bundleIdentifier ?? "unknown"
        var tried: [AppGroupCandidate] = []
        var seen = Set<String>()

        func container(for id: String) -> URL? {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
        }

        // Returns the container if the candidate works; records every candidate once.
        func attempt(_ id: String, _ method: AppGroupMethod) -> URL? {
            let url = container(for: id)
            if seen.insert(id + "|" + method.rawValue).inserted {
                tried.append(AppGroupCandidate(id: id, method: method, hasContainer: url != nil))
            }
            return url
        }

        // (a) embedded.mobileprovision
        let (profileGroups, profileNote) = groupsFromProvisioningProfile(bundle: bundle)
        for id in profileGroups where id.hasPrefix(compiledGroupID) {
            if let url = attempt(id, .provisioningProfile) {
                return AppGroupResolution(groupID: id, method: .provisioningProfile, containerURL: url,
                                          candidates: tried, bundleID: bundleID, profileNote: profileNote)
            }
        }

        // (b) compiled group + team suffix from the bundle ID
        if let suffix = teamSuffix(bundleID: bundleID) {
            let id = compiledGroupID + "." + suffix
            if let url = attempt(id, .bundleIDSuffix) {
                return AppGroupResolution(groupID: id, method: .bundleIDSuffix, containerURL: url,
                                          candidates: tried, bundleID: bundleID, profileNote: profileNote)
            }
        }

        // (c) compiled group
        if let url = attempt(compiledGroupID, .compiled) {
            return AppGroupResolution(groupID: compiledGroupID, method: .compiled, containerURL: url,
                                      candidates: tried, bundleID: bundleID, profileNote: profileNote)
        }

        return AppGroupResolution(groupID: nil, method: .none, containerURL: nil,
                                  candidates: tried, bundleID: bundleID, profileNote: profileNote)
    }

    /// The bundle ID minus the compiled app bundle ID gives e.g. "ABC123" (app) or "ABC123.widgets" (extension:
    /// SideStore replaces the app's bundle ID inside the extension's, so the suffix lands before ".widgets").
    /// The team suffix is the remaining component that is not "widgets". Nil when the bundle ID is unsuffixed.
    static func teamSuffix(bundleID: String) -> String? {
        guard bundleID.hasPrefix(compiledAppBundleID + ".") else { return nil }
        let remainder = bundleID.dropFirst(compiledAppBundleID.count + 1)
        let parts = remainder.split(separator: ".").filter { $0 != "widgets" }
        guard parts.count == 1, let team = parts.first else { return nil }
        return String(team)
    }

    /// Reads `com.apple.security.application-groups` from the entitlements in `embedded.mobileprovision`.
    /// The file is a CMS blob with a plain XML plist inside; the plist is found by its markers.
    static func groupsFromProvisioningProfile(bundle: Bundle) -> (groups: [String], note: String) {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision") else {
            return ([], "no embedded.mobileprovision")
        }
        guard let data = try? Data(contentsOf: url) else {
            return ([], "embedded.mobileprovision unreadable")
        }
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), options: .backwards),
              start.lowerBound < end.upperBound else {
            return ([], "no plist found in embedded.mobileprovision")
        }
        let plistData = data.subdata(in: start.lowerBound..<end.upperBound)
        guard let object = try? PropertyListSerialization.propertyList(from: plistData, options: [], format: nil),
              let dict = object as? [String: Any],
              let entitlements = dict["Entitlements"] as? [String: Any] else {
            return ([], "plist not decodable or no Entitlements")
        }
        let groups = entitlements["com.apple.security.application-groups"] as? [String] ?? []
        return (groups, groups.isEmpty ? "profile has no application-groups" : "profile groups: \(groups.joined(separator: ", "))")
    }
}
