import XCTest
@testable import QuickerRecorderCore

final class AreaGeometryTests: XCTestCase {
    let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
    let box = CGRect(x: 100, y: 100, width: 400, height: 300) // top edge at y = 400

    // MARK: Handles

    func testCornersWinOverEdges() {
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 110, y: 395), in: box), .topLeft)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 490, y: 395), in: box), .topRight)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 110, y: 105), in: box), .bottomLeft)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 490, y: 105), in: box), .bottomRight)
    }

    func testEdgesWithinReach() {
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 300, y: 406), in: box), .top)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 300, y: 94), in: box), .bottom)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 93, y: 250), in: box), .left)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 507, y: 250), in: box), .right)
    }

    func testInsideAndFarAwayGrabNothing() {
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 300, y: 250), in: box), .none)
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 300, y: 420), in: box), .none)
        // Level with the top edge but well to the side of the box.
        XCTAssertEqual(AreaGeometry.handle(at: CGPoint(x: 600, y: 400), in: box), .none)
    }

    func testHandleCentres() {
        XCTAssertEqual(AreaGeometry.center(of: .topLeft, in: box), CGPoint(x: 100, y: 400))
        XCTAssertEqual(AreaGeometry.center(of: .right, in: box), CGPoint(x: 500, y: 250))
        XCTAssertEqual(AreaGeometry.center(of: .bottom, in: box), CGPoint(x: 300, y: 100))
        XCTAssertNil(AreaGeometry.center(of: .none, in: box))
    }

    // MARK: Moving

    func testMoveFollowsThePointer() {
        XCTAssertEqual(AreaGeometry.moved(box, dx: 50, dy: -20, within: bounds),
                       CGRect(x: 150, y: 80, width: 400, height: 300))
    }

    func testMoveStopsAtTheDisplayEdges() {
        XCTAssertEqual(AreaGeometry.moved(box, dx: -500, dy: 0, within: bounds).minX, 0)
        XCTAssertEqual(AreaGeometry.moved(box, dx: 900, dy: 0, within: bounds).maxX, 1000)
        XCTAssertEqual(AreaGeometry.moved(box, dx: 0, dy: 900, within: bounds).maxY, 800)
        XCTAssertEqual(AreaGeometry.moved(box, dx: 0, dy: -900, within: bounds).minY, 0)
        XCTAssertEqual(AreaGeometry.moved(box, dx: 900, dy: 0, within: bounds).size, box.size)
    }

    // MARK: Resizing, free

    func testEachHandleMovesOnlyItsEdges() {
        func resize(_ h: ResizeHandle) -> CGRect {
            AreaGeometry.resized(box, handle: h, dx: 10, dy: 10, ratio: nil, within: bounds)
        }
        XCTAssertEqual(resize(.right), CGRect(x: 100, y: 100, width: 410, height: 300))
        XCTAssertEqual(resize(.left), CGRect(x: 110, y: 100, width: 390, height: 300))
        XCTAssertEqual(resize(.top), CGRect(x: 100, y: 100, width: 400, height: 310))
        XCTAssertEqual(resize(.bottom), CGRect(x: 100, y: 110, width: 400, height: 290))
        XCTAssertEqual(resize(.topLeft), CGRect(x: 110, y: 100, width: 390, height: 310))
        XCTAssertEqual(resize(.topRight), CGRect(x: 100, y: 100, width: 410, height: 310))
        XCTAssertEqual(resize(.bottomLeft), CGRect(x: 110, y: 110, width: 390, height: 290))
        XCTAssertEqual(resize(.bottomRight), CGRect(x: 100, y: 110, width: 410, height: 290))
    }

    func testResizeStopsAtTheMinimumSide() {
        let r = AreaGeometry.resized(box, handle: .left, dx: 1000, dy: 0, ratio: nil, within: bounds)
        XCTAssertEqual(r.width, AreaGeometry.minimumDragSide)
        XCTAssertEqual(r.maxX, box.maxX, "the right edge stays put")
        let b = AreaGeometry.resized(box, handle: .bottom, dx: 0, dy: 1000, ratio: nil, within: bounds)
        XCTAssertEqual(b.height, AreaGeometry.minimumDragSide)
        XCTAssertEqual(b.maxY, box.maxY, "the top edge stays put")
    }

    func testResizeIsClippedToTheDisplay() {
        let r = AreaGeometry.resized(box, handle: .right, dx: 2000, dy: 0, ratio: nil, within: bounds)
        XCTAssertEqual(r.maxX, 1000)
    }

    // MARK: Resizing with an aspect ratio

    func testRatioSideHandlesSetTheHeightKeepingTheBottom() {
        let r = AreaGeometry.resized(box, handle: .right, dx: 80, dy: 0, ratio: 16 / 9, within: bounds)
        XCTAssertEqual(r.width, 480)
        XCTAssertEqual(r.height, 270, accuracy: 0.001)
        XCTAssertEqual(r.minY, 100)
    }

    func testRatioTopAndBottomSetTheWidthCentred() {
        let r = AreaGeometry.resized(box, handle: .top, dx: 0, dy: 60, ratio: 1, within: bounds)
        XCTAssertEqual(r.height, 360)
        XCTAssertEqual(r.width, 360)
        XCTAssertEqual(r.midX, box.midX)
    }

    func testRatioBottomCornersKeepTheTop() {
        let r = AreaGeometry.resized(box, handle: .bottomRight, dx: 40, dy: 0, ratio: 4 / 3, within: bounds)
        XCTAssertEqual(r.width, 440)
        XCTAssertEqual(r.height, 330, accuracy: 0.001)
        XCTAssertEqual(r.maxY, 400, accuracy: 0.001)
    }

    func testEveryRatioHandleKeepsTheRatio() {
        for handle in ResizeHandle.allCases where handle != .none {
            for ratio in [16.0 / 9, 4.0 / 3, 1, 9.0 / 16] {
                let start = CGRect(x: 300, y: 300, width: 200 * ratio, height: 200)
                let r = AreaGeometry.resized(start, handle: handle, dx: 13, dy: -7, ratio: ratio, within: bounds)
                XCTAssertEqual(r.width / r.height, ratio, accuracy: 0.001, "\(handle) at \(ratio)")
            }
        }
    }

    /// Dragging into the display's edge used to clip the box, losing the ratio, so the
    /// recording came out the wrong shape.
    func testRatioHoldsAtTheDisplayEdges() {
        let ratio: CGFloat = 16 / 9
        let nearTop = CGRect(x: 100, y: 500, width: 320, height: 180) // top at 680 of 800
        for handle in ResizeHandle.allCases where handle != .none {
            for (dx, dy) in [(400.0, 400.0), (-400.0, -400.0), (400.0, -400.0), (-400.0, 400.0)] {
                let r = AreaGeometry.resized(nearTop, handle: handle, dx: dx, dy: dy, ratio: ratio, within: bounds)
                XCTAssertEqual(r.width / r.height, ratio, accuracy: 0.001, "\(handle) by \(dx), \(dy)")
                XCTAssertTrue(bounds.insetBy(dx: -0.001, dy: -0.001).contains(r), "\(handle) by \(dx), \(dy): \(r)")
            }
        }
    }

    func testRatioResizeIntoTheEdgeStopsAtIt() {
        let ratio: CGFloat = 16 / 9
        let nearTop = CGRect(x: 100, y: 500, width: 320, height: 180)
        let r = AreaGeometry.resized(nearTop, handle: .right, dx: 400, dy: 0, ratio: ratio, within: bounds)
        XCTAssertEqual(r.maxY, 800, accuracy: 0.001, "grows until the top reaches the display's top")
        XCTAssertEqual(r.minX, 100)
        XCTAssertEqual(r.minY, 500)
    }

    // MARK: Drawing

    func testDrawInAnyDirection() {
        let start = CGPoint(x: 500, y: 400)
        XCTAssertEqual(AreaGeometry.drawn(from: start, to: CGPoint(x: 600, y: 450), ratio: nil, within: bounds),
                       CGRect(x: 500, y: 400, width: 100, height: 50))
        XCTAssertEqual(AreaGeometry.drawn(from: start, to: CGPoint(x: 400, y: 350), ratio: nil, within: bounds),
                       CGRect(x: 400, y: 350, width: 100, height: 50))
    }

    func testDrawWithARatioStaysUnderThePointer() {
        let r = AreaGeometry.drawn(from: CGPoint(x: 0, y: 0), to: CGPoint(x: 400, y: 100), ratio: 16 / 9, within: bounds)
        XCTAssertEqual(r.height, 100)
        XCTAssertEqual(r.width, 1600 / 9, accuracy: 0.001)
    }

    func testDrawIsClippedToTheDisplay() {
        let r = AreaGeometry.drawn(from: CGPoint(x: 900, y: 700), to: CGPoint(x: 1200, y: 900), ratio: nil, within: bounds)
        XCTAssertEqual(r, CGRect(x: 900, y: 700, width: 100, height: 100))
    }

    func testDrawWithARatioPastTheEdgeKeepsTheRatio() {
        let r = AreaGeometry.drawn(from: CGPoint(x: 900, y: 100), to: CGPoint(x: 1300, y: 400), ratio: 16 / 9, within: bounds)
        XCTAssertEqual(r.width / r.height, 16 / 9, accuracy: 0.001)
        XCTAssertEqual(r.maxX, 1000, accuracy: 0.001)
        XCTAssertEqual(r.minX, 900)
        XCTAssertEqual(r.minY, 100)
    }

    func testTinyBoxesAreUnusable() {
        XCTAssertFalse(AreaGeometry.isUsable(CGRect(x: 0, y: 0, width: 9, height: 300)))
        XCTAssertFalse(AreaGeometry.isUsable(.zero))
        XCTAssertTrue(AreaGeometry.isUsable(CGRect(x: 0, y: 0, width: 10, height: 10)))
    }

    // MARK: W and H fields

    func testTypingAWidthKeepsTheTopLeftCorner() {
        let r = AreaGeometry.sized(box, width: 600, height: nil, ratio: nil, within: bounds)
        XCTAssertEqual(r, CGRect(x: 100, y: 100, width: 600, height: 300))
        let t = AreaGeometry.sized(box, width: nil, height: 200, ratio: nil, within: bounds)
        XCTAssertEqual(t, CGRect(x: 100, y: 200, width: 400, height: 200), "the top edge stays at 400")
    }

    func testTypingWithARatioSetsTheOtherSide() {
        let r = AreaGeometry.sized(box, width: 320, height: nil, ratio: 16 / 9, within: bounds)
        XCTAssertEqual(r.size, CGSize(width: 320, height: 180))
        let h = AreaGeometry.sized(box, width: nil, height: 90, ratio: 16 / 9, within: bounds)
        XCTAssertEqual(h.size, CGSize(width: 160, height: 90))
    }

    func testTypedSizesAreLimitedToTheDisplayAndTheMinimum() {
        let big = AreaGeometry.sized(box, width: 5000, height: nil, ratio: nil, within: bounds)
        XCTAssertEqual(big.width, 1000)
        XCTAssertEqual(big.minX, 0, "moved left to fit")
        let small = AreaGeometry.sized(box, width: 1, height: nil, ratio: nil, within: bounds)
        XCTAssertEqual(small.width, AreaGeometry.minimumSelection)
        let tall = AreaGeometry.sized(box, width: nil, height: 790, ratio: nil, within: bounds)
        XCTAssertEqual(tall.minY, 0, "moved down to fit... or up: it stays on the display")
        XCTAssertEqual(tall.maxY, 790)
    }

    func testTypingWithNoBoxMakesOneInTheMiddle() {
        let r = AreaGeometry.sized(nil, width: 320, height: nil, ratio: nil, within: bounds)
        XCTAssertEqual(r.size, CGSize(width: 320, height: 180), "16:9 when the ratio is free")
        XCTAssertEqual(r.midX, 500)
        XCTAssertEqual(r.midY, 400)
        let h = AreaGeometry.sized(nil, width: nil, height: 300, ratio: 1, within: bounds)
        XCTAssertEqual(h.size, CGSize(width: 300, height: 300))
    }

    // MARK: Aspect pop-up

    func testReshapeKeepsTheWidthAndCentre() {
        let r = AreaGeometry.reshaped(box, ratio: 1, within: bounds)
        XCTAssertEqual(r.size, CGSize(width: 400, height: 400))
        XCTAssertEqual(r.midX, box.midX)
        XCTAssertEqual(r.midY, box.midY)
    }

    func testReshapeFitsWithinTheDisplay() {
        let wide = CGRect(x: 0, y: 300, width: 1000, height: 200)
        let r = AreaGeometry.reshaped(wide, ratio: 9 / 16, within: bounds)
        XCTAssertEqual(r.height, 760, accuracy: 0.001, "95% of the display's height")
        XCTAssertEqual(r.width / r.height, 9 / 16, accuracy: 0.001)
        XCTAssertTrue(bounds.contains(r))
    }

    func testAspectRatios() {
        XCTAssertNil(AreaAspect.free.ratio)
        XCTAssertEqual(AreaAspect(rawValue: "16:9"), .wide)
        XCTAssertEqual(AreaAspect.portrait.ratio!, 9 / 16, accuracy: 0.0001)
    }
}
