import XCTest
@testable import Quill

final class AudioLevelMeterTests: XCTestCase {
    // MARK: - Float32 Overload (TinyASR / Quill 2.0)

    func testFloatSilenceProducesZeroLevel() {
        let samples = Array(repeating: Float.zero, count: 512)
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertEqual(level, 0, accuracy: 0.001)
    }

    func testFloatFullScaleAudioIsClampedToOne() {
        let samples = Array(repeating: Float(1.0), count: 512)
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertEqual(level, 1, accuracy: 0.001)
    }

    func testFloatTypicalVoiceLevelFallsInsideDisplayRange() {
        let samples = Array(repeating: Float(0.05), count: 512)
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertGreaterThan(level, 0.2)
        XCTAssertLessThan(level, 0.8)
    }

    func testFloatEmptyInputReturnsZero() {
        let samples: [Float] = [0.5]
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: 0)
        }

        XCTAssertEqual(level, 0)
    }

    func testFloatNonFiniteSamplesAreHandledSafely() {
        let samples: [Float] = [.nan, .infinity, -.infinity, 0.0]
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertEqual(level, 0, accuracy: 0.001)
    }

    // MARK: - Int16 Overload

    func testInt16SilenceProducesZeroLevel() {
        let samples = Array(repeating: Int16.zero, count: 512)
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertEqual(level, 0, accuracy: 0.001)
    }

    func testInt16FullScaleAudioIsClampedToOne() {
        let samples = Array(repeating: Int16.max, count: 512)
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertEqual(level, 1, accuracy: 0.001)
    }

    func testInt16TypicalVoiceLevelFallsInsideDisplayRange() {
        let samples = Array(repeating: Int16(1_200), count: 512)
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertGreaterThan(level, 0.2)
        XCTAssertLessThan(level, 0.8)
    }

    func testInt16EmptyInputReturnsZero() {
        let samples: [Int16] = [1_200]
        let level = samples.withUnsafeBufferPointer { buffer in
            AudioLevelMeter.normalizedLevel(samples: buffer.baseAddress!, count: 0)
        }

        XCTAssertEqual(level, 0)
    }

    // MARK: - AudioLevelUpdateLimiter

    func testLevelUpdateLimiterCapsDeliveryRate() {
        var limiter = AudioLevelUpdateLimiter(minimumInterval: .milliseconds(33))
        let start = ContinuousClock.now

        XCTAssertTrue(limiter.shouldDeliver(at: start))
        XCTAssertFalse(limiter.shouldDeliver(at: start.advanced(by: .milliseconds(20))))
        XCTAssertTrue(limiter.shouldDeliver(at: start.advanced(by: .milliseconds(34))))
    }

    func testLevelUpdateLimiterCanBeReset() {
        var limiter = AudioLevelUpdateLimiter(minimumInterval: .seconds(1))
        let start = ContinuousClock.now

        XCTAssertTrue(limiter.shouldDeliver(at: start))
        XCTAssertFalse(limiter.shouldDeliver(at: start))

        limiter.reset()

        XCTAssertTrue(limiter.shouldDeliver(at: start))
    }
}
