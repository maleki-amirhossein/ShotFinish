import AppKit
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class EditorWindows: NSObject, NSWindowDelegate {
    private var windows: Set<NSWindow> = []

    func show(_ image: CGImage) {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 980, height: 620),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.title = "ShotFinish"
        window.contentMinSize = NSSize(width: 680, height: 440)
        window.isReleasedWhenClosed = false
        window.delegate = self
        let editor = EditorModel(image: image, window: window)
        window.contentView = NSHostingView(rootView: ScreenshotEditor(editor: editor))
        window.center()
        if let previous = NSApp.keyWindow, windows.contains(previous) {
            window.cascadeTopLeft(from: NSPoint(x: previous.frame.minX + 22, y: previous.frame.maxY - 22))
        }
        windows.insert(window)
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow { windows.remove(window) }
    }
}

@MainActor
final class EditorModel: ObservableObject {
    @Published var shot: Screenshot
    @Published private(set) var exporting = false
    @Published private(set) var confirmation: String?
    @Published var errorMessage: String?
    private weak var window: NSWindow?
    private var confirmationTask: Task<Void, Never>?

    init(image: CGImage, window: NSWindow) {
        shot = Screenshot(source: image)
        self.window = window
    }

    func save() {
        guard let window, !exporting, window.attachedSheet == nil else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        panel.nameFieldStringValue = "Screenshot \(formatter.string(from: Date())).png"
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.export(to: url)
        }
    }

    func copy() {
        export(to: nil)
    }

    private func export(to url: URL?) {
        guard !exporting else { return }
        exporting = true
        confirmationTask?.cancel()
        confirmation = nil
        let snapshot = shot
        Task {
            defer { exporting = false }
            do {
                if let url {
                    try await ScreenshotRenderer.shared.save(snapshot, to: url)
                    confirmation = "PNG saved"
                } else {
                    let data = try await ScreenshotRenderer.shared.png(snapshot)
                    let item = NSPasteboardItem()
                    guard item.setData(data, forType: .png) else { throw RenderError.clipboard }
                    let pasteboard = NSPasteboard.general
                    pasteboard.clearContents()
                    guard pasteboard.writeObjects([item]) else { throw RenderError.clipboard }
                    confirmation = "Image copied"
                }
                confirmationTask = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(2)) } catch { return }
                    self?.confirmation = nil
                }
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
