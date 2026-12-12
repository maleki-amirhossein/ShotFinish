import SwiftUI

struct ScreenshotEditor: View {
    @ObservedObject var editor: EditorModel

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            HStack(spacing: 0) {
                AnnotationCanvas(editor: editor)
                Divider()
                StyleInspector(editor: editor)
            }
            Divider()
            statusBar
        }
        .disabled(editor.exporting)
        .alert("Export failed", isPresented: Binding(
            get: { editor.errorMessage != nil },
            set: { if !$0 { editor.errorMessage = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(editor.errorMessage ?? "")
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            HStack(spacing: 3) {
                tool(.select, "cursorarrow")
                tool(.arrow, "arrow.up.right")
                tool(.text, "textformat")
            }
            .padding(3)
            .background(.quaternary.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
            Divider().frame(height: 22)
            HStack(spacing: 6) {
                Button { editor.history.undo() } label: {
                    Label("Undo", systemImage: "arrow.uturn.backward").frame(width: 20, height: 20)
                }
                    .disabled(!editor.history.canUndo).help("Undo (⌘Z)")
                Button { editor.history.redo() } label: {
                    Label("Redo", systemImage: "arrow.uturn.forward").frame(width: 20, height: 20)
                }
                    .disabled(!editor.history.canRedo).help("Redo (⇧⌘Z)")
            }
            .labelStyle(.iconOnly)
            .controlSize(.regular)
            Spacer(minLength: 8)
            Button(action: editor.save) { Label("Save as PNG…", systemImage: "square.and.arrow.down") }
                .keyboardShortcut("s", modifiers: .command)
                .help("Save as PNG (⌘S)")
            Button(action: editor.copy) { Label("Copy Image", systemImage: "doc.on.doc") }
                .keyboardShortcut("c", modifiers: .command)
                .buttonStyle(.borderedProminent)
                .help("Copy Image (⌘C)")
        }
        .controlSize(.large)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private func tool(_ tool: EditorModel.Tool, _ symbol: String) -> some View {
        let active = editor.tool == tool
        return Button {
            editor.selection = nil
            editor.tool = tool
        } label: {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                Text(tool.rawValue)
            }
            .font(.body.weight(active ? .semibold : .regular))
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(active ? Color(nsColor: .controlBackgroundColor) : .clear,
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tool.rawValue)
        .accessibilityAddTraits(active ? .isSelected : [])
    }

    private var hint: String {
        switch editor.tool {
        case .arrow: return "Drag on the image to draw an arrow."
        case .text: return "Click the image to place text."
        case .select:
            switch editor.selected?.content {
            case .arrow: return "Drag the arrow to move it or drag either endpoint."
            case .text: return "Drag the label to move it."
            case nil: return "Select an annotation to edit it."
            }
        }
    }

    private var statusBar: some View {
        HStack(spacing: 12) {
            Label("\(editor.shot.width.formatted()) × \(editor.shot.height.formatted()) px", systemImage: "rectangle.dashed")
                .monospacedDigit()
                .accessibilityLabel("Output size")
                .accessibilityValue("\(editor.shot.width) by \(editor.shot.height) pixels")
            Color.clear.overlay(alignment: .leading) {
                exportStatus.lineLimit(1)
            }
            if let selected = editor.selected {
                if case let .text(point, _) = selected.content {
                    Button("Edit Text…") { editor.editText(at: point, existing: selected) }
                }
                Button(action: editor.deleteSelection) { Label("Delete", systemImage: "trash") }
                    .keyboardShortcut(.delete, modifiers: [])
            }
        }
        .font(.callout)
        .frame(height: 42)
        .padding(.horizontal, 18)
        .background(.bar)
    }

    @ViewBuilder
    private var exportStatus: some View {
        if editor.exporting {
            HStack(spacing: 12) {
                ProgressView().controlSize(.small)
                Text("Exporting…")
            }
        } else if let confirmation = editor.confirmation {
            Label(confirmation, systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        } else {
            Text(hint).foregroundStyle(.secondary)
        }
    }
}

private struct StyleInspector: View {
    @ObservedObject var editor: EditorModel

    private var canvas: Binding<ScreenshotStyle> {
        Binding(get: { editor.shot.style }, set: { value in editor.change { $0.style = value } })
    }

    private var arrow: Binding<ArrowStyle> {
        Binding(get: { editor.selected?.arrow ?? editor.arrowStyle }, set: { editor.setArrow($0) })
    }

    private var text: Binding<TextStyle> {
        Binding(get: { editor.selected?.textStyle ?? editor.textStyle }, set: { editor.setText($0) })
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 15) {
                if editor.inspectedTool != .select {
                    annotationControls
                    Divider()
                }
                heading("Background", icon: "square.on.square", reset: nil)
                Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                    ForEach(0..<3, id: \.self) { row in
                        GridRow {
                            ForEach(BackgroundPreset.allCases.dropFirst(row * 3).prefix(3), id: \.self) { preset in
                                swatch(preset)
                            }
                        }
                    }
                }
                Divider()
                heading("Frame", icon: "aspectratio", reset: nil)
                adjustment("Padding", value: canvas.padding, range: 0...200)
                adjustment("Corner Radius", value: canvas.cornerRadius, range: 0...100)
                adjustment("Shadow", value: canvas.shadow, range: 0...100, unit: "%")
                Divider()
                Button("Reset Background and Frame") { canvas.wrappedValue = ScreenshotStyle() }
                    .frame(maxWidth: .infinity)
                    .disabled(editor.shot.style == ScreenshotStyle())
                Text("New captures use your last styling choices.")
                    .font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
            .padding(20)
        }
        .id(editor.inspectedTool)
        .frame(width: 284)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    @ViewBuilder
    private var annotationControls: some View {
        if editor.inspectedTool == .arrow {
            heading("Arrow", icon: "arrow.up.right") { editor.setArrow(ArrowStyle()) }
            palette(arrow.color)
            adjustment("Thickness", value: arrow.width, range: 2...20)
            Toggle("Double-ended", isOn: arrow.doubleEnded)
        } else {
            heading("Text", icon: "textformat") { editor.setText(TextStyle()) }
            palette(text.color)
            adjustment("Font Size", value: text.size, range: 12...96)
            HStack {
                Toggle("Bold", isOn: text.bold)
                Spacer()
                Toggle("Label background", isOn: text.background)
            }
        }
    }

    private func heading(_ title: String, icon: String, reset: (() -> Void)?) -> some View {
        HStack {
            Label(title, systemImage: icon).font(.headline)
            Spacer()
            if let reset {
                Button("Reset", action: reset).buttonStyle(.link)
                    .accessibilityLabel("Reset " + title)
            }
        }
    }

    private func palette(_ value: Binding<Ink>) -> some View {
        HStack(spacing: 0) {
            ForEach(Ink.allCases, id: \.self) { ink in
                let selected = value.wrappedValue == ink
                Button {
                    value.wrappedValue = ink
                } label: {
                    Circle().fill(Color(cgColor: ink.color))
                        .overlay(Circle().stroke(.primary.opacity(0.18)))
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark").font(.caption.bold())
                                    .foregroundStyle(Color(cgColor: ink.contrast))
                            }
                        }
                        .frame(width: 21, height: 21)
                        .padding(3)
                        .overlay(Circle().stroke(selected ? Color.accentColor : .clear, lineWidth: 2))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
                .help(ink.rawValue.capitalized)
                .accessibilityLabel(ink.rawValue.capitalized)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }

    private func swatch(_ preset: BackgroundPreset) -> some View {
        let selected = editor.shot.style.background == preset
        return Button {
            canvas.wrappedValue.background = preset
        } label: {
            VStack(spacing: 4) {
                RoundedRectangle(cornerRadius: 7)
                    .fill(LinearGradient(colors: preset.colors.map { Color(cgColor: $0) },
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 33)
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(.primary.opacity(0.13)))
                    .overlay {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor)
                        }
                    }
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 10)
                        .stroke(selected ? Color.accentColor : .clear, lineWidth: 2))
                Text(preset.rawValue).font(.caption)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func adjustment(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, unit: String = " px") -> some View {
        VStack(spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text("\(value.wrappedValue)\(unit)").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) },
                                  set: { value.wrappedValue = Int($0.rounded()) }),
                   in: Double(range.lowerBound)...Double(range.upperBound), step: 1) { active in
                if active { editor.beginAdjustment() } else { editor.endAdjustment() }
            }
            .accessibilityLabel(title)
            .accessibilityValue("\(value.wrappedValue)\(unit)")
        }
    }
}
