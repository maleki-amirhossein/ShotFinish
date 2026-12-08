import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

enum BackgroundPreset: String, Codable, CaseIterable, Sendable {
    case mist = "Mist"
    case bloom = "Bloom"
    case tide = "Tide"
    case dusk = "Dusk"
    case citrus = "Citrus"
    case forest = "Forest"
    case snow = "Snow"
    case paper = "Paper"
    case graphite = "Graphite"

    var colors: [CGColor] {
        switch self {
        case .mist:
            [CGColor(srgbRed: 0.72, green: 0.91, blue: 0.96, alpha: 1),
             CGColor(srgbRed: 0.77, green: 0.74, blue: 0.97, alpha: 1)]
        case .bloom: [rgb(0xFFCDD9), rgb(0xAC86EF)]
        case .tide: [rgb(0x6EF2CD), rgb(0x1465BB)]
        case .dusk: [rgb(0x29234E), rgb(0xA34D88)]
        case .citrus: [rgb(0xFFEA83), rgb(0xFF745C)]
        case .forest: [rgb(0x143A39), rgb(0x72B582)]
        case .snow: [rgb(0xFFFFFF)]
        case .paper:
            [CGColor(srgbRed: 0.97, green: 0.95, blue: 0.91, alpha: 1)]
        case .graphite:
            [CGColor(srgbRed: 0.125, green: 0.145, blue: 0.157, alpha: 1)]
        }
    }
}

struct ScreenshotStyle: Codable, Equatable, Sendable {
    var background = BackgroundPreset.mist
    var padding = 48
    var cornerRadius = 12
    var shadow = 25
}

struct Edits: Equatable, Sendable {
    var style = ScreenshotStyle()
    var annotations: [Annotation] = []
}

struct Screenshot: Sendable {
    let source: CGImage
    var edits = Edits()
    var style: ScreenshotStyle {
        get { edits.style }
        set { edits.style = newValue }
    }
    var sourceSize: CGSize { CGSize(width: source.width, height: source.height) }

    var width: Int { source.width + 2 * style.padding }
    var height: Int { source.height + 2 * style.padding }

    // Round up in steps so small window resizes can reuse the current preview.
    func previewLimit(fitScale: CGFloat, displayScale: CGFloat) -> Int {
        let longest = max(width, height)
        let visible = CGFloat(longest) * max(0, fitScale) * displayScale
        let bucket = Int(ceil(min(visible, 2048) / 256)) * 256
        return min(longest, max(256, bucket))
    }
}

enum RenderError: LocalizedError {
    case allocation, encoding, clipboard

    var errorDescription: String? {
        switch self {
        case .allocation: "Couldn’t render this image. Try less padding or a smaller capture."
        case .encoding: "Couldn’t create the PNG. Try exporting again."
        case .clipboard: "Couldn’t update the clipboard. Try copying again."
        }
    }
}

// Serialize bitmap allocations and skip superseded slider previews.
actor ScreenshotRenderer {
    static let shared = ScreenshotRenderer()

    func render(_ shot: Screenshot, maxDimension: Int? = nil) throws -> CGImage {
        try Task.checkCancellation()
        let longest = max(shot.width, shot.height)
        let scale = min(1, CGFloat(maxDimension ?? longest) / CGFloat(longest))
        let width = max(1, Int((CGFloat(shot.width) * scale).rounded()))
        let height = max(1, Int((CGFloat(shot.height) * scale).rounded()))
        // Limit a single uncompressed RGBA buffer to 512 MiB.
        guard width <= 134_217_728 / height,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height,
                                      bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw RenderError.allocation }

        context.scaleBy(x: CGFloat(width) / CGFloat(shot.width), y: CGFloat(height) / CGFloat(shot.height))
        let canvas = CGRect(x: 0, y: 0, width: shot.width, height: shot.height)
        let colors = shot.style.background.colors
        if colors.count == 1 {
            context.setFillColor(colors[0])
            context.fill(canvas)
        } else {
            guard let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)
            else { throw RenderError.allocation }
            context.drawLinearGradient(gradient, start: CGPoint(x: 0, y: canvas.height),
                                       end: CGPoint(x: canvas.width, y: 0), options: [])
        }

        let inset = CGFloat(shot.style.padding)
        let rect = canvas.insetBy(dx: inset, dy: inset)
        let radius = min(CGFloat(shot.style.cornerRadius), min(rect.width, rect.height) / 2)
        let shape = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
        if shot.style.shadow > 0 && inset > 0 {
            context.saveGState()
            // Core Graphics shadow offsets and blur are in device space.
            let shadow = CGColor(gray: 0, alpha: CGFloat(shot.style.shadow) / 100)
            context.setShadow(offset: CGSize(width: 0, height: -6 * scale), blur: 18 * scale, color: shadow)
            context.setFillColor(CGColor(gray: 0, alpha: 1))
            context.addPath(shape)
            context.fillPath()
            context.restoreGState()
        }
        context.addPath(shape)
        context.clip()
        context.interpolationQuality = .high
        context.draw(shot.source, in: rect)
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        for annotation in shot.edits.annotations {
            annotation.draw(in: context, size: shot.sourceSize)
        }
        guard let image = context.makeImage() else { throw RenderError.allocation }
        return image
    }

    func png(_ shot: Screenshot) throws -> Data {
        let image = try render(shot)
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
        else { throw RenderError.encoding }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw RenderError.encoding }
        return data as Data
    }

    @discardableResult
    func save(_ shot: Screenshot, to url: URL) throws -> Data {
        let data = try png(shot)
        try data.write(to: url, options: .atomic)
        return data
    }
}
