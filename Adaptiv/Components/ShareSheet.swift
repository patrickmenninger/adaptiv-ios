import SwiftUI
import UIKit

/// Presents the system share sheet for a file and says when the sheet is done with it. Presented from
/// UIKit, which calls the completion handler also when the sheet is swiped away.
struct SharePresenter: UIViewControllerRepresentable {
    let item: ExportModel.Shared?
    let finished: @MainActor @Sendable (UUID) -> Void

    @MainActor
    final class Coordinator {
        var presented: UUID?
        var finished: (@MainActor @Sendable (UUID) -> Void)?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        context.coordinator.finished = finished
        guard let item, context.coordinator.presented != item.id else { return }
        context.coordinator.presented = item.id
        let finished = finished
        // After this update of the view has finished.
        Task { @MainActor in
            guard controller.viewIfLoaded?.window != nil, controller.presentedViewController == nil else {
                finished(item.id)
                return
            }
            let sheet = UIActivityViewController(activityItems: [item.url], applicationActivities: nil)
            sheet.completionWithItemsHandler = { activity, completed, _, _ in
                // A cancelled activity leaves the sheet open, so the file is still needed.
                guard completed || activity == nil else { return }
                Task { @MainActor in finished(item.id) }
            }
            sheet.popoverPresentationController?.sourceView = controller.view
            controller.present(sheet, animated: true)
        }
    }

    /// The page is gone, and the sheet with it.
    static func dismantleUIViewController(_ controller: UIViewController, coordinator: Coordinator) {
        guard let id = coordinator.presented else { return }
        controller.presentedViewController?.dismiss(animated: false)
        coordinator.finished?(id)
    }
}
