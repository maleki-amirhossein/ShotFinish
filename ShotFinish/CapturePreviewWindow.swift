import AppKit
import SwiftUI

@MainActor
final class CapturePreviewWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func show(_ image: CGImage) {
        let previewWindow = window ?? makeWindow()
        previewWindow.contentView = NSHostingView(rootView: CapturePreview(image: image))
        window = previewWindow

        NSApp.activate()
        previewWindow.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 800, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "Capture Preview"
        window.contentMinSize = NSSize(width: 320, height: 240)
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }
}

private struct CapturePreview: View {
    let image: CGImage

    var body: some View {
        VStack(spacing: 12) {
            Image(image, scale: 1, label: Text("Captured screen"))
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Text("\(image.width.formatted()) × \(image.height.formatted()) pixels")
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(16)
    }
}
