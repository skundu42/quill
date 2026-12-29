import Foundation
import zlib

enum GzipDecompressorError: LocalizedError, Equatable {
    case emptyInput
    case invalidHeader
    case initializationFailed(Int32)
    case corruptedData(Int32)
    case ioFailed(String)

    var errorDescription: String? {
        switch self {
        case .emptyInput:
            "The compressed archive is empty."
        case .invalidHeader:
            "The file is not a valid gzip archive."
        case .initializationFailed(let code):
            "Unable to initialize gzip decompression (zlib error \(code))."
        case .corruptedData(let code):
            "The downloaded model file is corrupted (zlib error \(code))."
        case .ioFailed(let message):
            "Unable to read or write decompressed model file: \(message)"
        }
    }
}

enum GzipDecompressor {
    private static let chunkSize = 64 * 1_024
    private static let gzipMagicByte0: UInt8 = 0x1F
    private static let gzipMagicByte1: UInt8 = 0x8B

    static func isGzipCompressed(_ data: Data) -> Bool {
        guard data.count >= 2 else { return false }
        let firstIndex = data.startIndex
        let secondIndex = data.index(after: firstIndex)
        return data[firstIndex] == gzipMagicByte0 && data[secondIndex] == gzipMagicByte1
    }

    static func isGzipCompressedFile(at url: URL) throws -> Bool {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let prefix = try handle.read(upToCount: 2) else { return false }
        return isGzipCompressed(prefix)
    }

    static func decompress(data: Data) throws -> Data {
        guard !data.isEmpty else {
            throw GzipDecompressorError.emptyInput
        }
        guard isGzipCompressed(data) else {
            throw GzipDecompressorError.invalidHeader
        }

        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            16 + MAX_WBITS,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else {
            throw GzipDecompressorError.initializationFailed(initStatus)
        }
        defer { inflateEnd(&stream) }

        var output = Data(capacity: max(data.count * 2, chunkSize))
        var scratch = [UInt8](repeating: 0, count: chunkSize)

        try data.withUnsafeBytes { rawInputBuffer in
            guard let baseAddress = rawInputBuffer.bindMemory(to: Bytef.self).baseAddress else {
                throw GzipDecompressorError.emptyInput
            }

            var inputOffset = 0
            let totalInput = rawInputBuffer.count
            var reachedStreamEnd = false

            while inputOffset < totalInput || !reachedStreamEnd {
                let remaining = totalInput - inputOffset
                let feedCount = min(remaining, Int(uInt.max))

                stream.next_in = UnsafeMutablePointer(mutating: baseAddress.advanced(by: inputOffset))
                stream.avail_in = uInt(feedCount)

                let beforeIn = stream.avail_in
                var status: Int32 = Z_OK

                repeat {
                    let produced: Int = try scratch.withUnsafeMutableBufferPointer { outBuffer in
                        stream.next_out = outBuffer.baseAddress
                        stream.avail_out = uInt(chunkSize)

                        status = inflate(&stream, Z_NO_FLUSH)
                        if status != Z_OK && status != Z_STREAM_END && status != Z_BUF_ERROR {
                            throw GzipDecompressorError.corruptedData(status)
                        }
                        return chunkSize - Int(stream.avail_out)
                    }

                    if produced > 0 {
                        output.append(contentsOf: scratch[0..<produced])
                    }

                    if status == Z_STREAM_END {
                        reachedStreamEnd = true
                        if stream.avail_in > 0 {
                            // Handle concatenated gzip members if present.
                            let resetStatus = inflateReset(&stream)
                            guard resetStatus == Z_OK else {
                                throw GzipDecompressorError.corruptedData(resetStatus)
                            }
                            reachedStreamEnd = false
                        }
                    }
                } while stream.avail_out == 0 && status != Z_STREAM_END

                let consumed = Int(beforeIn - stream.avail_in)
                inputOffset += consumed

                if status == Z_STREAM_END && inputOffset >= totalInput {
                    break
                }
                if consumed == 0 && status == Z_BUF_ERROR && inputOffset >= totalInput {
                    throw GzipDecompressorError.corruptedData(Z_BUF_ERROR)
                }
            }

            if !reachedStreamEnd {
                throw GzipDecompressorError.corruptedData(Z_DATA_ERROR)
            }
        }

        return output
    }

