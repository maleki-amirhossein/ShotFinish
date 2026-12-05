import CoreGraphics
import Foundation
import ImageIO
import Testing

struct ScreenshotRendererTests {
    private func fixture() throws -> Screenshot {
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: 800, height: 500, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: space,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.setFillColor(CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: 800, height: 500))
        return Screenshot(source: try #require(context.makeImage()))
    }

    private func pixel(_ image: CGImage, _ x: Int, _ y: Int) throws -> [UInt8] {
        let unit = CGRect(x: 0, y: 0, width: 1, height: 1)
        let sample = try #require(image.cropping(to: unit.offsetBy(dx: CGFloat(x), dy: CGFloat(y))))
        let space = try #require(CGColorSpace(name: CGColorSpace.sRGB))
        let context = try #require(CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8,
                                             bytesPerRow: 4, space: space,
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        context.draw(sample, in: unit)
        let bytes = try #require(context.data).assumingMemoryBound(to: UInt8.self)
        return Array(UnsafeBufferPointer(start: bytes, count: 4))
    }

    @Test func pngPreservesFullSizeAndMatchesPreview() async throws {
        let shot = try fixture()
        let renderer = ScreenshotRenderer()
        let preview = try await renderer.render(shot, maxDimension: 448)
        #expect(preview.width == 448 && preview.height == 298)
        let data = try await renderer.png(shot)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let output = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(output.width == 896 && output.height == 596)
        #expect(output.colorSpace?.name == CGColorSpace.sRGB)
        #expect(try pixel(output, 448, 298) == [255, 0, 0, 255])
        #expect(try pixel(preview, 224, 149) == pixel(output, 448, 298))
        #expect(try pixel(output, 0, 0) != pixel(output, 895, 595))
    }

    @Test func cornersShadowAndSolidBackgroundAffectExpectedPixels() async throws {
        var shot = try fixture()
        shot.style.background = .paper
        shot.style.shadow = 0
        let renderer = ScreenshotRenderer()
        let rounded = try await renderer.render(shot)
        #expect(try pixel(rounded, 48, 48) == pixel(rounded, 0, 0))
        shot.style.cornerRadius = 0
        shot.style.shadow = 80
        let square = try await renderer.render(shot)
        #expect(try pixel(square, 48, 48) == [255, 0, 0, 255])
        #expect(try pixel(square, 448, 550)[0] < pixel(rounded, 448, 550)[0])
        shot.style.background = .graphite
        let dark = try await renderer.render(shot)
        #expect(try pixel(dark, 0, 0)[0] < pixel(rounded, 0, 0)[0])
    }

    @Test func zeroPaddingPreservesSourceDimensions() async throws {
        var shot = try fixture()
        shot.style.padding = 0
        shot.style.cornerRadius = 0
        let output = try await ScreenshotRenderer().render(shot)
        #expect(output.width == 800 && output.height == 500)
        #expect(try pixel(output, 0, 0) == [255, 0, 0, 255])
    }
}
