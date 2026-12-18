import CoreGraphics
import Testing
@testable import ShowTellCore

@Test func aFrameTakesTheSampleClosestToItsMoment() {
    let samples = [0, 100, 200, 300].map { PointerSample(atMs: $0, point: CGPoint(x: $0, y: 0)) }
    #expect(Pointer.nearest(samples, to: 240)?.atMs == 200)
    #expect(Pointer.nearest(samples, to: 500)?.atMs == 300)
    #expect(Pointer.nearest([], to: 240) == nil)
}

@Test func aFrameWhileThePointerWasOffTheScreenHasNoPointer() {
    // The pointer left the recorded screen after 300 ms: no sample was taken after it.
    let samples = [0, 100, 200, 300].map { PointerSample(atMs: $0, point: CGPoint(x: $0, y: 0)) }
    #expect(Pointer.nearest(samples, to: 4000) == nil)
}

@Test func aScreenPointScalesOntoTheFrame() {
    let point = Pointer.onImage(CGPoint(x: 756, y: 491), screen: CGSize(width: 1512, height: 982), image: CGSize(width: 1280, height: 831))
    #expect(point == CGPoint(x: 640, y: 415.5))
}

@Test func aCropIsCentredOnThePointer() {
    let rect = Pointer.crop(around: CGPoint(x: 700, y: 500), size: CGSize(width: 480, height: 300), within: CGSize(width: 1512, height: 982))
    #expect(rect == CGRect(x: 460, y: 350, width: 480, height: 300))
}

@Test func aCropNearAnEdgeMovesInsideTheScreen() {
    let bounds = CGSize(width: 1512, height: 982)
    let size = CGSize(width: 480, height: 300)
    #expect(Pointer.crop(around: CGPoint(x: 10, y: 5), size: size, within: bounds) == CGRect(x: 0, y: 0, width: 480, height: 300))
    #expect(Pointer.crop(around: CGPoint(x: 1510, y: 980), size: size, within: bounds) == CGRect(x: 1032, y: 682, width: 480, height: 300))
}

@Test func aCropLargerThanTheScreenIsCutToIt() {
    let rect = Pointer.crop(around: CGPoint(x: 100, y: 100), size: CGSize(width: 480, height: 300), within: CGSize(width: 400, height: 200))
    #expect(rect == CGRect(x: 0, y: 0, width: 400, height: 200))
}