    static func decompressFile(at sourceURL: URL, to destinationURL: URL) throws {
        let fileManager = FileManager.default
        let destinationDir = destinationURL.deletingLastPathComponent()
        try fileManager.createDirectory(at: destinationDir, withIntermediateDirectories: true)

        let inputHandle: FileHandle
        do {
            inputHandle = try FileHandle(forReadingFrom: sourceURL)
        } catch {
            throw GzipDecompressorError.ioFailed(error.localizedDescription)
        }
        defer { try? inputHandle.close() }

        let tempURL = destinationDir.appendingPathComponent(
            ".\(destinationURL.lastPathComponent).\(UUID().uuidString).tmp"
        )
        guard fileManager.createFile(atPath: tempURL.path, contents: nil) else {
            throw GzipDecompressorError.ioFailed("Could not create temporary file at \(tempURL.path).")
        }

        var succeeded = false
        defer {
            if !succeeded {
                try? fileManager.removeItem(at: tempURL)
            }
        }

        let outputHandle: FileHandle
        do {
            outputHandle = try FileHandle(forWritingTo: tempURL)
        } catch {
            throw GzipDecompressorError.ioFailed(error.localizedDescription)
        }

        var stream = z_stream()
        let initStatus = inflateInit2_(
            &stream,
            16 + MAX_WBITS,
            ZLIB_VERSION,
            Int32(MemoryLayout<z_stream>.size)
        )
        guard initStatus == Z_OK else {
            try? outputHandle.close()
            throw GzipDecompressorError.initializationFailed(initStatus)
        }
        defer { inflateEnd(&stream) }

        var outBuffer = [UInt8](repeating: 0, count: chunkSize)
        var sawAnyBytes = false
        var verifiedHeader = false
        var reachedStreamEnd = false

        do {
            while let inputChunk = try inputHandle.read(upToCount: chunkSize), !inputChunk.isEmpty {
                if !verifiedHeader {
                    guard isGzipCompressed(inputChunk) else {
                        throw GzipDecompressorError.invalidHeader
                    }
                    verifiedHeader = true
                }
                sawAnyBytes = true

                try inputChunk.withUnsafeBytes { rawInput in
                    guard let base = rawInput.bindMemory(to: Bytef.self).baseAddress else { return }
                    stream.next_in = UnsafeMutablePointer(mutating: base)
                    stream.avail_in = uInt(rawInput.count)

                    while stream.avail_in > 0 {
                        var status: Int32 = Z_OK
                        let produced: Int = try outBuffer.withUnsafeMutableBufferPointer { outPtr in
                            stream.next_out = outPtr.baseAddress
                            stream.avail_out = uInt(chunkSize)

                            status = inflate(&stream, Z_NO_FLUSH)
                            if status != Z_OK && status != Z_STREAM_END && status != Z_BUF_ERROR {
                                throw GzipDecompressorError.corruptedData(status)
                            }
                            return chunkSize - Int(stream.avail_out)
                        }

                        if produced > 0 {
                            try outputHandle.write(contentsOf: outBuffer[0..<produced])
                        }

                        if status == Z_STREAM_END {
                            reachedStreamEnd = true
                            if stream.avail_in > 0 {
                                let resetStatus = inflateReset(&stream)
                                guard resetStatus == Z_OK else {
                                    throw GzipDecompressorError.corruptedData(resetStatus)
                                }
                                reachedStreamEnd = false
                            } else {
                                break
                            }
                        } else if status == Z_BUF_ERROR && produced == 0 {
                            break
                        }
                    }
                }
            }

            guard sawAnyBytes else {
                throw GzipDecompressorError.emptyInput
            }
            guard reachedStreamEnd else {
                throw GzipDecompressorError.corruptedData(Z_DATA_ERROR)
            }

            try outputHandle.synchronize()
            try outputHandle.close()

            if fileManager.fileExists(atPath: destinationURL.path) {
                _ = try fileManager.replaceItemAt(destinationURL, withItemAt: tempURL)
            } else {
                try fileManager.moveItem(at: tempURL, to: destinationURL)
            }
            succeeded = true
        } catch let gzipError as GzipDecompressorError {
            try? outputHandle.close()
            throw gzipError
        } catch {
            try? outputHandle.close()
            throw GzipDecompressorError.ioFailed(error.localizedDescription)
        }
    }
}
