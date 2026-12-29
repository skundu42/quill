import XCTest
@testable import Quill

final class GzipDecompressorTests: XCTestCase {
    // Real RFC 1952 gzip fixtures generated with Python gzip.compress (mtime=0):
    private static let helloGzipBase64 = "H4sIAAAAAAACA/NIzcnJVwjJzKt0DA5SBADCmcTlDgAAAA=="
    private static let emptyGzipBase64 = "H4sIAAAAAAACAwMAAAAAAAAAAAA="
    private static let concatenatedGzipBase64 = "H4sIAAAAAAACAwtILCrxz0vVBQDt7BaLCAAAAB+LCAAAAAAAAgMLSCwqCSnPVwQALQCg7AgAAAA="
    // 163,200-byte payload (2,400 lines) crossing multiple 64 KiB streaming chunks.
    private static let multiChunkGzipBase64 =
        "H4sIAAAAAAACA+3MuQ3CMAAAwJ4pPAHif0pWgCxgBStYCnaUuMn2LEF5N8B1uayP1zOMtY9jWNqc4jeXISxTSv0nzKmvQ8kt1xJaWlqY4jrW+A67/eF4Ol+ut/t20zkcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XA4HA6Hw+FwOBwOh8PhcDgcDofD4XD88fgBIwXYRYB9AgA="

    private func decodeBase64(_ string: String) throws -> Data {
        try XCTUnwrap(Data(base64Encoded: string))
    }

    func testIsGzipCompressedDetectsMagicBytes() throws {
        let validGzip = try decodeBase64(Self.helloGzipBase64)
        XCTAssertTrue(GzipDecompressor.isGzipCompressed(validGzip))
        XCTAssertTrue(GzipDecompressor.isGzipCompressed(Data([0x1F, 0x8B, 0x08])))
        XCTAssertFalse(GzipDecompressor.isGzipCompressed(Data()))
        XCTAssertFalse(GzipDecompressor.isGzipCompressed(Data([0x1F])))
        XCTAssertFalse(GzipDecompressor.isGzipCompressed(Data("Hello TinyASR!".utf8)))
    }

    func testDecompressSmallPayload() throws {
        let compressed = try decodeBase64(Self.helloGzipBase64)
        let decompressed = try GzipDecompressor.decompress(data: compressed)
        XCTAssertEqual(String(data: decompressed, encoding: .utf8), "Hello TinyASR!")
    }

    func testDecompressEmptyGzipMemberProducesEmptyData() throws {
        let compressed = try decodeBase64(Self.emptyGzipBase64)
        let decompressed = try GzipDecompressor.decompress(data: compressed)
        XCTAssertTrue(decompressed.isEmpty)
    }

    func testDecompressMultiChunkPayloadAcrossStreamingBuffers() throws {
        let compressed = try decodeBase64(Self.multiChunkGzipBase64)
        let expected = String(
            repeating: "TinyASR local streaming speech recognition test payload 0123456789.\n",
            count: 2_400
        )

        let decompressed = try GzipDecompressor.decompress(data: compressed)

        XCTAssertEqual(decompressed.count, expected.utf8.count)
        XCTAssertEqual(decompressed, Data(expected.utf8))
    }

    func testDecompressConcatenatedGzipMembers() throws {
        let compressed = try decodeBase64(Self.concatenatedGzipBase64)
        let decompressed = try GzipDecompressor.decompress(data: compressed)
        XCTAssertEqual(String(data: decompressed, encoding: .utf8), "PartOne-PartTwo!")
    }

    func testDecompressFileStreamsAndReplacesDestinationAtomically() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GzipDecompressorTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let sourceURL = tempDir.appendingPathComponent("payload.bin.gz")
        let destinationURL = tempDir.appendingPathComponent("payload.bin")

        let compressed = try decodeBase64(Self.multiChunkGzipBase64)
        try compressed.write(to: sourceURL)

        XCTAssertTrue(try GzipDecompressor.isGzipCompressedFile(at: sourceURL))

        try GzipDecompressor.decompressFile(at: sourceURL, to: destinationURL)
        let expected = Data(
            String(
                repeating: "TinyASR local streaming speech recognition test payload 0123456789.\n",
                count: 2_400
            ).utf8
        )
        XCTAssertEqual(try Data(contentsOf: destinationURL), expected)
        XCTAssertFalse(try GzipDecompressor.isGzipCompressedFile(at: destinationURL))

        // Overwriting an existing destination file succeeds cleanly.
        let smallCompressed = try decodeBase64(Self.helloGzipBase64)
        try smallCompressed.write(to: sourceURL)
        try GzipDecompressor.decompressFile(at: sourceURL, to: destinationURL)
        XCTAssertEqual(String(data: try Data(contentsOf: destinationURL), encoding: .utf8), "Hello TinyASR!")
    }

    func testDecompressRejectsEmptyInvalidAndCorruptedData() throws {
        XCTAssertThrowsError(try GzipDecompressor.decompress(data: Data())) { error in
            XCTAssertEqual(error as? GzipDecompressorError, .emptyInput)
        }

        XCTAssertThrowsError(try GzipDecompressor.decompress(data: Data("not gzip".utf8))) { error in
            XCTAssertEqual(error as? GzipDecompressorError, .invalidHeader)
        }

        // Valid gzip magic header followed by garbage bytes.
        let corrupt = Data([0x1F, 0x8B, 0x08, 0x00, 0xFF, 0xFF, 0x01, 0x02, 0x03])
        XCTAssertThrowsError(try GzipDecompressor.decompress(data: corrupt)) { error in
            guard case .corruptedData = error as? GzipDecompressorError else {
                return XCTFail("Expected .corruptedData, got \(error)")
            }
        }

        // Truncated valid gzip payload must also throw.
        let full = try decodeBase64(Self.helloGzipBase64)
        let truncated = full.prefix(full.count - 6)
        XCTAssertThrowsError(try GzipDecompressor.decompress(data: Data(truncated))) { error in
            guard case .corruptedData = error as? GzipDecompressorError else {
                return XCTFail("Expected .corruptedData for truncated stream, got \(error)")
            }
        }
    }

    func testDecompressFileThrowsOnEmptyOrCorruptFileWithoutLeavingDestination() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("GzipDecompressorTests-err-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let emptySource = tempDir.appendingPathComponent("empty.gz")
        let destination = tempDir.appendingPathComponent("output.bin")
        try Data().write(to: emptySource)

        XCTAssertThrowsError(try GzipDecompressor.decompressFile(at: emptySource, to: destination)) { error in
            XCTAssertEqual(error as? GzipDecompressorError, .emptyInput)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))

        let plainSource = tempDir.appendingPathComponent("plain.txt")
        try Data("plain text".utf8).write(to: plainSource)
        XCTAssertThrowsError(try GzipDecompressor.decompressFile(at: plainSource, to: destination)) { error in
            XCTAssertEqual(error as? GzipDecompressorError, .invalidHeader)
        }
        XCTAssertFalse(FileManager.default.fileExists(atPath: destination.path))
    }
}
