import XCTest
@testable import QuickerRecorderCore

final class H264FittingTests: XCTestCase {
    func testSizesAreEvenAndAtLeastTwo() {
        XCTAssertEqual(H264Fitting.even(1081), 1080)
        XCTAssertEqual(H264Fitting.even(1), 2)
    }

    func testAcceptedSizeIsKept() {
        let size = H264Fitting.fit(width: 1921, height: 1081) { _, _ in true }
        XCTAssertEqual(size.width, 1920)
        XCTAssertEqual(size.height, 1080)
    }

    func testBigSizesFitIn4KFirst() {
        var tried = [(Int, Int)]()
        let size = H264Fitting.fit(width: 6016, height: 3384) { w, h in tried.append((w, h)); return true }
        XCTAssertEqual(tried.count, 1)
        XCTAssertLessThanOrEqual(size.width, 4096)
        XCTAssertLessThanOrEqual(size.height, 2304)
        XCTAssertEqual(Double(size.width) / Double(size.height), 6016.0 / 3384, accuracy: 0.01)
    }

    func testPortraitUsesThePortraitLimit() {
        let size = H264Fitting.fit(width: 3384, height: 6016) { _, _ in true }
        XCTAssertLessThanOrEqual(size.width, 2304)
        XCTAssertLessThanOrEqual(size.height, 4096)
    }

    func testShrinksUntilTheEncoderAccepts() {
        let size = H264Fitting.fit(width: 4000, height: 2000) { w, _ in w <= 3000 }
        XCTAssertLessThanOrEqual(size.width, 3000)
        XCTAssertGreaterThan(size.width, 2600, "shrinks in 10% steps, not more")
    }

    func testFullSizeWhenNothingIsAccepted() {
        let size = H264Fitting.fit(width: 1920, height: 1080) { _, _ in false }
        XCTAssertEqual(size.width, 1920)
        XCTAssertEqual(size.height, 1080)
    }
}

final class TrimTests: XCTestCase {
    func testWhichFilesCanBeTrimmed() {
        for ext in ["mp4", "MOV", "m4v", "m4a"] { XCTAssertTrue(Trim.canTrim(pathExtension: ext), ext) }
        for ext in ["mp3", "flac", "ogg", "qma", ""] { XCTAssertFalse(Trim.canTrim(pathExtension: ext), ext) }
    }

    func testStopAndTrimLabelRule() {
        func opens(_ ext: String?, trim: Bool = true, audioOnly: Bool = false, format: String = "aac") -> Bool {
            Trim.stopWillOpenTrimmer(trimAfterRecord: trim, recordingPathExtension: ext, audioOnly: audioOnly, audioFormat: format)
        }
        XCTAssertTrue(opens("mov"))
        XCTAssertFalse(opens("mov", trim: false))
        XCTAssertFalse(opens(nil))
        XCTAssertTrue(opens("m4a", audioOnly: true))
        XCTAssertTrue(opens("m4a", audioOnly: true, format: "alac"))
        XCTAssertTrue(opens("qma", audioOnly: true), "mic + system audio, joined into one .m4a")
        XCTAssertFalse(opens("m4a", audioOnly: true, format: "mp3"), "converted to MP3 after stopping")
        XCTAssertFalse(opens("flac", audioOnly: true, format: "flac"))
        XCTAssertFalse(opens("ogg", audioOnly: true, format: "opus"))
        XCTAssertFalse(opens("qma", audioOnly: true, format: "mp3"))
    }

    func testInAndOutPointsStayInOrder() {
        XCTAssertEqual(Trim.start(-3, end: 10), 0)
        XCTAssertEqual(Trim.start(12, end: 10), 9.9, accuracy: 1e-9)
        XCTAssertEqual(Trim.end(30, start: 2, duration: 20), 20)
        XCTAssertEqual(Trim.end(1, start: 2, duration: 20), 2.1, accuracy: 1e-9)
    }

    func testFormat() {
        XCTAssertEqual(Trim.format(118.24), "1:58.2")
        XCTAssertEqual(Trim.format(118.24, tenths: false), "1:58")
        XCTAssertEqual(Trim.format(5), "0:05.0")
        XCTAssertEqual(Trim.format(.nan), "0:00.0")
        XCTAssertEqual(Trim.format(-4, tenths: false), "0:00")
    }

    func testTimelineIsInsetByTheHandles() {
        let layout = TrimTimelineLayout(width: 228, handleWidth: 14, duration: 20)
        XCTAssertEqual(layout.inner, 200)
        XCTAssertEqual(layout.x(for: 0), 14)
        XCTAssertEqual(layout.x(for: 20), 214)
        XCTAssertEqual(layout.x(for: 5), 64)
        XCTAssertEqual(layout.time(at: 64), 5, accuracy: 1e-9)
        XCTAssertEqual(layout.time(at: 0), 0, "left of the clip is its start")
        XCTAssertEqual(layout.time(at: 500), 20, "right of the clip is its end")
    }

    func testTimelineWithNoDuration() {
        let layout = TrimTimelineLayout(width: 228, handleWidth: 14, duration: 0)
        XCTAssertEqual(layout.x(for: 3), 14)
        XCTAssertEqual(layout.time(at: 100), 0)
    }
}

final class StatusCapsuleTests: XCTestCase {
    func testPauseStopAndMenu() {
        XCTAssertEqual(StatusCapsule.part(atX: 6, canPause: true), .pause)
        XCTAssertEqual(StatusCapsule.part(atX: 26, canPause: true), .pause)
        XCTAssertEqual(StatusCapsule.part(atX: 27, canPause: true), .stop)
        XCTAssertEqual(StatusCapsule.part(atX: 48, canPause: true), .stop)
        XCTAssertEqual(StatusCapsule.part(atX: 49, canPause: true), .menu)
        XCTAssertEqual(StatusCapsule.part(atX: 90, canPause: true), .menu)
    }

    func testWithoutPauseTheFirstControlIsStop() {
        XCTAssertEqual(StatusCapsule.part(atX: 10, canPause: false), .stop)
        XCTAssertEqual(StatusCapsule.part(atX: 30, canPause: false), .menu)
    }

    func testOutsideTheImageOpensTheMenu() {
        XCTAssertEqual(StatusCapsule.part(atX: -1, canPause: true), .menu)
        XCTAssertEqual(StatusCapsule.part(atX: 2, canPause: true), .menu)
    }
}

final class RecordingSummaryTests: XCTestCase {
    func testSummaries() {
        XCTAssertEqual(RecordingSummary.text(.area(width: 1280, height: 720), mic: true, systemAudio: true),
                       "Area 1280 × 720 · Mic + System audio")
        XCTAssertEqual(RecordingSummary.text(.fullScreen, mic: false, systemAudio: true), "Full screen · System audio")
        XCTAssertEqual(RecordingSummary.text(.window, mic: true, systemAudio: false), "Window · Mic")
        XCTAssertEqual(RecordingSummary.text(.app, mic: false, systemAudio: false), "App · No audio")
        XCTAssertEqual(RecordingSummary.text(.areaUnknownSize, mic: false, systemAudio: false), "Area · No audio")
    }

    func testAudioOnlyAlwaysHasSystemAudio() {
        XCTAssertEqual(RecordingSummary.text(.audioOnly, mic: false, systemAudio: false), "Audio only · System audio")
    }

    func testDevicesHaveNoAudioPart() {
        XCTAssertEqual(RecordingSummary.text(.device, mic: true, systemAudio: true), "iPhone/iPad")
    }
}
