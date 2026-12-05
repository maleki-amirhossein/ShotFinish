import AppKit

@MainActor
final class SelectionPanel: NSPanel, NSWindowDelegate {
    enum Result {
        case selected(CGImage)
        case cancelled
        case failed
    }

    private var completion: ((Result) -> Void)?
    override var canBecomeKey: Bool { true }

    init(screen: NSScreen, image: CGImage, completion: @escaping (Result) -> Void) {
        self.completion = completion
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered, defer: false)
        title = "Select Capture Area"
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        hasShadow = false
        delegate = self
        let selection = SelectionView(image: image, size: screen.frame.size)
        selection.finish = { [weak self] result in self?.completion?(result) }
        contentView = selection
        setFrame(screen.frame, display: false)
    }

    func present() {
        makeKeyAndOrderFront(nil)
        makeFirstResponder(contentView)
        if !isVisible || !isKeyWindow { completion?(.failed) }
    }

    override func cancelOperation(_ sender: Any?) { completion?(.cancelled) }

    func windowDidResignKey(_ notification: Notification) { completion?(.cancelled) }

    func windowWillClose(_ notification: Notification) {
        let callback = completion
        completion = nil
        callback?(.cancelled)
    }

    func dismiss() {
        let needsClose = completion != nil
        completion = nil
        delegate = nil
        // AppKit may retain a detached view until a later event loop turn.
        (contentView as? SelectionView)?.image = nil
        if needsClose { close() }
        contentView = nil
    }
}

private final class SelectionView: NSView {
    var image: CGImage?
    private var start: CGPoint?
    private var end = CGPoint.zero
    var finish: ((SelectionPanel.Result) -> Void)?

    init(image: CGImage, size: CGSize) {
        self.image = image
        super.init(frame: CGRect(origin: .zero, size: size))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Drag to select an area. Press Escape to cancel.")
    }

    required init?(coder: NSCoder) { nil }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }

    private var pixels: CGRect? {
        guard let start, let image else { return nil }
        return SelectionGeometry.pixels(from: start, to: end, bounds: bounds,
                                        imageSize: CGSize(width: image.width, height: image.height))
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { finish?(.cancelled) }
        else { super.keyDown(with: event) }
    }

    override func mouseDown(with event: NSEvent) {
        end = convert(event.locationInWindow, from: nil)
        start = end
        needsDisplay = true
    }

    override func mouseDragged(with event: NSEvent) {
        end = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        end = convert(event.locationInWindow, from: nil)
        guard let image, let rect = pixels else {
            start = nil
            needsDisplay = true
            return
        }
        // Copy the crop into independent storage so the preview can release the full display.
        guard let crop = image.cropping(to: rect),
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: crop.width, height: crop.height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
            finish?(.failed)
            return
        }
        context.draw(crop, in: CGRect(origin: .zero, size: rect.size))
        guard let result = context.makeImage() else {
            finish?(.failed)
            return
        }
        finish?(.selected(result))
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let image, let context = NSGraphicsContext.current?.cgContext else { return }
        context.draw(image, in: bounds)
        let shade = NSBezierPath(rect: bounds)
        shade.windingRule = .evenOdd
        var selection: CGRect?
        var label = "Drag to select an area   ·   Esc to cancel"
        if let pixels {
            let sx = bounds.width / CGFloat(image.width)
            let sy = bounds.height / CGFloat(image.height)
            let rect = CGRect(x: pixels.minX * sx, y: bounds.height - pixels.maxY * sy,
                              width: pixels.width * sx, height: pixels.height * sy)
            selection = rect
            shade.appendRect(rect)
            label = "\(Int(pixels.width)) × \(Int(pixels.height)) px"
        }
        NSColor.black.withAlphaComponent(0.42).setFill()
        shade.fill()
        if let selection {
            NSColor.white.setStroke()
            NSBezierPath(rect: selection).stroke()
        }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium),
            .foregroundColor: NSColor.white
        ]
        let size = label.size(withAttributes: attributes)
        let origin = selection == nil ? CGPoint(x: bounds.midX - size.width / 2, y: bounds.maxY - 72)
                                      : CGPoint(x: end.x + 18, y: end.y - 30)
        let point = CGPoint(x: min(max(12, origin.x), bounds.maxX - size.width - 12),
                            y: min(max(10, origin.y), bounds.maxY - size.height - 10))
        NSColor.black.withAlphaComponent(0.85).setFill()
        NSBezierPath(roundedRect: CGRect(origin: point, size: size).insetBy(dx: -9, dy: -5),
                     xRadius: 6, yRadius: 6).fill()
        label.draw(at: point, withAttributes: attributes)
    }
}
