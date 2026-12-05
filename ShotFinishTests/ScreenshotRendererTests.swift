import AppKit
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

    @Test func annotationsFollowSourcePixelsInPreviewAndPNG() async throws {
        var shot = try fixture()
        shot.edits.annotations = [
            Annotation(.arrow(CGPoint(x: 50, y: 80), CGPoint(x: 350, y: 80))),
            Annotation(.text(CGPoint(x: 100, y: 200), "Test"))
        ]
        let renderer = ScreenshotRenderer()
        for padding in [0, 48] {
            shot.style.padding = padding
            let preview = try await renderer.render(shot, maxDimension: shot.width / 2)
            let data = try await renderer.png(shot)
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let png = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            #expect(try pixel(png, padding + 160, padding + 80)[1] > 0)
            #expect(try pixel(preview, (padding + 160) / 2, (padding + 80) / 2)[1] > 0)
            #expect(try pixel(png, padding + 108, padding + 212)[0] < 100)
            #expect(try pixel(preview, (padding + 108) / 2, (padding + 212) / 2)[0] < 100)
        }
    }

    @Test func movingAndReshapingStayInsideTheCrop() {
        let size = CGSize(width: 300, height: 180)
        let arrow = Annotation(.arrow(CGPoint(x: 20, y: 30), CGPoint(x: 120, y: 30)))
        #expect(arrow.hit(CGPoint(x: 70, y: 30), tolerance: 5, in: size) == .body)
        let moved = arrow.moved(.body, by: CGSize(width: -100, height: 0), in: size)
        #expect(moved.content == .arrow(CGPoint(x: 0, y: 30), CGPoint(x: 100, y: 30)))
        let resized = moved.moved(.end, by: CGSize(width: 400, height: -200), in: size)
        #expect(resized.content == .arrow(CGPoint(x: 0, y: 30), CGPoint(x: 300, y: 0)))
        let label = Annotation(.text(.zero, "Label"))
        let edge = label.moved(.body, by: size, in: size).bounds(in: size)
        #expect(edge.maxX == size.width && edge.maxY == size.height)
    }

    @MainActor
    @Test func historyGroupsDragsAndStaysLocalToEachEditor() throws {
        _ = NSApplication.shared
        let image = try fixture().source
        let first = EditorModel(image: image, window: NSWindow())
        let second = EditorModel(image: image, window: NSWindow())
        first.beginAdjustment()
        first.change { $0.style.padding = 60 }
        first.change { $0.style.padding = 80 }
        first.endAdjustment()
        first.history.undo()
        #expect(first.shot.style.padding == 48)
        #expect(!first.hasChanges)
        first.history.redo()
        #expect(first.shot.style.padding == 80)
        let label = Annotation(.text(.zero, "First"))
        first.put(label)
        first.put(Annotation(.text(.zero, "Edited"), id: label.id))
        first.deleteSelection()
        first.history.undo()
        #expect(first.shot.edits.annotations.count == 1)
        first.history.undo()
        #expect(first.shot.edits.annotations == [label])
        #expect(second.shot.edits == Edits())
        #expect(!second.history.canUndo)
    }
}

extension ScreenshotRendererTests {
    @Test func failedWriteCanBeRetriedWithoutChangingThePNG() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let renderer = ScreenshotRenderer()
        let shot = try fixture()
        // A regular file cannot contain a child, even when the tests run with elevated permissions.
        let blocker = directory.appendingPathComponent("file")
        try Data([42]).write(to: blocker)
        await #expect(throws: (any Error).self) {
            try await renderer.save(shot, to: blocker.appendingPathComponent("invalid.png"))
        }
        #expect(try Data(contentsOf: blocker) == Data([42]))
        let destination = directory.appendingPathComponent("retry.png")
        try await renderer.save(shot, to: destination)
        let expected = try await renderer.render(shot)
        let file = try #require(CGImageSourceCreateWithURL(destination as CFURL, nil))
        let actual = try #require(CGImageSourceCreateImageAtIndex(file, 0, nil))
        #expect(actual.width == expected.width && actual.height == expected.height)
        #expect(try pixel(actual, 448, 298) == pixel(expected, 448, 298))
    }

    @Test func largeCaptureUsesBoundedPreviewAndFullSizeExport() async throws {
        let context = try #require(CGContext(data: nil, width: 3840, height: 2160, bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let shot = Screenshot(source: try #require(context.makeImage()))
        let renderer = ScreenshotRenderer()
        let preview = try await renderer.render(shot, maxDimension: 984)
        #expect(preview.width == 984 && preview.height == 564)
        let data = try await renderer.png(shot)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let output = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(output.width == 3936 && output.height == 2256)
    }

    @MainActor
    @Test func cancelledSelectionReleasesImageAndIgnoresFurtherDismissals() throws {
        _ = NSApplication.shared
        let screen = try #require(NSScreen.main)
        var cancellations = 0
        var image: CGImage? = try autoreleasepool { try fixture().source }
        weak var retainedImage = image
        let panel = SelectionPanel(screen: screen, image: try #require(image)) { result in
            if case .cancelled = result { cancellations += 1 }
        }
        image = nil
        #expect(retainedImage != nil)
        panel.cancelOperation(nil)
        panel.dismiss()
        panel.cancelOperation(nil)
        #expect(cancellations == 1)
        #expect(panel.contentView == nil)
        #expect(retainedImage == nil)
    }
}
