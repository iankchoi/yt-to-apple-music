import CoreGraphics
import Testing
@testable import LucyCore

@Suite struct CropSquareTests {
    let start = CropSquare(rect: CGRect(x: 50, y: 0, width: 300, height: 300), bounds: CGSize(width: 400, height: 300))

    @Test func movingStopsAtTheEdges() {
        var crop = start
        crop.move(to: CGPoint(x: 80, y: 20))
        #expect(crop.rect == CGRect(x: 80, y: 0, width: 300, height: 300))
        crop.move(to: CGPoint(x: 900, y: -5))
        #expect(crop.rect.origin == CGPoint(x: 100, y: 0))
    }
    @Test func draggingACornerKeepsTheOppositeOneStill() {
        var crop = start
        crop.drag(right: true, bottom: true, to: CGPoint(x: 150, y: 90))
        #expect(crop.rect == CGRect(x: 50, y: 0, width: 100, height: 100))
        crop = start
        crop.drag(right: false, bottom: false, to: CGPoint(x: 250, y: 220))
        #expect(crop.rect == CGRect(x: 250, y: 200, width: 100, height: 100))
    }
    @Test func cornersCantLeaveThePictureOrShrinkToNothing() {
        var crop = start
        crop.drag(right: true, bottom: true, to: CGPoint(x: 999, y: 999))
        #expect(crop.rect == CGRect(x: 50, y: 0, width: 300, height: 300))
        crop.drag(right: true, bottom: true, to: CGPoint(x: -10, y: -10))
        #expect(crop.rect == CGRect(x: 50, y: 0, width: 60, height: 60))
    }
    @Test func resizingStaysAroundTheMiddle() {
        var crop = start
        crop.resize(to: 100)
        #expect(crop.rect == CGRect(x: 150, y: 100, width: 100, height: 100))
        crop.move(to: CGPoint(x: 0, y: 0))
        crop.resize(to: 5000)
        #expect(crop.rect == CGRect(x: 0, y: 0, width: 300, height: 300))
    }
}
