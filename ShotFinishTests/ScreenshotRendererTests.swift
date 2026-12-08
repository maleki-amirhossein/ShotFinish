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

extension ScreenshotRendererTests {
    @Test func allBackgroundsRenderInPreviewAndPNG() async throws {
        var shot = try fixture()
        shot.style.shadow = 0
        let renderer = ScreenshotRenderer()
        var samples = Set<[UInt8]>()
        for preset in BackgroundPreset.allCases {
            shot.style.background = preset
            let preview = try await renderer.render(shot, maxDimension: 448)
            let data = try await renderer.png(shot)
            let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
            let png = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
            let corner = try pixel(png, 0, 0)
            samples.insert(corner)
            let small = try pixel(preview, 0, 0)
            #expect(zip(corner, small).allSatisfy { abs(Int($0) - Int($1)) <= 2 })
            #expect((try pixel(png, 895, 595) == corner) == (preset.colors.count == 1))
        }
        #expect(samples.count == BackgroundPreset.allCases.count)
    }

    @Test func customMarksChangeExportPixelsAndHitAreas() async throws {
        var shot = try fixture()
        let arrow = Annotation(.arrow(CGPoint(x: 80, y: 80), CGPoint(x: 400, y: 80)),
                               arrow: ArrowStyle(color: .blue, width: 18, doubleEnded: true))
        var label = Annotation(.text(CGPoint(x: 100, y: 200), "Label"),
                               textStyle: TextStyle(color: .black, size: 48, bold: false, background: true))
        let size = shot.sourceSize
        #expect(arrow.hit(CGPoint(x: 119, y: 101), tolerance: 1, in: size) == .body)
        #expect(arrow.hit(CGPoint(x: 250, y: 88), tolerance: 1, in: size) == .body)
        #expect(label.bounds(in: size).height > 50)
        shot.edits.annotations = [arrow, label]
        let renderer = ScreenshotRenderer()
        let data = try await renderer.png(shot)
        let source = try #require(CGImageSourceCreateWithData(data as CFData, nil))
        let png = try #require(CGImageSourceCreateImageAtIndex(source, 0, nil))
        #expect(try pixel(png, 298, 136)[2] > 200)
        #expect(try pixel(png, 167, 149)[2] > 200)
        #expect(try pixel(png, 156, 254)[1] > 240)
        label.textStyle.background = false
        shot.edits.annotations[1] = label
        let plain = try await renderer.render(shot)
        #expect(try pixel(plain, 156, 254)[1] < 50)
    }

    @MainActor
    @Test func changingThicknessIsOneEditAndOnlyAffectsTheSelectedArrow() throws {
        _ = NSApplication.shared
        let editor = EditorModel(image: try fixture().source, window: NSWindow())
        let first = Annotation(.arrow(.zero, CGPoint(x: 120, y: 80)))
        let second = Annotation(.arrow(CGPoint(x: 50, y: 100), CGPoint(x: 300, y: 120)))
        editor.put(first)
        editor.put(second)
        editor.beginAdjustment()
        for width in 7...18 {
            editor.setArrow(ArrowStyle(color: .violet, width: width, doubleEnded: true))
        }
        editor.endAdjustment()
        #expect(editor.shot.edits.annotations.first == first)
        #expect(editor.selected?.arrow.width == 18)
        editor.history.undo()
        #expect(editor.selected == second)
        #expect(editor.arrowStyle == ArrowStyle())
        editor.history.redo()
        #expect(editor.selected?.arrow == ArrowStyle(color: .violet, width: 18, doubleEnded: true))
    }

    @MainActor
    @Test func preferencesMergeAcrossWindowsWithoutSavingContent() throws {
        _ = NSApplication.shared
        let suite = "Styles-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let image = try fixture().source
        func open() -> EditorModel { EditorModel(image: image, window: NSWindow(), defaults: defaults) }
        let first = open()
        let second = open()
        first.change { $0.style.background = .tide }
        second.change { $0.style.padding = 72 }
        first.setArrow(ArrowStyle(color: .green, width: 14, doubleEnded: true))
        let mark = Annotation(.text(CGPoint(x: 700, y: 460), "PRIVATE_LABEL"))
        first.put(mark)
        first.setText(TextStyle(color: .yellow, size: 72, bold: false, background: false))
        let resized = try #require(first.selected)
        #expect(resized.bounds(in: first.shot.sourceSize).maxX <= 800)
        #expect(resized.bounds(in: first.shot.sourceSize).maxY <= 500)
        first.history.undo()
        #expect(first.selected == mark)
        first.history.redo()
        #expect(first.selected == resized)
        #expect(second.shot.style.background == .mist)
        let next = open()
        #expect(next.shot.style.background == .tide)
        #expect(next.shot.style.padding == 72)
        #expect(next.arrowStyle == first.arrowStyle)
        #expect(next.textStyle == resized.textStyle)
        #expect(next.shot.edits.annotations.isEmpty)
        #expect(!next.hasChanges && !next.history.canUndo)
        let saved = try #require(defaults.data(forKey: "editorStyles.v1"))
        #expect(!String(decoding: saved, as: UTF8.self).contains("PRIVATE_LABEL"))
        defaults.set(Data("invalid".utf8), forKey: "editorStyles.v1")
        #expect(open().shot.style == ScreenshotStyle())
    }
}

