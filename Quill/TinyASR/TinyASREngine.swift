import CTinyASR
import Darwin
import Dispatch
import Foundation

enum TinyASRError: LocalizedError, Equatable {
    case modelNotInstalled
    case languagePackNotInstalled(String)
    case detectedUninstalledLanguage(language: String, packName: String)
    case modelLoadFailed(String)
    case sessionCreationFailed(String)
    case recordingTooLong
    case cancelled

    var errorDescription: String? {
        switch self {
        case .modelNotInstalled:
            "TinyASR speech models are not installed yet. Download a language pack in Quill Settings."
        case .languagePackNotInstalled(let language):
            "The TinyASR language pack for '\(language)' is not installed."
        case .detectedUninstalledLanguage(let language, let packName):
            "Heard \(language), but the \(packName) pack isn't installed. Download it in Quill → Languages."
        case .modelLoadFailed(let reason):
            "Unable to load TinyASR model: \(reason)"
        case .sessionCreationFailed(let reason):
            "Unable to start TinyASR transcription session: \(reason)"
        case .recordingTooLong:
            "Recording exceeded the maximum supported duration."
        case .cancelled:
            "Transcription was cancelled."
        }
    }
}

enum TinyASRStreamEvent: Equatable, Sendable {
    case partial(committed: String, open: String, tail: String, detectedLanguage: String? = nil)
    case committed(String, detectedLanguage: String? = nil)
    case final(text: String, detectedLanguage: String)
}

struct TinyASRSessionConfig: Equatable, Sendable {
    var preferredLanguageCode: String
    var contextTitle: String
    var contextDescription: String
    var contextCaption: String
    var enableParagraphs: Bool
    var beamWidth: UInt32

    init(
        preferredLanguageCode: String = "",
        contextTitle: String = "",
        contextDescription: String = "",
        contextCaption: String = "",
        enableParagraphs: Bool = true,
        beamWidth: UInt32 = 4
    ) {
        self.preferredLanguageCode = preferredLanguageCode
        self.contextTitle = contextTitle
        self.contextDescription = contextDescription
        self.contextCaption = contextCaption
        self.enableParagraphs = enableParagraphs
        self.beamWidth = beamWidth
    }
}

protocol TinyASRSessionHandle: AnyObject, Sendable {
    func pushAudio(_ samples: [Float]) async -> TinyASRStreamEvent?
    func finish() async throws -> (text: String, languageCode: String)
    func cancel() async
}

protocol TinyASRTranscribing: AnyObject, Sendable {
    func startSession(config: TinyASRSessionConfig) async throws -> any TinyASRSessionHandle
    func preloadDefaultModel() async
    func unloadModels() async
}

private let tinyasrGCDParallelFor: tinyasr_parallel_for = { _, count, task, ctx in
    guard let task else { return }
    if count <= 1 {
        for index in 0..<count {
            task(ctx, index)
        }
        return
    }
    DispatchQueue.concurrentPerform(iterations: count) { index in
        task(ctx, index)
    }
}

private let tinylidGCDParallelFor: tinylid_parallel_for = { _, count, task, ctx in
    guard let task else { return }
    if count <= 1 {
        for index in 0..<count {
            task(ctx, index)
        }
        return
    }
    DispatchQueue.concurrentPerform(iterations: count) { index in
        task(ctx, index)
    }
}

/// Reference-counted owner for `tinyasr_models*` so active sessions keep their model alive
/// even if the LRU cache evicts it or `unloadModels()` is called mid-recording.
private final class LoadedASRModelBox: @unchecked Sendable {
    let packID: String
    let pointer: OpaquePointer
    private let inferenceQueue: DispatchQueue

    init(packID: String, pointer: OpaquePointer, inferenceQueue: DispatchQueue) {
        self.packID = packID
        self.pointer = pointer
        self.inferenceQueue = inferenceQueue
    }

    deinit {
        let ptr = pointer
        inferenceQueue.async {
            tinyasr_free(ptr)
        }
    }
}

private final class LoadedLIDModelBox: @unchecked Sendable {
    let pointer: OpaquePointer
    let languages: [String]
    let hasVAD: Bool
    private let inferenceQueue: DispatchQueue

    init(pointer: OpaquePointer, languages: [String], hasVAD: Bool, inferenceQueue: DispatchQueue) {
        self.pointer = pointer
        self.languages = languages
        self.hasVAD = hasVAD
        self.inferenceQueue = inferenceQueue
    }

