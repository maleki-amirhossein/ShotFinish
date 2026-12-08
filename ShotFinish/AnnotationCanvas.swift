import SwiftUI

struct AnnotationCanvas: View {
    @ObservedObject var editor: EditorModel
    @Environment(\.displayScale) private var displayScale
    @State private var drag: Drag?
    @State private var preview: CGImage?
    @State private var error: String?

    private enum Drag {
        case draw(UUID)
        case move(Annotation, Annotation.Part)
        case placeText
        case empty
    }

    private struct PreviewRequest: Equatable {
        let edits: Edits
        let limit: Int
    }

    var body: some View {
        let shot = editor.shot
        GeometryReader { geometry in
            let scale = min(geometry.size.width / CGFloat(shot.width), geometry.size.height / CGFloat(shot.height))
            let inset = CGFloat(shot.style.padding) * scale
            let limit = shot.previewLimit(fitScale: scale, displayScale: displayScale)
            ZStack(alignment: .topLeading) {
                if let error {
                    Text(error)
                } else if let preview {
                    Image(preview, scale: 1, label: Text("Styled screenshot"))
                        .resizable()
                        .shadow(color: .black.opacity(0.13), radius: 8, y: 3)
                } else {
                    ProgressView("Preparing preview…")
                }
                if let selected = editor.selected {
                    selectionOutline(selected, scale: scale)
                        .offset(x: inset, y: inset)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: CGFloat(shot.width) * scale, height: CGFloat(shot.height) * scale, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(gesture(scale: scale, inset: inset))
            .frame(width: geometry.size.width, height: geometry.size.height)
            .task(id: PreviewRequest(edits: shot.edits, limit: limit)) {
                do {
                    let result = try await ScreenshotRenderer.shared.render(shot, maxDimension: limit)
                    try Task.checkCancellation()
                    preview = result
                    error = nil
                } catch {
                    if !Task.isCancelled { self.error = error.localizedDescription }
                }
            }
        }
        .padding(28)
        .background(Color(nsColor: .underPageBackgroundColor))
    }

    @ViewBuilder
    private func selectionOutline(_ annotation: Annotation, scale: CGFloat) -> some View {
        switch annotation.content {
        case let .arrow(a, b):
            ForEach([0, 1], id: \.self) { index in
                let point = index == 0 ? a : b
                Circle().fill(Color.accentColor)
                    .overlay(Circle().stroke(.white, lineWidth: 2))
                    .frame(width: 12, height: 12)
                    .offset(x: point.x * scale - 6, y: point.y * scale - 6)
            }
        case .text:
            let rect = annotation.bounds(in: editor.shot.sourceSize)
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.accentColor, lineWidth: 2)
                .frame(width: rect.width * scale + 6, height: rect.height * scale + 6)
                .offset(x: rect.minX * scale - 3, y: rect.minY * scale - 3)
        }
    }

    private func gesture(scale: CGFloat, inset: CGFloat) -> some Gesture {
        func sourcePoint(_ point: CGPoint) -> CGPoint {
            CGPoint(x: (point.x - inset) / scale, y: (point.y - inset) / scale)
        }
        return DragGesture(minimumDistance: 0)
            .onChanged { value in
                let start = sourcePoint(value.startLocation)
                if drag == nil { begin(at: start, tolerance: 9 / scale) }
                update(from: start, to: sourcePoint(value.location))
            }
            .onEnded { value in
                let start = sourcePoint(value.startLocation)
                update(from: start, to: sourcePoint(value.location))
                if case .placeText = drag { editor.editText(at: start) }
                editor.endAdjustment()
                // Keep the tool armed after a click in the padding or a zero-length arrow.
                if case .placeText = drag { editor.tool = .select }
                if case .draw(let id) = drag, editor.selection == id { editor.tool = .select }
                drag = nil
            }
    }

    private func begin(at point: CGPoint, tolerance: CGFloat) {
        let size = editor.shot.sourceSize
        guard CGRect(origin: .zero, size: size).contains(point) else {
            editor.selection = nil
            drag = .empty
            return
        }
        editor.beginAdjustment()
        switch editor.tool {
        case .arrow:
            editor.selection = nil
            drag = .draw(UUID())
        case .text:
            drag = .placeText
        case .select:
            for annotation in editor.shot.edits.annotations.reversed() {
                if let part = annotation.hit(point, tolerance: tolerance, in: size) {
                    editor.selection = annotation.id
                    drag = .move(annotation, part)
                    return
                }
            }
            editor.selection = nil
            drag = .empty
        }
    }

    private func update(from start: CGPoint, to point: CGPoint) {
        let size = editor.shot.sourceSize
        switch drag {
        case .draw(let id):
            let end = point.clamped(to: size)
            if hypot(end.x - start.x, end.y - start.y) >= 2 {
                editor.put(Annotation(.arrow(start, end), id: id, arrow: editor.arrowStyle))
            } else if editor.selection == id {
                editor.deleteSelection()
            }
        case let .move(original, part):
            let delta = CGSize(width: point.x - start.x, height: point.y - start.y)
            let moved = delta == .zero ? original : original.moved(part, by: delta, in: size)
            if case let .arrow(a, b) = moved.content, hypot(a.x - b.x, a.y - b.y) < 2 { return }
            if moved != editor.selected { editor.put(moved) }
        default:
            break
        }
    }
}
