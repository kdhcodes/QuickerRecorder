import XCTest
@testable import QuickerRecorderCore

final class GifPlanTests: XCTestCase {
    func testScalesDownToTheMaximumWidth() {
        let plan = GifPlan(start: 0, end: 1, sourceWidth: 1920, sourceHeight: 1080)
        XCTAssertEqual(plan.width, 800)
        XCTAssertEqual(plan.height, 450)
    }

    func testNeverScalesUp() {
        let plan = GifPlan(start: 0, end: 1, sourceWidth: 640, sourceHeight: 360)
        XCTAssertEqual(plan.width, 640)
        XCTAssertEqual(plan.height, 360)
    }

    func testKeepsTallShapes() {
        let plan = GifPlan(start: 0, end: 1, sourceWidth: 1080, sourceHeight: 1920)
        XCTAssertEqual(plan.width, 800)
        XCTAssertEqual(Double(plan.height), 1920 * 800 / 1080, accuracy: 1)
    }

    func testFramesCoverTheKeptRangeAtTheFrameRate() {
        let plan = GifPlan(start: 2, end: 4, sourceWidth: 800, sourceHeight: 600, fps: 10)
        XCTAssertEqual(plan.frameTimes.count, 20)
        XCTAssertEqual(plan.frameTimes.first, 2)
        XCTAssertEqual(plan.frameTimes.last!, 3.9, accuracy: 1e-9)
        XCTAssertEqual(plan.delay, 0.1, accuracy: 1e-9)
        XCTAssertTrue(plan.frameTimes.allSatisfy { $0 >= 2 && $0 < 4 })
    }

    func testAPartialLastFrameIsIncluded() {
        let plan = GifPlan(start: 0, end: 1.05, sourceWidth: 100, sourceHeight: 100, fps: 10)
        XCTAssertEqual(plan.frameTimes.count, 11)
    }

    func testAnEmptyRangeStillMakesOneFrame() {
        let plan = GifPlan(start: 3, end: 3, sourceWidth: 100, sourceHeight: 100)
        XCTAssertEqual(plan.frameTimes, [3])
    }

    func testDefaults() {
        let plan = GifPlan(start: 0, end: 1, sourceWidth: 100, sourceHeight: 100)
        XCTAssertEqual(plan.frameTimes.count, 15)
        XCTAssertEqual(plan.delay, 1.0 / 15, accuracy: 1e-9)
    }
}
