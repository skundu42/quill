import XCTest
@testable import Quill

final class AudioChunkAccumulatorTests: XCTestCase {
    // MARK: - AudioFloatChunkAccumulator (Quill 2.0 / TinyASR Float32)

    func testFloatAccumulatorDefaultsTo1600Samples() {
        let accumulator = AudioFloatChunkAccumulator()
        XCTAssertEqual(accumulator.chunkSize, 1_600)
        XCTAssertTrue(accumulator.storage.isEmpty)
    }

    func testFloatAccumulatorEmitsExactChunksAndKeepsRemainder() {
        var accumulator = AudioFloatChunkAccumulator(chunkSize: 4)

        XCTAssertEqual(accumulator.append([0.1, 0.2, 0.3]), [])
        XCTAssertEqual(
            accumulator.append([0.4, 0.5, 0.6, 0.7, 0.8]),
            [[0.1, 0.2, 0.3, 0.4], [0.5, 0.6, 0.7, 0.8]]
        )
        XCTAssertNil(accumulator.flush())
    }

    func testFloatAccumulatorFlushReturnsPartialChunk() {
        var accumulator = AudioFloatChunkAccumulator(chunkSize: 1_600)
        let partial = [Float](repeating: 0.25, count: 600)

        XCTAssertTrue(accumulator.append(partial).isEmpty)
        XCTAssertEqual(accumulator.flush(), partial)
        XCTAssertNil(accumulator.flush())
    }

    func testFloatAccumulatorPointerOverloadEmits1600SampleChunks() {
        var accumulator = AudioFloatChunkAccumulator(chunkSize: 1_600)
        let input = (0..<3_500).map { Float($0) / 3_500.0 }

        let chunks: [[Float]] = input.withUnsafeBufferPointer { buffer in
            accumulator.append(samples: buffer.baseAddress!, count: buffer.count)
        }

        XCTAssertEqual(chunks.count, 2)
        XCTAssertEqual(chunks[0].count, 1_600)
        XCTAssertEqual(chunks[1].count, 1_600)
        XCTAssertEqual(chunks[0].first, input[0])
        XCTAssertEqual(chunks[1].first, input[1_600])

        let remainder = accumulator.flush()
        XCTAssertEqual(remainder?.count, 300)
        XCTAssertEqual(remainder?.first, input[3_200])
        XCTAssertNil(accumulator.flush())
    }

    func testFloatAccumulatorIgnoresEmptyInput() {
        var accumulator = AudioFloatChunkAccumulator(chunkSize: 4)
        XCTAssertTrue(accumulator.append([]).isEmpty)
        let dummy: [Float] = [1.0]
        let chunks = dummy.withUnsafeBufferPointer { buffer in
            accumulator.append(samples: buffer.baseAddress!, count: 0)
        }
        XCTAssertTrue(chunks.isEmpty)
        XCTAssertNil(accumulator.flush())
    }

    // MARK: - Legacy AudioChunkAccumulator (Data)

    func testLegacyAccumulatorEmitsExactChunksAndKeepsRemainder() {
        var accumulator = AudioChunkAccumulator(chunkSize: 4)

        XCTAssertEqual(accumulator.append(Data([1, 2, 3])), [])
        XCTAssertEqual(accumulator.append(Data([4, 5, 6, 7, 8])), [Data([1, 2, 3, 4]), Data([5, 6, 7, 8])])
        XCTAssertNil(accumulator.flush())
    }

    func testLegacyAccumulatorFlushReturnsPartialChunk() {
        var accumulator = AudioChunkAccumulator(chunkSize: 4)
        _ = accumulator.append(Data([1, 2]))
        XCTAssertEqual(accumulator.flush(), Data([1, 2]))
        XCTAssertNil(accumulator.flush())
    }
}