    deinit {
        let ptr = pointer
        inferenceQueue.async {
            tinylid_free(ptr)
        }
    }
}

private struct InstalledAssetsSnapshot: Sendable {
    let installedPackIDs: Set<String>
    let packURLs: [String: URL]
    let vadURL: URL
    let lidURL: URL
    let paraURL: URL
    let hasVAD: Bool
    let hasLID: Bool
    let hasPara: Bool
}

final class TinyASREngine: TinyASRTranscribing, @unchecked Sendable {
    static let shared = TinyASREngine()

    private static let maxCachedPacks = 2
    private static let sampleRate = 16_000
    private static let maxSessionSamples = 16_000 * 60 * 30 // 30 minutes

    private let customModelManager: TinyASRModelManager?
    private let inferenceQueue = DispatchQueue(
        label: "com.quill.tinyasr.inference",
        qos: .userInitiated
    )
    private let threadCount: UInt32

    // All mutable state below is accessed exclusively on `inferenceQueue`.
    private var cachedModels: [String: LoadedASRModelBox] = [:]
    private var modelLRUOrder: [String] = []
    private var cachedLID: LoadedLIDModelBox?
    private var lastDetectedLanguageCode: String?

    init(modelManager: TinyASRModelManager? = nil) {
        self.customModelManager = modelManager
        self.threadCount = Self.detectOptimalThreadCount()
    }

    func startSession(config: TinyASRSessionConfig) async throws -> any TinyASRSessionHandle {
        let assets = await snapshotInstalledAssets()
        guard assets.hasVAD, !assets.installedPackIDs.isEmpty else {
            throw TinyASRError.modelNotInstalled
        }

        return try await runOnInferenceQueue {
            let (initialPackID, initialLangCode, autoDetectCandidates) = try self.resolveInitialTarget(
                preferredLanguageCode: config.preferredLanguageCode,
                assets: assets
            )

            let modelBox = try self.loadOrFetchModel(packID: initialPackID, assets: assets)
            let sessionPointer = try self.createNativeSession(
                modelBox: modelBox,
                languageCode: initialLangCode,
                config: config
            )

            let lidBox: LoadedLIDModelBox?
            if !autoDetectCandidates.isEmpty {
                if assets.hasLID {
                    lidBox = self.loadOrFetchLID(assets: assets)
                } else {
                    QuillLogger.audio.warning("Auto-detect requested but tinylid.bin is missing at \(assets.lidURL.path)")
                    lidBox = nil
                }
            } else {
                lidBox = nil
            }

            return TinyASRNativeSession(
                engine: self,
                inferenceQueue: self.inferenceQueue,
                config: config,
                assets: assets,
                modelBox: modelBox,
                sessionPointer: sessionPointer,
                languageCode: initialLangCode,
                packID: initialPackID,
                lidBox: lidBox,
                autoDetectCandidates: autoDetectCandidates
            )
        }
    }

