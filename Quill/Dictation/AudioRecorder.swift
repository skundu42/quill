import AudioToolbox
import AVFoundation
import CoreAudio
import Foundation

struct AudioChunkAccumulator: Sendable {
    private(set) var storage = Data()
    let chunkSize: Int

    init(chunkSize: Int = 3_200) {
        precondition(chunkSize > 0)
        self.chunkSize = chunkSize
    }

    mutating func append(_ data: Data) -> [Data] {
        storage.append(data)
        var chunks: [Data] = []
        while storage.count >= chunkSize {
            chunks.append(storage.prefix(chunkSize))
            storage.removeFirst(chunkSize)
        }
        return chunks
    }

    mutating func flush() -> Data? {
        guard !storage.isEmpty else { return nil }
        let remainder = storage
        storage.removeAll(keepingCapacity: true)
        return remainder
    }
}

struct AudioFloatChunkAccumulator: Sendable {
    private(set) var storage: [Float] = []
    let chunkSize: Int

    /// Defaults to 1,600 samples (100 ms at 16 kHz mono Float32) for low-latency TinyASR streaming.
    init(chunkSize: Int = 1_600) {
        precondition(chunkSize > 0)
        self.chunkSize = chunkSize
    }

    mutating func append(_ samples: [Float]) -> [[Float]] {
        guard !samples.isEmpty else { return [] }
        storage.append(contentsOf: samples)
        return drainCompleteChunks()
    }

    mutating func append(samples: UnsafePointer<Float>, count: Int) -> [[Float]] {
        guard count > 0 else { return [] }
        let buffer = UnsafeBufferPointer(start: samples, count: count)
        storage.append(contentsOf: buffer)
        return drainCompleteChunks()
    }

    mutating func flush() -> [Float]? {
        guard !storage.isEmpty else { return nil }
        let remainder = storage
        storage.removeAll(keepingCapacity: true)
        return remainder
    }

    private mutating func drainCompleteChunks() -> [[Float]] {
        var chunks: [[Float]] = []
        while storage.count >= chunkSize {
            chunks.append(Array(storage.prefix(chunkSize)))
            storage.removeFirst(chunkSize)
        }
        return chunks
    }
}

enum AudioRecorderError: LocalizedError, Equatable {
    case unavailableInput
    case unsupportedFormat
    case conversionFailed
    case deviceConfigurationFailed
    case inputConfigurationChanged

    var errorDescription: String? {
        switch self {
        case .unavailableInput: "No microphone input is available."
        case .unsupportedFormat: "The microphone audio format is not supported."
        case .conversionFailed: "Quill could not convert microphone audio."
        case .deviceConfigurationFailed: "Quill could not use the selected microphone."
        case .inputConfigurationChanged: "The microphone changed or disconnected. Try dictating again."
        }
    }
}

enum AudioLevelMeter {
    static func normalizedLevel(samples: UnsafePointer<Float>, count: Int) -> Double {
        guard count > 0 else { return 0 }

        let sampleStride = max(1, count / 256)
        var sumOfSquares = 0.0
        var sampledCount = 0
        for index in stride(from: 0, to: count, by: sampleStride) {
            let sample = Double(samples[index])
            let clamped = sample.isFinite ? min(max(sample, -1.0), 1.0) : 0.0
            sumOfSquares += clamped * clamped
            sampledCount += 1
        }

        let rms = sqrt(sumOfSquares / Double(max(sampledCount, 1)))
        let decibels = 20 * log10(max(rms, 0.0001))
        return min(max((decibels + 50) / 42, 0), 1)
    }

    static func normalizedLevel(samples: UnsafePointer<Int16>, count: Int) -> Double {
        guard count > 0 else { return 0 }

        let sampleStride = max(1, count / 256)
        var sumOfSquares = 0.0
        var sampledCount = 0
        for index in stride(from: 0, to: count, by: sampleStride) {
            let normalizedSample = Double(samples[index]) / Double(Int16.max)
            sumOfSquares += normalizedSample * normalizedSample
            sampledCount += 1
        }

        let rms = sqrt(sumOfSquares / Double(max(sampledCount, 1)))
        let decibels = 20 * log10(max(rms, 0.0001))
        return min(max((decibels + 50) / 42, 0), 1)
    }
}

