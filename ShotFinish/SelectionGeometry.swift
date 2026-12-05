import CoreGraphics

enum SelectionGeometry {
    // AppKit points use a bottom-left origin. CGImage crops use top-left pixels.
    static func pixels(from start: CGPoint, to end: CGPoint, bounds: CGRect, imageSize: CGSize) -> CGRect? {
        guard bounds.width > 0, bounds.height > 0, imageSize.width > 0, imageSize.height > 0 else { return nil }
        let drag = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(end.x - start.x), height: abs(end.y - start.y))
        let clipped = drag.intersection(bounds)
        guard !clipped.isEmpty else { return nil }
        let scaleX = imageSize.width / bounds.width
        let scaleY = imageSize.height / bounds.height
        let left = floor((clipped.minX - bounds.minX) * scaleX)
        let top = floor((bounds.maxY - clipped.maxY) * scaleY)
        let right = min(imageSize.width, ceil((clipped.maxX - bounds.minX) * scaleX))
        let bottom = min(imageSize.height, ceil((bounds.maxY - clipped.minY) * scaleY))
        return CGRect(x: left, y: top, width: right - left, height: bottom - top)
    }
}