    func preloadDefaultModel() async {
        let assets = await snapshotInstalledAssets()
        guard assets.hasVAD, !assets.installedPackIDs.isEmpty else { return }

        let packID = assets.installedPackIDs.contains(TinyASRCatalog.defaultPackID)
            ? TinyASRCatalog.defaultPackID
            : assets.installedPackIDs.sorted().first

        guard let packID else { return }

        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            inferenceQueue.async {
                _ = try? self.loadOrFetchModel(packID: packID, assets: assets)
                if assets.hasLID {
                    _ = self.loadOrFetchLID(assets: assets)
                }
                continuation.resume()
            }
        }
    }

    func unloadModels() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            inferenceQueue.async {
                self.cachedModels.removeAll()
                self.modelLRUOrder.removeAll()
                self.cachedLID = nil
                continuation.resume()
            }
        }
    }

    // MARK: - Inference-Queue Internal Helpers (called exclusively on `inferenceQueue`)

    fileprivate func recordDetectedLanguageOnQueue(_ code: String) {
        lastDetectedLanguageCode = code
    }

    fileprivate func loadOrFetchModel(
        packID: String,
        assets: InstalledAssetsSnapshot
    ) throws -> LoadedASRModelBox {
        if let existing = cachedModels[packID] {
            touchLRU(packID)
            return existing
        }

        guard let packURL = assets.packURLs[packID] else {
            throw TinyASRError.languagePackNotInstalled(packID)
        }
        guard assets.hasVAD else {
            throw TinyASRError.modelNotInstalled
        }

        var errorBuffer = [CChar](repeating: 0, count: 512)
        let pointer = packURL.path.withCString { asrPath in
            assets.vadURL.path.withCString { vadPath in
                tinyasr_load_file(asrPath, vadPath, &errorBuffer, errorBuffer.count)
            }
        }

        guard let pointer else {
            let reason = Self.extractErrorString(errorBuffer, fallback: "tinyasr_load_file returned NULL")
            QuillLogger.audio.error("Failed to load TinyASR pack \(packID): \(reason)")
            throw TinyASRError.modelLoadFailed(reason)
        }

        if assets.hasPara {
            var paraError = [CChar](repeating: 0, count: 512)
            let ok = assets.paraURL.path.withCString { paraPath in
                tinyasr_set_para_file(pointer, paraPath, &paraError, paraError.count)
            }
            if ok != 1 {
                let reason = Self.extractErrorString(paraError, fallback: "unknown error")
                QuillLogger.audio.warning("Could not attach TinyPar model to \(packID): \(reason)")
            }
        }

        tinyasr_set_parallel_for(pointer, tinyasrGCDParallelFor, nil, threadCount)

        let box = LoadedASRModelBox(packID: packID, pointer: pointer, inferenceQueue: inferenceQueue)
        cachedModels[packID] = box
        touchLRU(packID)
        evictLRUIfNeeded()

        QuillLogger.audio.info("Loaded TinyASR pack '\(packID)' with \(self.threadCount) threads")
        return box
    }

    fileprivate func createNativeSession(
        modelBox: LoadedASRModelBox,
        languageCode: String,
        config: TinyASRSessionConfig
    ) throws -> OpaquePointer {
        var errorBuffer = [CChar](repeating: 0, count: 512)
        let session = languageCode.withCString { langPtr in
            tinyasr_session_new(
                modelBox.pointer,
                langPtr,
                nil,
                config.beamWidth,
                0,
                &errorBuffer,
                errorBuffer.count
            )
        }

        guard let session else {
            let reason = Self.extractErrorString(errorBuffer, fallback: "tinyasr_session_new returned NULL")
            throw TinyASRError.sessionCreationFailed(reason)
        }

        applyContextBiasing(session: session, config: config)
        return session
    }

    fileprivate func resolveInstalledPack(
        forLanguageCode rawCode: String,
        assets: InstalledAssetsSnapshot
    ) -> (packID: String, canonicalLanguageCode: String)? {
        for pack in TinyASRCatalog.packs(forLanguageCode: rawCode) {
            if assets.installedPackIDs.contains(pack.id),
               let canonical = TinyASRCatalog.canonicalLanguageCode(for: rawCode, in: pack) {
                return (pack.id, canonical)
            }
        }
        return nil
    }

    private func loadOrFetchLID(assets: InstalledAssetsSnapshot) -> LoadedLIDModelBox? {
        if let existing = cachedLID {
            return existing
        }
        guard assets.hasLID,
              let lidData = try? Data(contentsOf: assets.lidURL),
              !lidData.isEmpty else {
            return nil
        }

        let pointer: OpaquePointer? = lidData.withUnsafeBytes { rawBuffer in
            guard let base = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return nil }
            return tinylid_load(base, rawBuffer.count)
        }

        guard let pointer else {
            QuillLogger.audio.warning("Failed to load TinyLID model from \(assets.lidURL.path)")
            return nil
        }

        var vadAttached = false
        if assets.hasVAD, let vadData = try? Data(contentsOf: assets.vadURL), !vadData.isEmpty {
            let vadStatus: Int32 = vadData.withUnsafeBytes { rawBuffer in
                guard let base = rawBuffer.bindMemory(to: UInt8.self).baseAddress else { return -1 }
                return tinylid_set_vad(pointer, base, rawBuffer.count)
            }
            if vadStatus == 0 {
                vadAttached = true
            } else {
                QuillLogger.audio.warning("Unable to attach Silero VAD to TinyLID")
            }
        }

        let languageCount = tinylid_num_languages(pointer)
        var languages: [String] = []
        languages.reserveCapacity(Int(languageCount))
        for index in 0..<languageCount {
            if let langPtr = tinylid_language(pointer, index) {
                languages.append(String(cString: langPtr))
            } else {
                languages.append("")
            }
        }

        tinylid_set_parallel_for(pointer, tinylidGCDParallelFor, nil, threadCount)
        let box = LoadedLIDModelBox(
            pointer: pointer,
            languages: languages,
            hasVAD: vadAttached,
            inferenceQueue: inferenceQueue
        )
        cachedLID = box
        QuillLogger.audio.info(
            "Loaded TinyLID model (\(languages.count) classes, vad=\(vadAttached)) with \(self.threadCount) threads"
        )
        return box
    }

    private func resolveInitialTarget(
        preferredLanguageCode: String,
        assets: InstalledAssetsSnapshot
    ) throws -> (packID: String, languageCode: String, autoDetectCandidates: [String]) {
        let trimmed = preferredLanguageCode.trimmingCharacters(in: .whitespacesAndNewlines)

        if !trimmed.isEmpty {
            guard let resolved = resolveInstalledPack(forLanguageCode: trimmed, assets: assets) else {
                throw TinyASRError.languagePackNotInstalled(trimmed)
            }
            return (resolved.packID, resolved.canonicalLanguageCode, [])
        }

        // Auto-detect mode: deduplicate candidates by distinct spoken TinyLID class across installed packs.
        let candidates = TinyLIDAutoDetector.deduplicatedCandidates(
            installedPackIDs: assets.installedPackIDs
        )

        // Pick starting language: last reliably detected -> English -> first available candidate.
        if let last = lastDetectedLanguageCode,
           let resolved = resolveInstalledPack(forLanguageCode: last, assets: assets) {
            return (resolved.packID, resolved.canonicalLanguageCode, candidates)
        }
        if let english = resolveInstalledPack(forLanguageCode: "en", assets: assets) {
            return (english.packID, english.canonicalLanguageCode, candidates)
        }
        if let first = candidates.first,
           let resolved = resolveInstalledPack(forLanguageCode: first, assets: assets) {
            return (resolved.packID, resolved.canonicalLanguageCode, candidates)
        }

        throw TinyASRError.modelNotInstalled
    }

    private func applyContextBiasing(session: OpaquePointer, config: TinyASRSessionConfig) {
        let title = config.contextTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let description = config.contextDescription.trimmingCharacters(in: .whitespacesAndNewlines)
        let caption = config.contextCaption.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty || !description.isEmpty || !caption.isEmpty else { return }

        Self.withOptionalCString(title) { titlePtr in
            Self.withOptionalCString(description) { descPtr in
                Self.withOptionalCString(caption) { captionPtr in
                    tinyasr_session_set_context(session, titlePtr, descPtr, captionPtr, 1.5)
                }
            }
        }
    }

    private func touchLRU(_ packID: String) {
        modelLRUOrder.removeAll { $0 == packID }
        modelLRUOrder.append(packID)
    }

    private func evictLRUIfNeeded() {
        while modelLRUOrder.count > Self.maxCachedPacks {
            let oldest = modelLRUOrder.removeFirst()
            cachedModels.removeValue(forKey: oldest)
        }
    }

    private func snapshotInstalledAssets() async -> InstalledAssetsSnapshot {
        let customManager = customModelManager
        return await MainActor.run {
            let manager = customManager ?? TinyASRModelManager.shared
            manager.refreshInstalledState()
            let fm = FileManager.default
            var urls: [String: URL] = [:]
            for packID in manager.installedPackIDs {
                urls[packID] = manager.localURL(forPackID: packID)
            }
            return InstalledAssetsSnapshot(
                installedPackIDs: manager.installedPackIDs,
                packURLs: urls,
                vadURL: manager.vadURL,
                lidURL: manager.lidURL,
                paraURL: manager.paraURL,
                hasVAD: fm.fileExists(atPath: manager.vadURL.path),
                hasLID: fm.fileExists(atPath: manager.lidURL.path),
                hasPara: fm.fileExists(atPath: manager.paraURL.path)
            )
        }
    }

    private func runOnInferenceQueue<T: Sendable>(
        _ work: @escaping @Sendable () throws -> T
    ) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            inferenceQueue.async {
                do {
                    let value = try work()
                    continuation.resume(returning: value)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private static func withOptionalCString<R>(_ string: String, body: (UnsafePointer<CChar>?) -> R) -> R {
        if string.isEmpty {
            return body(nil)
        }
        return string.withCString { body($0) }
    }

    private static func extractErrorString(_ buffer: [CChar], fallback: String) -> String {
        let message = buffer.withUnsafeBufferPointer { ptr -> String in
            guard let base = ptr.baseAddress else { return "" }
            return String(cString: base)
        }
        return message.isEmpty ? fallback : message
    }

    private static func detectOptimalThreadCount() -> UInt32 {
        var perfCores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.physicalcpu", &perfCores, &size, nil, 0) == 0, perfCores > 0 {
            return UInt32(min(max(Int(perfCores), 1), 4))
        }
        var physicalCores: Int32 = 0
        size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.physicalcpu", &physicalCores, &size, nil, 0) == 0, physicalCores > 0 {
            return UInt32(min(max(Int(physicalCores), 1), 4))
        }
        let active = ProcessInfo.processInfo.activeProcessorCount
        return UInt32(min(max(active, 1), 4))
    }

    fileprivate static var maximumSessionSamples: Int { maxSessionSamples }
}

