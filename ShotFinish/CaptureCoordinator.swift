import AppKit
import Combine
import OSLog
import ScreenCaptureKit

@MainActor
final class CaptureCoordinator: ObservableObject {
    private let permission = ScreenCapturePermission()
    let editors: EditorWindows
    private let logger = Logger(subsystem: "local.shotfinish", category: "Capture")
    @Published private var requestID: UUID?
    private var overlay: SelectionPanel?

    init(exportHistory: ExportHistory, defaults: UserDefaults?) {
        editors = EditorWindows(exportHistory: exportHistory, defaults: defaults)
    }

    var isBusy: Bool { requestID != nil }

    func request(on screen: NSScreen?) {
        guard !isBusy else { return }
        let id = UUID()
        requestID = id
        let displayID = screen?.displayID
        // Return to the event loop so the status menu can dismiss.
        Task {
            guard requestID == id else { return }
            guard permission.acquire() else {
                if requestID == id { requestID = nil }
                return
            }
            guard requestID == id else { return }
            do {
                guard let displayID else { throw DisplayCaptureError.displayUnavailable }
                let image = try await DisplayCapture.image(of: displayID)
                guard requestID == id else { return }
                guard let current = NSScreen.screens.first(where: { $0.displayID == displayID }) else {
                    throw DisplayCaptureError.displayUnavailable
                }
                let panel = SelectionPanel(screen: current, image: image) { [weak self] result in
                    self?.finish(id, result: result)
                }
                overlay = panel
                panel.present()
            } catch {
                guard requestID == id else { return }
                requestID = nil
                if (error as? SCStreamError)?.code == .userDeclined || !permission.isGranted {
                    permission.showSettingsHelp()
                } else {
                    showError((error as? DisplayCaptureError)?.errorDescription
                        ?? "Check that the display is awake, then choose Capture Area again.")
                }
            }
        }
    }

    func displayConfigurationChanged() {
        guard isBusy else { return }
        requestID = nil
        overlay?.dismiss()
        overlay = nil
        showError("The display configuration changed. Choose Capture Area again.")
    }

    private func finish(_ id: UUID, result: SelectionPanel.Result) {
        guard requestID == id else { return }
        requestID = nil
        overlay?.dismiss()
        overlay = nil
        switch result {
        case .cancelled:
            logger.info("Selection cancelled")
        case .failed:
            showError("Couldn’t select that area. Choose Capture Area and try again.")
        case .selected(let image):
            editors.show(image)
            logger.info("Opened the screenshot editor")
        }
    }

    private func showError(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "Couldn’t capture the screen"
        alert.informativeText = message
        NSApp.activate()
        alert.runModal()
    }
}
