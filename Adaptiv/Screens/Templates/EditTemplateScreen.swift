import AdaptivKit
import SwiftUI

/// Editing a general workout: it is read once, and then handed to the builder of its kind.
struct EditTemplateScreen: View {
    let id: UUID

    @Environment(SessionModel.self) private var session
    @State private var data: BuilderData?
    @State private var failure: UserFacingError?
    @State private var attempt = 0

    init(id: UUID) {
        self.id = id
    }

    var body: some View {
        if let data {
            if data.template?.kind.value == .cardio {
                CardioBuilderScreen(model: .cardio(.other, .editTemplate(id), loaded: data))
            } else {
                // A kind this build does not know is refused there.
                StrengthBuilderScreen(model: .strength(.editTemplate(id), loaded: data))
            }
        } else {
            waiting
        }
    }

    private var waiting: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                if let failure {
                    ErrorView(
                        title: failure.title, message: failure.message,
                        retry: failure.isRetryable ? { attempt += 1 } : nil)
                } else {
                    LoadingCards(count: 4)
                }
            }
            .padding(16)
        }
        .screenBackground()
        .navigationTitle("Edit workout")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task(id: attempt) { await load() }
    }

    private func load() async {
        guard let dependencies = session.dependencies else { return }
        failure = nil
        do {
            data = try await BuilderData.load(.editTemplate(id), api: dependencies.api)
        } catch {
            // A cancelled load leaves the placeholder; the next one starts over.
            failure = UserFacingError(error)
        }
    }
}
