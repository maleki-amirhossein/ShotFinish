import CoreGraphics
import Foundation
import ScreenCaptureKit

enum DisplayCaptureError: LocalizedError {
    case displayUnavailable

    var errorDescription: String? {
        "The selected display is unavailable. Reconnect or wake it, then choose Capture Area again."
    }
}

enum DisplayCapture {
    static func image(of displayID: CGDirectDisplayID) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw DisplayCaptureError.displayUnavailable
        }

        let processID = ProcessInfo.processInfo.processIdentifier
        let ownWindows = content.windows.filter { $0.owningApplication?.processID == processID }
        let filter = SCContentFilter(display: display, excludingWindows: ownWindows)
        let scale = CGFloat(filter.pointPixelScale)
        let pixelWidth = (filter.contentRect.width * scale).rounded()
        let pixelHeight = (filter.contentRect.height * scale).rounded()
        guard pixelWidth > 0, pixelHeight > 0 else { throw DisplayCaptureError.displayUnavailable }

        let configuration = SCStreamConfiguration()
        configuration.width = Int(pixelWidth)
        configuration.height = Int(pixelHeight)
        configuration.showsCursor = false

        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
    }
}