extension ScreenshotRendererTests {
    @MainActor
    @Test func historyRecordsOnlySuccessfulOptedInExports() async throws {
        _ = NSApplication.shared
        let directory = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let location = directory.appendingPathComponent("History")
        let history = ExportHistory(defaults: nil, directory: location)
        let editor = EditorModel(image: try fixture().source, window: NSWindow(), exportHistory: history)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }

        #expect(!history.isEnabled)
        await editor.export(to: .clipboard(board))?.value
        #expect(history.entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: location.path))

        history.setEnabled(true)
        editor.change { $0.style.background = .dusk }
        await editor.export(to: .file(directory))?.value
        #expect(editor.hasChanges)
        #expect(history.entries.isEmpty)
        await editor.export(to: .clipboard(board))?.value
        #expect(!editor.hasChanges)
        let copied = try #require(board.data(forType: .png))
        let first = try #require(history.entries.first)
        let storedCopy = try await history.data(for: first)
        #expect(storedCopy == copied)

        let file = directory.appendingPathComponent("test.png")
        await editor.export(to: .file(file))?.value
        #expect(history.entries.count == 2)
        let saved = try #require(history.entries.first)
        let recovered = directory.appendingPathComponent("recovered.png")
        try await history.save(saved, to: recovered)
        #expect(try Data(contentsOf: recovered) == Data(contentsOf: file))
        #expect(history.entries.count == 2)

        // A history write failure cannot turn a successful export into an editor failure.
        #expect(await history.clear().value)
        try Data().write(to: location)
        editor.change { $0.style.padding = 60 }
        await editor.export(to: .file(file))?.value
        #expect(editor.errorMessage == nil)
        #expect(!editor.hasChanges)
        #expect(editor.confirmation == "PNG saved · history unavailable")
        #expect(history.warning != nil)
    }

    @MainActor
    @Test func historyRetainsFiftyEntriesAndSupportsRelaunchDeleteAndClear() async throws {
        let suite = "ExportHistory-" + UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let location = URL.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: location) }
        let history = ExportHistory(defaults: defaults, directory: location)
        #expect(await history.refresh().value)
        history.setEnabled(true)
        let token = try #require(history.recordingToken)
        let png = try await ScreenshotRenderer.shared.png(fixture())
        #expect(await history.record(png, token: token))
        let oldest = try #require(history.entries.first)
        for _ in 0..<ExportHistory.limit {
            #expect(await history.record(png, token: token))
        }
        #expect(history.entries.count == 50)
        #expect(!history.entries.contains(oldest))
        #expect(try FileManager.default.contentsOfDirectory(atPath: location.path).count == 50)

        let reopened = ExportHistory(defaults: defaults, directory: location)
        #expect(reopened.isEnabled)
        #expect(await reopened.refresh().value)
        #expect(reopened.entries.map(\.id) == history.entries.map(\.id))
        let first = try #require(reopened.entries.first)
        let preview = try await reopened.preview(for: first, maxDimension: 88)
        #expect(max(preview.width, preview.height) == 88)
        reopened.setEnabled(false)
        #expect(reopened.entries.count == 50)
        #expect(!ExportHistory(defaults: defaults, directory: location).isEnabled)
        #expect(await reopened.delete(first).value)
        #expect(reopened.entries.count == 49)

        reopened.setEnabled(true)
        let previousToken = try #require(reopened.recordingToken)
        #expect(await reopened.clear().value)
        #expect(await reopened.record(png, token: previousToken))
        #expect(reopened.entries.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: location.path))
    }

    @Test func previewTracksDisplayScaleWithoutChangingExportSize() throws {
        let shot = try fixture()
        #expect(shot.previewLimit(fitScale: 0.5, displayScale: 1) == 512)
        #expect(shot.previewLimit(fitScale: 0.51, displayScale: 1) == 512)
        #expect(shot.previewLimit(fitScale: 0.5, displayScale: 2) == 896)
        #expect(shot.width == 896 && shot.height == 596)
    }

    @MainActor
    @Test func clipboardAndFileMatchAndOnlySuccessfulDeliveryClearsChanges() async throws {
        _ = NSApplication.shared
        let window = NSWindow()
        let editor = EditorModel(image: try fixture().source, window: window)
        editor.change { $0.style.background = .dusk }
        editor.put(Annotation(.arrow(CGPoint(x: 40, y: 60), CGPoint(x: 320, y: 80)),
                              arrow: ArrowStyle(color: .yellow, width: 10, doubleEnded: true)))
        editor.put(Annotation(.text(CGPoint(x: 60, y: 200), "Beta"),
                              textStyle: TextStyle(color: .green, size: 44, bold: false)))
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("test.png")
        await editor.export(to: .file(directory))?.value
        #expect(editor.errorMessage != nil)
        #expect(editor.hasChanges)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        await editor.export(to: .clipboard(board))?.value
        #expect(editor.errorMessage == nil)
        #expect(!editor.hasChanges)
        let copied = try #require(board.data(forType: .png))
        editor.change { $0.style.padding = 80 }
        #expect(editor.hasChanges)
        editor.history.undo()
        #expect(!editor.hasChanges)
        await editor.export(to: .file(file))?.value
        #expect(editor.errorMessage == nil)
        #expect(try Data(contentsOf: file) == copied)
    }
}
