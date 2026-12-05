import SwiftUI

struct ScreenshotEditor: View {
    @ObservedObject var editor: EditorModel
    @State private var preview: CGImage?
    @State private var previewError: String?

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Text("\(editor.shot.width.formatted()) × \(editor.shot.height.formatted()) px")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel("Output size")
                    .accessibilityValue("\(editor.shot.width) by \(editor.shot.height) pixels")
                Spacer()
                if editor.exporting {
                    ProgressView().controlSize(.small)
                } else if let confirmation = editor.confirmation {
                    Label(confirmation, systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                Button(action: editor.save) {
                    Label("Save as PNG…", systemImage: "square.and.arrow.down")
                }
                .keyboardShortcut("s", modifiers: .command)
                Button(action: editor.copy) {
                    Label("Copy Image", systemImage: "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: .command)
                .buttonStyle(.borderedProminent)
            }
            .controlSize(.large)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            Divider()
            HStack(spacing: 0) {
                canvas
                Divider()
                StyleInspector(style: $editor.shot.style)
            }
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

    private var canvas: some View {
        let shot = editor.shot
        return Group {
            if let previewError {
                Text(previewError)
            } else if let preview {
                Image(preview, scale: 1, label: Text("Styled screenshot"))
                    .resizable()
                    .scaledToFit()
                    .shadow(color: .black.opacity(0.13), radius: 8, y: 3)
            } else {
                ProgressView("Preparing preview…")
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .underPageBackgroundColor))
        .task(id: shot.style) {
            do {
                let result = try await ScreenshotRenderer.shared.render(shot, maxDimension: 2048)
                try Task.checkCancellation()
                preview = result
                previewError = nil
            } catch {
                if !Task.isCancelled { previewError = error.localizedDescription }
            }
        }
    }
}

private struct StyleInspector: View {
    @Binding var style: ScreenshotStyle

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 12) {
                Text("Background").font(.headline)
                HStack(spacing: 12) {
                    ForEach(BackgroundPreset.allCases, id: \.self) { preset in
                        swatch(preset)
                    }
                }
            }
            Divider()
            adjustment("Padding", value: $style.padding, maximum: 200, unit: " px")
            adjustment("Corner Radius", value: $style.cornerRadius, maximum: 100, unit: " px")
            adjustment("Shadow", value: $style.shadow, maximum: 100, unit: "%")
            Spacer(minLength: 0)
        }
        .padding(22)
        .frame(width: 270)
    }

    private func swatch(_ preset: BackgroundPreset) -> some View {
        let selected = style.background == preset
        return Button {
            style.background = preset
        } label: {
            VStack(spacing: 7) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: preset.colors.map { Color(cgColor: $0) },
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(height: 46)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(.primary.opacity(0.13)))
                    .overlay {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.white, Color.accentColor)
                                .font(.title3)
                        }
                    }
                    .padding(3)
                    .overlay(RoundedRectangle(cornerRadius: 11)
                        .stroke(selected ? Color.accentColor : .clear, lineWidth: 2))
                Text(preset.rawValue).font(.callout)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(preset.rawValue)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func adjustment(_ title: String, value: Binding<Int>, maximum: Int, unit: String) -> some View {
        VStack(spacing: 7) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text("\(value.wrappedValue)\(unit)").monospacedDigit().foregroundStyle(.secondary)
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) },
                                  set: { value.wrappedValue = Int($0.rounded()) }),
                   in: 0...Double(maximum), step: 1)
                .accessibilityLabel(title)
                .accessibilityValue("\(value.wrappedValue)\(unit)")
        }
    }
}
