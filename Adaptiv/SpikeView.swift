import AdaptivKit
import SwiftUI
import WidgetKit

struct SpikeView: View {
    @State private var resolution = AppGroup.resolve()
    @State private var defaultsValue = "missing"
    @State private var fileValue = "missing"
    @State private var message = ""
    private let appConfiguration = AppConfiguration.load()

    private var store: SharedStore { SharedStore(resolution: resolution) }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("App") {
                    row("Bundle ID", resolution.bundleID)
                    row("Version", versionText)
                }
                Section("Configuration") {
                    switch appConfiguration {
                    case .success(let loaded):
                        row("Environment", loaded.environment.rawValue)
                        row("API host", loaded.configuration.apiBaseURL.host() ?? "?")
                    case .failure(let error):
                        Text(error.description).foregroundStyle(.red)
                    }
                }
                Section("App group") {
                    row("Resolved group", resolution.groupID ?? "none")
                    row("Method", resolution.method.rawValue)
                    row("Container", resolution.containerURL?.path ?? "none")
                    row("Profile", resolution.profileNote)
                    ForEach(resolution.candidates) { candidate in
                        row("Tried \(candidate.method.rawValue)", "\(candidate.id) -> \(candidate.hasContainer ? "ok" : "no container")")
                    }
                }
                Section("Shared value") {
                    row("Defaults", defaultsValue)
                    row("File", fileValue)
                    if !message.isEmpty { Text(message).foregroundStyle(.red) }
                }
                Section {
                    Button("Write timestamp") { writeTimestamp() }
                    Button("Reload widget") { WidgetCenter.shared.reloadAllTimelines() }
                    Button("Refresh values") { refresh() }
                }
            }
            .navigationTitle("Adaptiv spike")
            .onAppear { refresh() }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.footnote.monospaced()).textSelection(.enabled)
        }
    }

    private func refresh() {
        defaultsValue = store.readDefaults()
        fileValue = store.readFile()
    }

    private func writeTimestamp() {
        let stamp = Date.now.formatted(.iso8601)
        message = store.write(stamp) ?? ""
        refresh()
    }
}
