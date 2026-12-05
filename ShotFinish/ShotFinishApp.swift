import AppKit
import Combine
import OSLog
import ScreenCaptureKit
import SwiftUI

@main
struct ShotFinishApp: App {
    @StateObject private var capture = CaptureCoordinator()

    var body: some Scene {
        #if DEBUG
        Window("ShotFinish", id: "capture-proof") {
            VStack(spacing: 12) {
                Text("Capture the screen under the pointer.")
                Button("Capture Area") {
                    capture.requestCapture()
                }
                .disabled(capture.isCapturing)
            }
            .padding(24)
        }
        .windowResizability(.contentSize)
        #endif

        MenuBarExtra("ShotFinish", systemImage: "camera.viewfinder") {
            Button("Capture Area") {
                capture.requestCapture()
            }
            .disabled(capture.isCapturing)

            Divider()

            Button("Quit ShotFinish") {
                NSApp.terminate(nil)
            }
            .keyboardShortcut("q")
        }
        .menuBarExtraStyle(.menu)
    }
}

@MainActor
final class CaptureCoordinator: ObservableObject {
    @Published private(set) var isCapturing = false

    private let permission = ScreenCapturePermission()
    private let preview = CapturePreviewWindow()
    private let logger = Logger(subsystem: "local.shotfinish", category: "Capture")

    func requestCapture() {
        guard !isCapturing else { return }
        isCapturing = true

        let pointer = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
        let displayID = screen?.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID

        // Let the menu close before presenting an alert or asking for a still.
        Task {
            defer { isCapturing = false }
            logger.info("Capture requested")
            guard permission.acquire() else { return }

            do {
                guard let displayID else { throw DisplayCaptureError.displayUnavailable }
                let image = try await DisplayCapture.image(of: displayID)
                preview.show(image)
                logger.info("Opened a capture preview")
            } catch {
                if (error as? SCStreamError)?.code == .userDeclined || !permission.isGranted {
                    permission.showSettingsHelp()
                } else {
                    logger.error("Screen capture failed")
                    showCaptureError(error)
                }
            }
        }
    }

    private func showCaptureError(_ error: Error) {
        let alert = NSAlert()
        alert.messageText = "Couldn’t capture the screen"
        alert.informativeText = (error as? DisplayCaptureError)?.errorDescription
            ?? "Make sure your display is connected and awake, then choose Capture Area again."
        alert.addButton(withTitle: "OK")
        NSApp.activate()
        alert.runModal()
    }
}
