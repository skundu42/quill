import XCTest
@testable import Quill

final class FnKeyGestureDetectorTests: XCTestCase {
    func testHybridHoldToTalkStartsOnDownAndStopsAfterHoldThreshold() {
        var detector = FnKeyGestureDetector(holdThreshold: 0.22, doubleTapWindow: 0.35)

        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 10.0), .startPushToTalk)
        XCTAssertTrue(detector.isFnPressed)
        XCTAssertFalse(detector.isHandsFreeLocked)

        // Release after >= 0.22s commits push-to-talk dictation.
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 10.25), .stopDictation)
        XCTAssertFalse(detector.isFnPressed)
        XCTAssertFalse(detector.isHandsFreeLocked)
    }

    func testHybridQuickDoubleTapLocksHandsFreeAndSingleTapStops() {
        var detector = FnKeyGestureDetector(holdThreshold: 0.22, doubleTapWindow: 0.35)

        // First quick tap (< 0.22s): starts optimistically, then cancels on quick release.
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.00), .startPushToTalk)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 1.10), .cancelDictation)

        // Second tap within 0.35s window locks hands-free mode.
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.30), .lockHandsFree)
        XCTAssertTrue(detector.isHandsFreeLocked)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 1.38), .none)
        XCTAssertTrue(detector.isHandsFreeLocked)

        // Subsequent single tap stops hands-free dictation on release.
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 5.00), .none)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 5.08), .stopDictation)
        XCTAssertFalse(detector.isHandsFreeLocked)
    }

    func testHybridSlowSecondTapDoesNotLockHandsFree() {
        var detector = FnKeyGestureDetector(holdThreshold: 0.22, doubleTapWindow: 0.35)

        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.00), .startPushToTalk)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 1.08), .cancelDictation)

        // Tap after > 0.35s starts a fresh push-to-talk attempt instead of hands-free lock.
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.50), .startPushToTalk)
        XCTAssertFalse(detector.isHandsFreeLocked)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 1.80), .stopDictation)
    }

    func testInterveningOtherKeyPressCancelsFnComboCleanly() {
        var detector = FnKeyGestureDetector()

        // User presses fn + F1 (brightness/volume/function key combo)
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 2.00), .startPushToTalk)
        XCTAssertEqual(detector.handleOtherKeyDown(), .cancelDictation)
        // Additional key while still holding fn does nothing
        XCTAssertEqual(detector.handleOtherKeyDown(), .none)
        // Releasing fn after combo emits .none and does not trigger stop or double-tap
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 2.50), .none)

        // Other key when fn is not pressed does nothing
        XCTAssertEqual(detector.handleOtherKeyDown(), .none)
    }

    func testPushToTalkModeAlwaysStartsOnPressAndStopsOnRelease() {
        var detector = FnKeyGestureDetector()

        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .pushToTalk, now: 1.00), .startPushToTalk)
        // Even a very short release stops dictation rather than cancelling for double-tap.
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .pushToTalk, now: 1.05), .stopDictation)
        XCTAssertFalse(detector.isHandsFreeLocked)
    }

    func testToggleModeLocksOnFirstTapAndStopsOnSecondTap() {
        var detector = FnKeyGestureDetector()

        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .toggle, now: 1.00), .none)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .toggle, now: 1.10), .lockHandsFree)
        XCTAssertTrue(detector.isHandsFreeLocked)

        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .toggle, now: 3.00), .none)
        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .toggle, now: 3.10), .stopDictation)
        XCTAssertFalse(detector.isHandsFreeLocked)
    }

    func testDuplicateFlagsEventsAreIgnoredAndResetClearsState() {
        var detector = FnKeyGestureDetector()

        XCTAssertEqual(detector.handleFnChanged(isPressed: false, mode: .hybrid, now: 1.0), .none)
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.1), .startPushToTalk)
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.2), .none)

        detector.reset()
        XCTAssertFalse(detector.isFnPressed)
        XCTAssertFalse(detector.isHandsFreeLocked)
        XCTAssertEqual(detector.handleFnChanged(isPressed: true, mode: .hybrid, now: 1.3), .startPushToTalk)
    }
}