struct AudioLevelUpdateLimiter {
    let minimumInterval: Duration
    private var lastDelivery: ContinuousClock.Instant?

    init(minimumInterval: Duration = .milliseconds(33)) {
        self.minimumInterval = minimumInterval
    }

    mutating func shouldDeliver(at instant: ContinuousClock.Instant = .now) -> Bool {
        guard let lastDelivery else {
            self.lastDelivery = instant
            return true
        }
        guard lastDelivery.duration(to: instant) >= minimumInterval else { return false }
        self.lastDelivery = instant
        return true
    }

    mutating func reset() {
        lastDelivery = nil
    }
}

protocol AudioRecording: AnyObject, Sendable {
    @discardableResult
    func prewarm(microphone: MicrophonePreference?) throws -> AudioInputResolution
    @discardableResult
    func start(
        microphone: MicrophonePreference?,
        onChunk: @escaping AudioRecorder.ChunkHandler,
        onLevel: @escaping AudioRecorder.LevelHandler,
        onError: @escaping AudioRecorder.ErrorHandler
    ) throws -> AudioInputResolution
    func stop()
}

final class AudioRecorder: AudioRecording, @unchecked Sendable {
    typealias ChunkHandler = @Sendable ([Float]) -> Void
    typealias LevelHandler = @Sendable (Double) -> Void
    typealias ErrorHandler = @Sendable (AudioRecorderError) -> Void

    static let targetSampleRate: Double = 16_000
    static let defaultChunkSampleCount: Int = 1_600 // 100 ms at 16 kHz

    private let engine: AVAudioEngine
    private let deviceProvider: any AudioInputDeviceProviding
    private var converter: AVAudioConverter?
    private var accumulator = AudioFloatChunkAccumulator(chunkSize: defaultChunkSampleCount)
    private var chunkHandler: ChunkHandler?
    private var levelHandler: LevelHandler?
    private var errorHandler: ErrorHandler?
    private var configurationObserver: NSObjectProtocol?
    private var activeSelection: ActiveAudioInputSelection?
    private var activeSessionToken: UInt64 = 0
    private var smoothedLevel = 0.0
    private var levelUpdateLimiter = AudioLevelUpdateLimiter()
    private let lock = NSLock()
    private let lifecycleLock = NSLock()
    private let deliveryQueue = DispatchQueue(label: "com.quill.voice.audio-delivery", qos: .userInitiated)
    private var running = false

    private struct PreparedInput {
        let resolution: AudioInputResolution
        let selection: ActiveAudioInputSelection
        let inputNode: AVAudioInputNode
        let inputFormat: AVAudioFormat
        let targetFormat: AVAudioFormat
        let converter: AVAudioConverter
    }

    init(
        deviceProvider: any AudioInputDeviceProviding = CoreAudioInputDeviceProvider(),
        engine: AVAudioEngine = AVAudioEngine()
    ) {
        self.deviceProvider = deviceProvider
        self.engine = engine
    }

    var isRunning: Bool {
        lock.withLock { running }
    }

    @discardableResult
    func prewarm(microphone: MicrophonePreference?) throws -> AudioInputResolution {
        try lifecycleLock.withLock {
            if isRunning {
                return try resolveInput(microphone: microphone).0
            }
            let prepared = try prepareInput(microphone: microphone)
            engine.prepare()
            return prepared.resolution
        }
    }

    @discardableResult
    func start(
        microphone: MicrophonePreference?,
        onChunk: @escaping ChunkHandler,
        onLevel: @escaping LevelHandler,
        onError: @escaping ErrorHandler
    ) throws -> AudioInputResolution {
        try lifecycleLock.withLock {
            try startLocked(
                microphone: microphone,
                onChunk: onChunk,
                onLevel: onLevel,
                onError: onError
            )
        }
    }