private final class TinyASRNativeSession: TinyASRSessionHandle, @unchecked Sendable {
    private static let replayChunkSamples = 16_000

    private let engine: TinyASREngine
    private let inferenceQueue: DispatchQueue
    private let config: TinyASRSessionConfig
    private let assets: InstalledAssetsSnapshot

    // All mutable properties below are accessed exclusively on `inferenceQueue`.
    private var modelBox: LoadedASRModelBox?
    private var sessionPointer: OpaquePointer?
    private var currentLanguageCode: String
    private var currentPackID: String
    private let lidBox: LoadedLIDModelBox?
    private let autoDetectCandidates: [String]
    private let autoDetectCandidatesCSV: String
    private let autoDetectEnabled: Bool
    private let canSwitchLanguages: Bool
    private let preferredLocaleCodes: [String]

    private var parser = TinyASRTranscriptParser()
    private var bufferedAudio: [Float] = []
    private var lidState = TinyLIDSessionState()
    private var lastEvaluatedSpeechSamples = 0
    private var liveDetectedLanguage: String?
    private var totalSamplesPushed = 0
    private var exceededReplayBuffer = false
    private var exceededMaxDuration = false
    private var isClosed = false
    private var isCancelled = false

    init(
        engine: TinyASREngine,
        inferenceQueue: DispatchQueue,
        config: TinyASRSessionConfig,
        assets: InstalledAssetsSnapshot,
        modelBox: LoadedASRModelBox,
        sessionPointer: OpaquePointer,
        languageCode: String,
        packID: String,
        lidBox: LoadedLIDModelBox?,
        autoDetectCandidates: [String]
    ) {
        self.engine = engine
        self.inferenceQueue = inferenceQueue
        self.config = config
        self.assets = assets
        self.modelBox = modelBox
        self.sessionPointer = sessionPointer
        self.currentLanguageCode = languageCode
        self.currentPackID = packID
        self.lidBox = lidBox
        self.autoDetectCandidates = autoDetectCandidates
        self.autoDetectCandidatesCSV = autoDetectCandidates.joined(separator: ",")
        self.autoDetectEnabled = lidBox != nil && !autoDetectCandidates.isEmpty
        self.canSwitchLanguages = lidBox != nil && autoDetectCandidates.count > 1
        self.preferredLocaleCodes = Locale.preferredLanguages
    }

