import AppKit
import SwiftUI

@MainActor
final class EditorWindows: NSObject, NSWindowDelegate {
    private var windows: [NSWindow: EditorModel] = [:]
    private var nextNumber = 1
    private let exportHistory: ExportHistory
    private let defaults: UserDefaults?

    init(exportHistory: ExportHistory, defaults: UserDefaults?) {
        self.exportHistory = exportHistory
        self.defaults = defaults
    }

    func show(_ image: CGImage) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 680),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "ShotFinish \(nextNumber)"
        nextNumber += 1
        window.contentMinSize = NSSize(width: 800, height: 490)
        window.isReleasedWhenClosed = false
        window.delegate = self
        let editor = EditorModel(image: image, window: window, defaults: defaults, exportHistory: exportHistory)
        // Keep the resizable window's AppKit size limits independent of editor content.
        let content = NSView(frame: window.contentLayoutRect)
        let hostingView = NSHostingView(rootView: ScreenshotEditor(editor: editor))
        hostingView.frame = content.bounds
        hostingView.autoresizingMask = [.width, .height]
        content.addSubview(hostingView)
        window.contentView = content
        window.center()
        if let previous = NSApp.orderedWindows.first(where: { windows[$0] != nil }) {
            window.cascadeTopLeft(from: NSPoint(x: previous.frame.minX + 22, y: previous.frame.maxY - 22))
        }
        windows[window] = editor
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow { windows[window] = nil }
    }

    func windowWillReturnUndoManager(_ window: NSWindow) -> UndoManager? {
        windows[window]?.history
    }

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        guard let editor = windows[sender] else { return true }
        if editor.exporting || sender.attachedSheet != nil { return false }
        guard editor.hasChanges else { return true }
        sender.makeKeyAndOrderFront(nil)
        let alert = NSAlert()
        alert.messageText = "Discard changes to \(sender.title)?"
        alert.informativeText = "Copy or save the image before closing to keep your edits."
        alert.addButton(withTitle: "Keep Editing")
        alert.addButton(withTitle: "Discard").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }

    func canQuit() -> Bool {
        Array(windows.keys).allSatisfy { windowShouldClose($0) }
    }
}
