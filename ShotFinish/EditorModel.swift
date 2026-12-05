import AppKit
import Combine
import UniformTypeIdentifiers

@MainActor
final class EditorModel: ObservableObject {
    enum Tool: String, CaseIterable { case select = "Select", arrow = "Arrow", text = "Text" }

    @Published private(set) var shot: Screenshot
    @Published var tool: Tool = .select
    @Published var selection: UUID?
    let history = UndoManager()
    private var initialEdit: Edits?
    private var delivered = Edits()
    @Published private(set) var exporting = false
    @Published private(set) var confirmation: String?
    @Published var errorMessage: String?
    private weak var window: NSWindow?
    private var confirmationTask: Task<Void, Never>?

    init(image: CGImage, window: NSWindow) {
        shot = Screenshot(source: image)
        self.window = window
        history.groupsByEvent = false
        history.levelsOfUndo = 100
    }

    var hasChanges: Bool { shot.edits != delivered }

    var selected: Annotation? {
        shot.edits.annotations.first { $0.id == selection }
    }

    func beginAdjustment() {
        if initialEdit == nil { initialEdit = shot.edits }
    }

    func endAdjustment() {
        guard let before = initialEdit else { return }
        initialEdit = nil
        record(before)
    }

    func change(_ update: (inout Edits) -> Void) {
        let before = shot.edits
        update(&shot.edits)
        if initialEdit == nil { record(before) }
        window?.isDocumentEdited = hasChanges
        confirmation = nil
    }

    private func record(_ before: Edits) {
        guard before != shot.edits else { return }
        let group = !history.isUndoing && !history.isRedoing
        if group { history.beginUndoGrouping() }
        history.registerUndo(withTarget: self) { editor in
            MainActor.assumeIsolated {
                editor.change { $0 = before }
                if editor.selected == nil { editor.selection = nil }
            }
        }
        if group { history.endUndoGrouping() }
        objectWillChange.send()
    }

    func put(_ annotation: Annotation) {
        change { edits in
            if let index = edits.annotations.firstIndex(where: { $0.id == annotation.id }) {
                edits.annotations[index] = annotation
            } else {
                edits.annotations.append(annotation)
            }
        }
        selection = annotation.id
    }

    func deleteSelection() {
        guard let selection else { return }
        change { $0.annotations.removeAll { $0.id == selection } }
        self.selection = nil
    }

    func editText(at point: CGPoint, existing: Annotation? = nil) {
        guard let window, window.attachedSheet == nil else { return }
        let alert = NSAlert()
        alert.messageText = existing == nil ? "Add Text" : "Edit Text"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 26))
        field.placeholderString = "Enter text"
        field.setAccessibilityLabel("Annotation text")
        if case let .text(_, text) = existing?.content { field.stringValue = text }
        alert.accessoryView = field
        alert.addButton(withTitle: existing == nil ? "Add" : "Apply")
        alert.addButton(withTitle: "Cancel")
        alert.window.initialFirstResponder = field
        alert.beginSheetModal(for: window) { [weak self] response in
            guard let self, response == .alertFirstButtonReturn else { return }
            let text = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return }
            let label = Annotation(.text(point, text), id: existing?.id ?? UUID())
            put(label.moved(.body, by: .zero, in: shot.sourceSize))
        }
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
                delivered = snapshot.edits
                window?.isDocumentEdited = hasChanges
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
