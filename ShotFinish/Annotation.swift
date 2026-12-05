import CoreGraphics
import CoreText
import Foundation

func rgb(_ hex: Int) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}

enum Ink: String, Codable, CaseIterable, Sendable {
    case red, orange, yellow, green, blue, violet, white, black

    var color: CGColor {
        switch self {
        case .red: rgb(0xE61F29)
        case .orange: rgb(0xFF8936)
        case .yellow: rgb(0xFFDC43)
        case .green: rgb(0x38CF89)
        case .blue: rgb(0x2463EB)
        case .violet: rgb(0x8752DB)
        case .white: rgb(0xFFFFFF)
        case .black: rgb(0x181A20)
        }
    }

    var contrast: CGColor {
        switch self {
        case .orange, .yellow, .green, .white: CGColor(gray: 0.08, alpha: 0.94)
        default: CGColor(gray: 1, alpha: 1)
        }
    }
}

struct ArrowStyle: Codable, Equatable, Sendable {
    var color: Ink = .red
    var width = 6
    var doubleEnded = false
}

struct TextStyle: Codable, Equatable, Sendable {
    var color: Ink = .white
    var size = 26
    var bold = true
    var background = true
}

// Positions are measured from the top-left corner of the original crop.
struct Annotation: Identifiable, Equatable, Sendable {
    enum Content: Equatable, Sendable {
        case arrow(CGPoint, CGPoint)
        case text(CGPoint, String)
    }

    enum Part { case body, start, end }

    let id: UUID
    var content: Content

    var arrow: ArrowStyle
    var textStyle: TextStyle

    init(_ content: Content, id: UUID = UUID(), arrow: ArrowStyle = ArrowStyle(), textStyle: TextStyle = TextStyle()) {
        self.arrow = arrow
        self.textStyle = textStyle
        self.content = content
        self.id = id
    }

    func bounds(in size: CGSize) -> CGRect {
        switch content {
        case let .arrow(a, b):
            return arrowPath(a, b).boundingBoxOfPath
        case let .text(origin, text):
            return CGRect(origin: origin, size: TextLayout(text, style: textStyle, fitting: size).size)
        }
    }

    func hit(_ point: CGPoint, tolerance: CGFloat, in size: CGSize) -> Part? {
        switch content {
        case let .arrow(a, b):
            if hypot(point.x - a.x, point.y - a.y) <= tolerance { return .start }
            if hypot(point.x - b.x, point.y - b.y) <= tolerance { return .end }
            let stroke = arrowPath(a, b).copy(strokingWithWidth: 2 * tolerance + CGFloat(arrow.width) + 4,
                                              lineCap: .round, lineJoin: .round, miterLimit: 1)
            return stroke.contains(point) ? .body : nil
        case .text:
            return bounds(in: size).insetBy(dx: -tolerance, dy: -tolerance).contains(point) ? .body : nil
        }
    }

    func moved(_ part: Part, by delta: CGSize, in size: CGSize) -> Annotation {
        let frame = bounds(in: size)
        let dx = min(max(delta.width, -frame.minX), size.width - frame.maxX)
        let dy = min(max(delta.height, -frame.minY), size.height - frame.maxY)
        var result = self
        switch content {
        case let .text(origin, text):
            result.content = .text(CGPoint(x: origin.x + dx, y: origin.y + dy), text)
        case let .arrow(a, b):
            switch part {
            case .body:
                result.content = .arrow(CGPoint(x: a.x + dx, y: a.y + dy), CGPoint(x: b.x + dx, y: b.y + dy))
            case .start:
                result.content = .arrow(CGPoint(x: a.x + delta.width, y: a.y + delta.height).clamped(to: size), b)
            case .end:
                result.content = .arrow(a, CGPoint(x: b.x + delta.width, y: b.y + delta.height).clamped(to: size))
            }
        }
        return result
    }

    private func arrowPath(_ a: CGPoint, _ b: CGPoint) -> CGPath {
        let path = CGMutablePath()
        let angle = atan2(b.y - a.y, b.x - a.x)
        let length = min(12 + 2 * CGFloat(arrow.width), hypot(b.x - a.x, b.y - a.y) * 0.45)
        path.move(to: a)
        path.addLine(to: b)
        func head(at tip: CGPoint, direction: CGFloat) {
            for offset in [-0.5, 0.5] {
                path.move(to: tip)
                path.addLine(to: CGPoint(x: tip.x - length * cos(direction + offset),
                                         y: tip.y - length * sin(direction + offset)))
            }
        }
        head(at: b, direction: angle)
        if arrow.doubleEnded { head(at: a, direction: angle + .pi) }
        return path
    }

    func draw(in context: CGContext, size: CGSize) {
        context.saveGState()
        defer { context.restoreGState() }
        switch content {
        case let .arrow(a, b):
            let path = arrowPath(a, b)
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.setStrokeColor(arrow.color.contrast)
            context.setLineWidth(CGFloat(arrow.width) + 4)
            context.addPath(path)
            context.strokePath()
            context.setStrokeColor(arrow.color.color)
            context.setLineWidth(CGFloat(arrow.width))
            context.addPath(path)
            context.strokePath()
        case let .text(origin, text):
            let layout = TextLayout(text, style: textStyle, fitting: size)
            let rect = CGRect(origin: origin, size: layout.size)
            if textStyle.background {
                context.setFillColor(textStyle.color.contrast)
                context.addPath(CGPath(roundedRect: rect, cornerWidth: 7, cornerHeight: 7, transform: nil))
                context.fillPath()
            } else {
                context.setShadow(offset: .zero, blur: 3, color: textStyle.color.contrast)
            }
            context.translateBy(x: origin.x, y: rect.maxY)
            context.scaleBy(x: layout.scale, y: -layout.scale)
            context.textMatrix = .identity
            context.textPosition = CGPoint(x: 10, y: 6 + layout.descent)
            CTLineDraw(layout.line, context)
        }
    }
}

extension CGPoint {
    func clamped(to size: CGSize) -> CGPoint {
        CGPoint(x: min(max(x, 0), size.width), y: min(max(y, 0), size.height))
    }
}

private struct TextLayout {
    let line: CTLine
    let descent: CGFloat
    let scale: CGFloat
    let size: CGSize

    init(_ text: String, style: TextStyle, fitting limit: CGSize) {
        let font = style.bold ? "Helvetica-Bold" : "Helvetica"
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName(font as CFString, CGFloat(style.size), nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): style.color.color
        ]
        line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
        var ascent: CGFloat = 0
        var baseline: CGFloat = 0
        let width = ceil(CTLineGetTypographicBounds(line, &ascent, &baseline, nil)) + 20
        let height = ceil(ascent + baseline) + 12
        descent = baseline
        scale = min(1, limit.width / width, limit.height / height)
        size = CGSize(width: width * scale, height: height * scale)
    }
}
