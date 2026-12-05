import CoreGraphics
import Testing

struct SelectionGeometryTests {
    private let bounds = CGRect(x: 0, y: 0, width: 100, height: 80)

    @Test func convertsBottomLeftPointsToTopLeftPixels() {
        let rect = SelectionGeometry.pixels(from: CGPoint(x: 10, y: 15), to: CGPoint(x: 40, y: 35),
                                            bounds: bounds, imageSize: bounds.size)
        #expect(rect == CGRect(x: 10, y: 45, width: 30, height: 20))
    }

    @Test func roundsReversedRetinaDragOutward() {
        let rect = SelectionGeometry.pixels(from: CGPoint(x: 22.2, y: 35.4), to: CGPoint(x: 3.8, y: 8.2),
                                            bounds: bounds, imageSize: CGSize(width: 200, height: 160))
        #expect(rect == CGRect(x: 7, y: 89, width: 38, height: 55))
    }

    @Test func clampsAtEdgesOnOffsetDisplay() {
        let display = CGRect(x: -100, y: 80, width: 100, height: 80)
        let rect = SelectionGeometry.pixels(from: CGPoint(x: -110, y: 180), to: CGPoint(x: -25, y: 70),
                                            bounds: display, imageSize: CGSize(width: 200, height: 120))
        #expect(rect == CGRect(x: 0, y: 0, width: 150, height: 120))
    }

    @Test func rejectsClicksLinesAndOutsideDrags() {
        let point = CGPoint(x: 10.2, y: 20.3)
        for end in [point, CGPoint(x: point.x, y: 60), CGPoint(x: 70, y: point.y)] {
            #expect(SelectionGeometry.pixels(from: point, to: end, bounds: bounds, imageSize: bounds.size) == nil)
        }
        #expect(SelectionGeometry.pixels(from: CGPoint(x: -20, y: -30), to: .zero,
                                         bounds: bounds, imageSize: bounds.size) == nil)
    }
}