    deinit {
        if let session = sessionPointer {
            let retainedModel = modelBox
            inferenceQueue.async {
                tinyasr_session_free(session)
                _ = retainedModel
            }
        }
    }

    func pushAudio(_ samples: [Float]) async -> TinyASRStreamEvent? {
        guard !samples.isEmpty else { return nil }

        return await withCheckedContinuation { continuation in
            inferenceQueue.async {
                let event = self.pushAudioOnQueue(samples)
                continuation.resume(returning: event)
            }
        }
    }

    func finish() async throws -> (text: String, languageCode: String) {
        try await withCheckedThrowingContinuation { continuation in
            inferenceQueue.async {
                do {
                    let result = try self.finishOnQueue()
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func cancel() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            inferenceQueue.async {
                self.isCancelled = true
                self.releaseNativeResourcesOnQueue()
                continuation.resume()
            }
        }
    }

    // MARK: - Inference-Queue Implementation

    private func pushAudioOnQueue(_ samples: [Float]) -> TinyASRStreamEvent? {
        guard !isClosed, !isCancelled, let session = sessionPointer else { return nil }
        guard totalSamplesPushed + samples.count <= TinyASREngine.maximumSessionSamples else {
            exceededMaxDuration = true
            return nil
        }
        totalSamplesPushed += samples.count

        if autoDetectEnabled && !exceededReplayBuffer {
            if bufferedAudio.count + samples.count <= TinyLIDAutoDetector.maxReplayBufferSamples {
                bufferedAudio.append(contentsOf: samples)
            } else {
                // Recording exceeded 60s; earlier speech-gated checks already ran, so release the replay buffer.
                exceededReplayBuffer = true
                bufferedAudio.removeAll(keepingCapacity: false)
            }
        }

        let eventsJSON = pushSamplesToNativeSession(session, samples: samples)
        let decodedEvents = (try? TinyASRTranscriptParser.decodeEvents(from: eventsJSON)) ?? []
        var snapshot = parser.apply(events: decodedEvents)
        var languageUpdated = false

        if canSwitchLanguages && !exceededReplayBuffer,
           lidState.shouldPollSpeech(bufferedRawSamples: bufferedAudio.count) {
            let speech = extractSpeechOnQueue(from: bufferedAudio)
            if let minConfidence = lidState.consumeReadyLiveThreshold(speechSamples: speech.count) {
                lastEvaluatedSpeechSamples = speech.count
                if let evaluation = evaluateSpeechOnQueue(speech) {
                    let action = lidState.decideLive(
                        evaluation: evaluation,
                        currentLanguageCode: currentLanguageCode,
                        minConfidence: minConfidence
                    )
                    switch action {
                    case .confirmCurrent(_, let confidence):
                        engine.recordDetectedLanguageOnQueue(currentLanguageCode)
                        if liveDetectedLanguage != currentLanguageCode {
                            liveDetectedLanguage = currentLanguageCode
                            languageUpdated = true
                        }
                        QuillLogger.audio.info(
                            "TinyLID confirmed '\(self.currentLanguageCode)' (\(Int((confidence * 100).rounded()))% at \(String(format: "%.1f", Double(speech.count) / 16_000.0))s speech)"
                        )
                    case .switchLanguage(let code, let confidence, let remember):
                        if let resolved = engine.resolveInstalledPack(forLanguageCode: code, assets: assets) {
                            if remember {
                                engine.recordDetectedLanguageOnQueue(resolved.canonicalLanguageCode)
                            }
                            if resolved.canonicalLanguageCode.caseInsensitiveCompare(currentLanguageCode) != .orderedSame {
                                if switchSessionAndReplayOnQueue(
                                    packID: resolved.packID,
                                    languageCode: resolved.canonicalLanguageCode
                                ) {
                                    snapshot = parser.snapshot()
                                    liveDetectedLanguage = resolved.canonicalLanguageCode
                                    languageUpdated = true
                                    QuillLogger.audio.info(
                                        "TinyLID live-switched to '\(resolved.canonicalLanguageCode)' (\(Int((confidence * 100).rounded()))% at \(String(format: "%.1f", Double(speech.count) / 16_000.0))s speech)"
                                    )
                                }
                            } else if liveDetectedLanguage != resolved.canonicalLanguageCode {
                                liveDetectedLanguage = resolved.canonicalLanguageCode
                                languageUpdated = true
                            }
                        }
                    case .none, .uninstalledLanguage:
                        break
                    }
                }
            }
        }

        guard languageUpdated || !decodedEvents.isEmpty else { return nil }

        let committed = formatOutputText(snapshot.committed)
        let open = formatOutputText(snapshot.open)
        let tail = formatOutputText(snapshot.tail)

        if open.isEmpty && tail.isEmpty && !committed.isEmpty {
            return .committed(committed, detectedLanguage: liveDetectedLanguage)
        }
        return .partial(
            committed: committed,
            open: open,
            tail: tail,
            detectedLanguage: liveDetectedLanguage
        )
    }

    private func finishOnQueue() throws -> (text: String, languageCode: String) {
        if isCancelled {
            throw TinyASRError.cancelled
        }
        if exceededMaxDuration || totalSamplesPushed > TinyASREngine.maximumSessionSamples {
            releaseNativeResourcesOnQueue()
            throw TinyASRError.recordingTooLong
        }
        guard !isClosed, sessionPointer != nil else {
            throw TinyASRError.cancelled
        }

        if autoDetectEnabled && !exceededReplayBuffer && !bufferedAudio.isEmpty {
            let speech = extractSpeechOnQueue(from: bufferedAudio)
            let hasNewSpeech = !lidState.languageConfirmed || speech.count > lastEvaluatedSpeechSamples + 4_000
            if hasNewSpeech && speech.count >= TinyLIDAutoDetector.finalEnergyFallbackMinimumSamples,
               let evaluation = evaluateSpeechOnQueue(speech) {
                let action = lidState.decideFinal(
                    evaluation: evaluation,
                    currentLanguageCode: currentLanguageCode
                )
                switch action {
                case .uninstalledLanguage(let rawCode, let confidence):
                    if engine.resolveInstalledPack(forLanguageCode: rawCode, assets: assets) == nil,
                       let pack = TinyASRCatalog.pack(forLanguageCode: rawCode) {
                        let langTitle = TinyASRCatalog.language(code: rawCode)?.title ?? rawCode.uppercased()
                        QuillLogger.audio.info(
                            "TinyLID detected uninstalled language '\(rawCode)' (\(Int((confidence * 100).rounded()))%); pack '\(pack.id)' not installed"
                        )
                        releaseNativeResourcesOnQueue()
                        throw TinyASRError.detectedUninstalledLanguage(
                            language: langTitle,
                            packName: pack.displayName
                        )
                    }
                case .confirmCurrent:
                    engine.recordDetectedLanguageOnQueue(currentLanguageCode)
                case .switchLanguage(let code, let confidence, let remember):
                    if canSwitchLanguages,
                       let resolved = engine.resolveInstalledPack(forLanguageCode: code, assets: assets) {
                        if remember {
                            engine.recordDetectedLanguageOnQueue(resolved.canonicalLanguageCode)
                        }
                        if resolved.canonicalLanguageCode.caseInsensitiveCompare(currentLanguageCode) != .orderedSame {
                            _ = switchSessionAndReplayOnQueue(
                                packID: resolved.packID,
                                languageCode: resolved.canonicalLanguageCode
                            )
                            QuillLogger.audio.info(
                                "TinyLID final-switched to '\(resolved.canonicalLanguageCode)' (\(Int((confidence * 100).rounded()))% across \(String(format: "%.1f", Double(speech.count) / 16_000.0))s speech)"
                            )
                        }
                    }
                case .none:
                    break
                }
            }
        }

        guard let activeSession = sessionPointer else {
            throw TinyASRError.cancelled
        }

        if let jsonPtr = tinyasr_session_finish(activeSession) {
            let finishJSON = String(cString: jsonPtr)
            if let events = try? TinyASRTranscriptParser.decodeEvents(from: finishJSON) {
                parser.apply(events: events)
            }
        }

        let detectedCode: String
        if let langPtr = tinyasr_session_lang(activeSession) {
            detectedCode = String(cString: langPtr)
        } else {
            detectedCode = currentLanguageCode
        }

        let finalSnapshot = parser.snapshot()
        let finalText = formatOutputText(finalSnapshot.fullText)
            .trimmingCharacters(in: .whitespacesAndNewlines)

        releaseNativeResourcesOnQueue()
        return (text: finalText, languageCode: detectedCode)
    }

    private func extractSpeechOnQueue(from audio: [Float]) -> [Float] {
        guard !audio.isEmpty else { return [] }

        if let lidBox, lidBox.hasVAD {
            var out = [Float](repeating: 0, count: audio.count)
            let count: Int64 = audio.withUnsafeBufferPointer { inPtr in
                guard let inBase = inPtr.baseAddress else { return -1 }
                return out.withUnsafeMutableBufferPointer { outPtr in
                    guard let outBase = outPtr.baseAddress else { return -1 }
                    return tinylid_speech(lidBox.pointer, inBase, inPtr.count, outBase)
                }
            }
            if count >= Int64(TinyLIDAutoDetector.finalEnergyFallbackMinimumSamples) {
                let sampleCount = min(Int(count), out.count)
                return Array(out.prefix(sampleCount))
            }
        }

        // Fall back to adaptive noise-floor energy extraction when Silero VAD misses quiet or brief speech.
        return TinyLIDAutoDetector.extractSpeechByEnergy(audio)
    }

    private func evaluateSpeechOnQueue(_ speech: [Float]) -> TinyLIDEvaluation? {
        guard let lidBox,
              !speech.isEmpty,
              !lidBox.languages.isEmpty,
              !autoDetectCandidatesCSV.isEmpty else {
            return nil
        }

        let sampleCount = min(speech.count, TinyLIDAutoDetector.maxLIDSamples)
        var rawProbs = [Float](repeating: 0, count: lidBox.languages.count)
        var restrictedProbs = [Float](repeating: 0, count: lidBox.languages.count)

        let predictStatus: Int32 = speech.withUnsafeBufferPointer { pcmPtr in
            guard let pcmBase = pcmPtr.baseAddress else { return -1 }
            return rawProbs.withUnsafeMutableBufferPointer { outPtr in
                guard let outBase = outPtr.baseAddress else { return -1 }
                return tinylid_predict_parallel(
                    lidBox.pointer,
                    pcmBase,
                    sampleCount,
                    UInt32(TinyLIDAutoDetector.sampleRate),
                    0,
                    outBase
                )
            }
        }
        guard predictStatus == 0 else { return nil }

        let restrictStatus: Int32 = rawProbs.withUnsafeBufferPointer { inPtr in
            guard let inBase = inPtr.baseAddress else { return -1 }
            return restrictedProbs.withUnsafeMutableBufferPointer { outPtr in
                guard let outBase = outPtr.baseAddress else { return -1 }
                return autoDetectCandidatesCSV.withCString { candidatesPtr in
                    tinylid_restrict(lidBox.pointer, inBase, candidatesPtr, outBase)
                }
            }
        }
        guard restrictStatus == 0 else { return nil }

        return TinyLIDAutoDetector.evaluate(
            modelLanguages: lidBox.languages,
            rawProbs: rawProbs,
            restrictedProbs: restrictedProbs,
            installedCandidates: autoDetectCandidates,
            currentLanguageCode: currentLanguageCode,
            preferredLocaleCodes: preferredLocaleCodes
        )
    }

    private func switchSessionAndReplayOnQueue(packID: String, languageCode: String) -> Bool {
        do {
            let targetModelBox: LoadedASRModelBox
            if packID == currentPackID, let currentModelBox = modelBox {
                targetModelBox = currentModelBox
            } else {
                targetModelBox = try engine.loadOrFetchModel(packID: packID, assets: assets)
            }

            let newSession = try engine.createNativeSession(
                modelBox: targetModelBox,
                languageCode: languageCode,
                config: config
            )

            if let oldSession = sessionPointer {
                tinyasr_session_free(oldSession)
            }

            sessionPointer = newSession
            modelBox = targetModelBox
            currentPackID = packID
            currentLanguageCode = languageCode
            parser.reset()

            var offset = 0
            let total = bufferedAudio.count
            while offset < total {
                let end = min(offset + Self.replayChunkSamples, total)
                let slice = Array(bufferedAudio[offset..<end])
                let json = pushSamplesToNativeSession(newSession, samples: slice)
                if let events = try? TinyASRTranscriptParser.decodeEvents(from: json) {
                    parser.apply(events: events)
                }
                offset = end
            }

            QuillLogger.audio.info("Switched TinyASR session to '\(languageCode)' (pack: \(packID))")
            return true
        } catch {
            QuillLogger.audio.error("Failed to switch TinyASR language to '\(languageCode)': \(error.localizedDescription)")
            return false
        }
    }

    private func pushSamplesToNativeSession(_ session: OpaquePointer, samples: [Float]) -> String {
        samples.withUnsafeBufferPointer { buffer in
            guard let base = buffer.baseAddress, !buffer.isEmpty else { return "[]" }
            guard let resultPtr = tinyasr_session_push(session, base, buffer.count) else { return "[]" }
            return String(cString: resultPtr)
        }
    }

    private func formatOutputText(_ text: String) -> String {
        guard !config.enableParagraphs else { return text }
        return text
            .replacingOccurrences(of: "\n\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }

    private func releaseNativeResourcesOnQueue() {
        isClosed = true
        if let session = sessionPointer {
            tinyasr_session_free(session)
            sessionPointer = nil
        }
        modelBox = nil
        bufferedAudio.removeAll(keepingCapacity: false)
    }
}