    private func startLocked(
        microphone: MicrophonePreference?,
        onChunk: @escaping ChunkHandler,
        onLevel: @escaping LevelHandler,
        onError: @escaping ErrorHandler
    ) throws -> AudioInputResolution {
        if isRunning {
            return try resolveInput(microphone: microphone).0
        }

        let prepared = try prepareInput(microphone: microphone)

        let sessionToken = lock.withLock { () -> UInt64 in
            activeSessionToken &+= 1
            converter = prepared.converter
            chunkHandler = onChunk
            levelHandler = onLevel
            errorHandler = onError
            activeSelection = prepared.selection
            smoothedLevel = 0
            levelUpdateLimiter.reset()
            accumulator = AudioFloatChunkAccumulator(chunkSize: Self.defaultChunkSampleCount)
            running = true
            return activeSessionToken
        }

        prepared.inputNode.installTap(onBus: 0, bufferSize: 1_024, format: prepared.inputFormat) { [weak self] buffer, _ in
            self?.convertAndChunk(buffer, targetFormat: prepared.targetFormat)
        }

        engine.prepare()
        do {
            try engine.start()
        } catch {
            prepared.inputNode.removeTap(onBus: 0)
            lock.withLock {
                running = false
                self.converter = nil
                chunkHandler = nil
                levelHandler = nil
                errorHandler = nil
                activeSelection = nil
            }
            throw error
        }

        configurationObserver = NotificationCenter.default.addObserver(
            forName: .AVAudioEngineConfigurationChange,
            object: engine,
            queue: .main
        ) { [weak self] _ in
            self?.handleInputConfigurationChange(forToken: sessionToken)
        }
        // A bound audio unit does not follow later system-default changes, so
        // observe those directly as well as engine format/configuration changes.
        deviceProvider.startObserving { [weak self] in
            DispatchQueue.main.async {
                self?.handleInputConfigurationChange(forToken: sessionToken)
            }
        }
        return prepared.resolution
    }

    func stop() {
        lifecycleLock.withLock {
            stopLocked()
        }
    }

    private func stopLocked() {
        guard isRunning else { return }
        deviceProvider.stopObserving()
        if let configurationObserver {
            NotificationCenter.default.removeObserver(configurationObserver)
            self.configurationObserver = nil
        }
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        let delivery = lock.withLock { () -> ([Float]?, ChunkHandler?) in
            running = false
            activeSessionToken &+= 1
            let remainder = accumulator.flush()
            let handler = chunkHandler
            converter = nil
            chunkHandler = nil
            levelHandler = nil
            errorHandler = nil
            activeSelection = nil
            smoothedLevel = 0
            levelUpdateLimiter.reset()
            return (remainder, handler)
        }
        deliveryQueue.sync {
            if let remainder = delivery.0, !remainder.isEmpty {
                delivery.1?(remainder)
            }
        }
    }

    private func resolveInput(
        microphone: MicrophonePreference?
    ) throws -> (AudioInputResolution, ActiveAudioInputSelection) {
        let devices = try deviceProvider.inputDevices()
        let defaultID = try deviceProvider.defaultInputDeviceID()
        guard let resolution = AudioInputResolution.resolve(
            preference: microphone,
            devices: devices,
            defaultDeviceID: defaultID
        ) else { throw AudioRecorderError.unavailableInput }
        return (
            resolution,
            ActiveAudioInputSelection(preference: microphone, resolution: resolution)
        )
    }

    private func prepareInput(microphone: MicrophonePreference?) throws -> PreparedInput {
        let (resolution, selection) = try resolveInput(microphone: microphone)
        let inputNode = engine.inputNode
        guard let audioUnit = inputNode.audioUnit else {
            throw AudioRecorderError.unavailableInput
        }
        // The audio unit retains its device across stops, including when returning
        // from an explicit microphone to the system default or a fallback.
        var deviceID = AudioDeviceID(selection.device.deviceID)
        let deviceStatus = AudioUnitSetProperty(
            audioUnit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            0,
            &deviceID,
            UInt32(MemoryLayout<AudioDeviceID>.size)
        )
        guard deviceStatus == noErr else {
            QuillLogger.audio.error("Unable to select audio input device: \(deviceStatus)")
            throw AudioRecorderError.deviceConfigurationFailed
        }

        let inputFormat = inputNode.outputFormat(forBus: 0)
        guard inputFormat.channelCount > 0, inputFormat.sampleRate > 0 else {
            throw AudioRecorderError.unavailableInput
        }
        let converter = try Self.makeConverter(from: inputFormat)
        return PreparedInput(
            resolution: resolution,
            selection: selection,
            inputNode: inputNode,
            inputFormat: inputFormat,
            targetFormat: converter.outputFormat,
            converter: converter
        )
    }

