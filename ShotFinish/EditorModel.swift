import AppKit
import Combine
import UniformTypeIdentifiers

// Each window starts with a snapshot of the formatting defaults.
private struct StyleDefaults: Codable {
    var canvas = ScreenshotStyle()
    var arrow = ArrowStyle()
    var text = TextStyle()

    static let key = "editorStyles.v1"

    static func read(_ defaults: UserDefaults?) -> Self {
        guard let data = defaults?.data(forKey: key),
              let value = try? JSONDecoder().decode(Self.self, from: data),
              (0...200).contains(value.canvas.padding), (0...100).contains(value.canvas.cornerRadius),
              (0...100).contains(value.canvas.shadow), (2...20).contains(value.arrow.width),
              (12...96).contains(value.text.size) else { return Self() }
        return value
    }
}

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

    private let defaults: UserDefaults?
    private let exportHistory: ExportHistory?
    @Published private(set) var arrowStyle: ArrowStyle
    @Published private(set) var textStyle: TextStyle

    init(image: CGImage, window: NSWindow, defaults: UserDefaults? = nil, exportHistory: ExportHistory? = nil) {
        self.defaults = defaults
        self.exportHistory = exportHistory
        let styles = StyleDefaults.read(defaults)
        arrowStyle = styles.arrow
        textStyle = styles.text
        delivered = Edits(style: styles.canvas)
        shot = Screenshot(source: image, edits: delivered)
        self.window = window
        history.groupsByEvent = false
        history.levelsOfUndo = 100
    }

    var hasChanges: Bool { shot.edits != delivered }

    var selected: Annotation? {
        shot.edits.annotations.first { $0.id == selection }
    }

    var inspectedTool: Tool {
        guard tool == .select, let selected else { return tool }
        switch selected.content {
        case .arrow: return .arrow
        case .text: return .text
        }
    }

    private func remember(_ update: (inout StyleDefaults) -> Void) {
        guard let defaults else { return }
        var styles = StyleDefaults.read(defaults)
        update(&styles)
        if let data = try? JSONEncoder().encode(styles) {
            defaults.set(data, forKey: StyleDefaults.key)
        }
    }

    func setArrow(_ style: ArrowStyle) {
        if tool == .select, var mark = selected, case .arrow = mark.content {
            mark.arrow = style
            put(mark)
        } else {
            arrowStyle = style
            remember { $0.arrow = style }
        }
    }

    func setText(_ style: TextStyle) {
        if tool == .select, var mark = selected, case .text = mark.content {
            mark.textStyle = style
            put(mark.moved(.body, by: .zero, in: shot.sourceSize))
        } else {
            textStyle = style
            remember { $0.text = style }
        }
    }

    // Merge only the changed settings so an older window cannot replace unrelated defaults.
    private func rememberChanges(from before: Edits) {
        let old = before.style
        let new = shot.style
        if old != new {
            remember {
                if old.background != new.background { $0.canvas.background = new.background }
                if old.padding != new.padding { $0.canvas.padding = new.padding }
                if old.cornerRadius != new.cornerRadius { $0.canvas.cornerRadius = new.cornerRadius }
                if old.shadow != new.shadow { $0.canvas.shadow = new.shadow }
            }
        }
        // Creation, movement and deletion do not change the preferred tool styles.
        for (previous, current) in zip(before.annotations, shot.edits.annotations) where previous.id == current.id {
            if previous.arrow != current.arrow {
                arrowStyle = current.arrow
                remember { $0.arrow = current.arrow }
            }
            if previous.textStyle != current.textStyle {
                textStyle = current.textStyle
                remember { $0.text = current.textStyle }
            }
        }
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
        rememberChanges(from: before)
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
            let label = Annotation(.text(point, text), id: existing?.id ?? UUID(),
                                   textStyle: existing?.textStyle ?? textStyle)
            put(label.moved(.body, by: .zero, in: shot.sourceSize))
        }
    }

    func save() {
        guard let window, !exporting, window.attachedSheet == nil else { return }
        let panel = PNGExport.savePanel(dated: Date())
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.export(to: .file(url))
        }
    }

    func copy() {
        export(to: .clipboard(PNGExport.clipboard))
    }

    enum Destination {
        case file(URL)
        case clipboard(NSPasteboard)
    }

    @discardableResult
    func export(to destination: Destination) -> Task<Void, Never>? {
        guard !exporting else { return nil }
        exporting = true
        confirmationTask?.cancel()
        confirmation = nil
        errorMessage = nil
        let snapshot = shot
        let historyToken = exportHistory?.recordingToken
        return Task {
            defer { exporting = false }
            do {
                let data: Data
                let success: String
                switch destination {
                case .file(let url):
                    data = try await ScreenshotRenderer.shared.save(snapshot, to: url)
                    success = "PNG saved"
                case .clipboard(let pasteboard):
                    data = try await ScreenshotRenderer.shared.png(snapshot)
                    try PNGExport.copy(data, to: pasteboard)
                    success = "Image copied"
                }
                delivered = snapshot.edits
                window?.isDocumentEdited = hasChanges
                confirmation = success
                if let exportHistory, let historyToken, !(await exportHistory.record(data, token: historyToken)) {
                    confirmation = "\(success) · history unavailable"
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

@MainActor
enum PNGExport {
    static var clipboard: NSPasteboard {
        #if DEBUG
        if CommandLine.arguments.contains("--ui-test-editors"),
           let suite = ProcessInfo.processInfo.environment["SHOTFINISH_TEST_SUITE"].flatMap(UUID.init(uuidString:)) {
            return NSPasteboard(name: .init("local.shotfinish.tests." + suite.uuidString))
        }
        #endif
        return .general
    }

    static func savePanel(dated date: Date) -> NSSavePanel {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.canCreateDirectories = true
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd 'at' HH.mm.ss"
        panel.nameFieldStringValue = "Screenshot \(formatter.string(from: date)).png"
        return panel
    }

    static func copy(_ data: Data, to pasteboard: NSPasteboard) throws {
        let item = NSPasteboardItem()
        guard item.setData(data, forType: .png) else { throw RenderError.clipboard }
        pasteboard.clearContents()
        guard pasteboard.writeObjects([item]) else { throw RenderError.clipboard }
    }
}
