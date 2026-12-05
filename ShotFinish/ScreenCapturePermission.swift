import AppKit
import CoreGraphics
import OSLog

@MainActor
struct ScreenCapturePermission {
    private let requestedKey = "hasRequestedScreenCaptureAccess"
    private let settingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    private let logger = Logger(subsystem: "local.shotfinish", category: "Permission")

    var isGranted: Bool {
        CGPreflightScreenCaptureAccess()
    }

    func acquire() -> Bool {
        if isGranted { return true }

        guard !UserDefaults.standard.bool(forKey: requestedKey) else {
            showSettingsHelp()
            return false
        }

        let alert = NSAlert()
        alert.messageText = "Allow screen capture"
        alert.informativeText = "ShotFinish needs screen recording access to show a screenshot preview. If macOS asks you to reopen ShotFinish after granting access, reopen it and choose Capture Area again."
        alert.addButton(withTitle: "Continue")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        guard alert.runModal() == .alertFirstButtonReturn else { return false }

        UserDefaults.standard.set(true, forKey: requestedKey)
        logger.info("Requesting screen capture access from macOS")
        return CGRequestScreenCaptureAccess()
    }

    func showSettingsHelp() {
        let alert = NSAlert()
        alert.messageText = "Screen recording access is required"
        alert.informativeText = "In System Settings, go to Privacy & Security → Screen & System Audio Recording and enable ShotFinish. If macOS asks you to reopen ShotFinish, reopen it, then choose Capture Area again."
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()

        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let workspace = NSWorkspace.shared
        if let settingsURL, workspace.open(settingsURL) { return }
        if let settingsApp = workspace.urlForApplication(withBundleIdentifier: "com.apple.systempreferences") {
            workspace.open(settingsApp)
        }
    }
}