    static func makeConverter(from inputFormat: AVAudioFormat) throws -> AVAudioConverter {
        guard let targetFormat = AVAudioFormat(
            commonFormat: .pcmFormatFloat32,
            sampleRate: targetSampleRate,
            channels: 1,
            interleaved: false
        ), let converter = AVAudioConverter(from: inputFormat, to: targetFormat) else {
            throw AudioRecorderError.unsupportedFormat
        }
        converter.downmix = true
        return converter
    }

    private func handleInputConfigurationChange(forToken token: UInt64) {
        let errorHandlerToInvoke: ErrorHandler? = lifecycleLock.withLock {
            let isMatchingActiveSession = lock.withLock {
                running && activeSessionToken == token
            }
            guard isMatchingActiveSession else { return nil }

            if inputRouteIsUnchanged(), engine.isRunning {
                QuillLogger.audio.debug("Ignoring audio configuration notification; input route is unchanged")
                return nil
            }

            let handler = lock.withLock { errorHandler }
            stopLocked()
            return handler
        }

        errorHandlerToInvoke?(.inputConfigurationChanged)
    }

    private func inputRouteIsUnchanged() -> Bool {
        guard let selection = lock.withLock({ activeSelection }) else { return false }
        do {
            let devices = try deviceProvider.inputDevices()
            let defaultID = try deviceProvider.defaultInputDeviceID()
            return selection.matchesCurrentRoute(
                devices: devices,
                defaultDeviceID: defaultID,
                audioUnitDeviceID: currentAudioUnitDeviceID()
            )
        } catch {
            QuillLogger.audio.error("Unable to verify audio input after configuration change: \(error.localizedDescription)")
            return false
        }
    }

    private func currentAudioUnitDeviceID() -> AudioDeviceID? {
        guard let audioUnit = engine.inputNode.audioUnit else { return nil }
        var deviceID = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        let status = AudioUnitGetProperty(
            audioUnit,
            kAudioOutputUnitProperty_CurrentDevice,
            kAudioUnitScope_Global,
            0,
            &deviceID,
            &size
        )
        guard status == noErr else {
            QuillLogger.audio.error("Unable to read current audio input device: \(status)")
            return nil
        }
        return deviceID
    }

    private func convertAndChunk(_ inputBuffer: AVAudioPCMBuffer, targetFormat: AVAudioFormat) {
        lock.withLock {
            guard running, let converter, let chunkHandler, let levelHandler else { return }

            let ratio = targetFormat.sampleRate / inputBuffer.format.sampleRate
            let capacity = AVAudioFrameCount(ceil(Double(inputBuffer.frameLength) * ratio)) + 1
            guard let outputBuffer = AVAudioPCMBuffer(pcmFormat: targetFormat, frameCapacity: capacity) else { return }

            var suppliedInput = false
            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) { _, outputStatus in
                if suppliedInput {
                    outputStatus.pointee = .noDataNow
                    return nil
                }
                suppliedInput = true
                outputStatus.pointee = .haveData
                return inputBuffer
            }

            guard status != .error,
                  conversionError == nil,
                  outputBuffer.frameLength > 0,
                  let samples = outputBuffer.floatChannelData?.pointee else {
                QuillLogger.audio.error("Audio conversion failed")
                return
            }

            let frameCount = Int(outputBuffer.frameLength)
            let rawLevel = AudioLevelMeter.normalizedLevel(
                samples: samples,
                count: frameCount
            )
            let smoothing = rawLevel > smoothedLevel ? 0.62 : 0.16
            smoothedLevel += (rawLevel - smoothedLevel) * smoothing

            let chunks = accumulator.append(samples: samples, count: frameCount)
            let level = levelUpdateLimiter.shouldDeliver() ? smoothedLevel : nil
            guard level != nil || !chunks.isEmpty else { return }
            deliveryQueue.async {
                if let level { levelHandler(level) }
                for chunk in chunks {
                    chunkHandler(chunk)
                }
            }
        }
    }
}
