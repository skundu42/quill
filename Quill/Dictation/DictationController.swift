import AppKit
import Foundation

@MainActor
final class DictationController {
    private static let maximumBufferedSamples = 16_000 * 30 // 30 seconds at 16 kHz

    private let state: AppState
    private let preferences: AppPreferences
    private let stats: LocalStatsStore
    private let history: DictationHistoryStore
    private let modelManager: TinyASRModelManager
    private let transcriber: any TinyASRTranscribing
    private let audioRecorder: any AudioRecording
    private let insertionService: any TextInsertionServing
    private let requestMicrophoneAccess: @Sendable () async -> Bool

    var onDictationEnded: (() -> Void)?

    private var activeSession: (any TinyASRSessionHandle)?
    private var pendingChunks: [[Float]] = []
    private var pendingSampleCount = 0
    private var audioInputEnded = false
    private var finalizationStarted = false
    private var dictationStartUptime: TimeInterval?

    private var sessionTask: Task<Void, Never>?
    private var audioDrainTask: Task<Void, Never>?
    private(set) var completionTask: Task<Void, Never>?
    private var finalizationTimeoutTask: Task<Void, Never>?
    private var insertedResetTask: Task<Void, Never>?
    private var errorResetTask: Task<Void, Never>?
    private var pasteTask: Task<Void, Never>?

    private(set) var sessionGeneration = UUID()
    private var insertionTarget: TextInsertionTarget?
    private var localSandboxHandler: (@MainActor (String) -> Void)?

    init(
        state: AppState,
        preferences: AppPreferences,
        stats: LocalStatsStore,
        history: DictationHistoryStore? = nil,
        modelManager: TinyASRModelManager? = nil,
        transcriber: any TinyASRTranscribing = TinyASREngine.shared,
        audioRecorder: any AudioRecording = AudioRecorder(),
        insertionService: (any TextInsertionServing)? = nil,
        requestMicrophoneAccess: @escaping @Sendable () async -> Bool = { await Permissions.requestMicrophoneAccess() }
    ) {
        self.state = state
        self.preferences = preferences
        self.stats = stats
        self.history = history ?? .shared
        self.modelManager = modelManager ?? .shared
        self.transcriber = transcriber
        self.audioRecorder = audioRecorder
        self.insertionService = insertionService ?? TextInsertionService()
        self.requestMicrophoneAccess = requestMicrophoneAccess
    }

    func rememberInsertionTarget() {
        insertionService.rememberFrontmostTarget()
    }

    func setLocalSandboxHandler(_ handler: (@MainActor (String) -> Void)?) {
        localSandboxHandler = handler
    }

    func prewarmAudio() {
        guard Permissions.microphoneStatus == .authorized else { return }
        let audioRecorder = audioRecorder
        let microphone = preferences.microphonePreference
        Task.detached(priority: .utility) {
            do {
                _ = try audioRecorder.prewarm(microphone: microphone)
            } catch {
                QuillLogger.audio.debug("Audio prewarm skipped: \(error.localizedDescription)")
            }
        }
    }

    func preloadModel() {
        guard modelManager.isReady else { return }
        let transcriber = transcriber
        Task.detached(priority: .utility) {
            await transcriber.preloadDefaultModel()
        }
    }

    func start(handsFree: Bool = false) {
        if state.phase == .listening && handsFree && !state.isHandsFreeLocked {
            state.isHandsFreeLocked = true
            return
        }
        guard state.phase == .idle || isInsertedPhase || isErrorPhase else { return }

        resetSessionState()

        if localSandboxHandler != nil {
            insertionTarget = nil
            state.activeTargetAppName = "Quill Sandbox"
            state.activeTargetBundleID = Bundle.main.bundleIdentifier ?? "com.quill.voice"
        } else {
            let target = insertionService.captureTarget()
            insertionTarget = target
            state.activeTargetAppName = target?.appName ?? ""
            state.activeTargetBundleID = target?.bundleIdentifier ?? ""
        }

        state.resetTranscript()
        state.lastDetectedLanguage = ""
        state.isHandsFreeLocked = handsFree
        state.phase = .listening
        dictationStartUptime = ProcessInfo.processInfo.systemUptime
        playFeedbackSound(named: "Tink", volume: 0.18)

        let generation = sessionGeneration
        sessionTask = Task { [weak self] in
            await self?.beginSession(generation: generation)
        }
    }

    func stop() {
        guard state.phase == .listening else { return }
        state.phase = .finalizing
        state.audioLevel = 0
        state.isHandsFreeLocked = false
        playFeedbackSound(named: "Pop", volume: 0.15)

        let generation = sessionGeneration
        audioRecorder.stop()

        // Audio callbacks dispatch via DispatchQueue.main.async; enqueuing the end marker
        // on the same queue guarantees every flushed chunk is appended before finishing.
        DispatchQueue.main.async { [weak self] in
            self?.markAudioInputEnded(generation: generation)
        }
    }

    func toggle() {
        if state.phase == .listening {
            stop()
        } else {
            start(handsFree: true)
        }
    }

    func pasteLastTranscript() {
        guard !state.phase.isActive else { return }
        let transcript = state.lastTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else {
            fail("No recent transcript to paste.")
            return
        }
        pasteText(transcript)
    }

    func pasteText(_ text: String) {
        guard !state.phase.isActive else { return }
        let transcript = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !transcript.isEmpty else { return }

        if let sandboxHandler = localSandboxHandler {
            sandboxHandler(transcript)
            return
        }

        resetSessionState()
        let target = insertionService.captureTarget()
        state.lastError = nil
        state.phase = .inserting
        let generation = sessionGeneration
        pasteTask = Task { [weak self] in
            guard let self else { return }
            do {
                try await self.insertionService.insert(transcript, mode: .direct, target: target)
                guard generation == self.sessionGeneration else { return }
                self.finishAndReturnToIdle()
            } catch TextInsertionError.targetUnavailableCopiedToClipboard {
                guard generation == self.sessionGeneration else { return }
                self.fail(TextInsertionError.targetUnavailableCopiedToClipboard.localizedDescription)
            } catch {
                guard generation == self.sessionGeneration else { return }
                self.fail(error.localizedDescription)
            }
        }
    }

    @discardableResult
    func cancel() -> Bool {
        guard state.phase.isActive else { return false }
        audioRecorder.stop()
        let sessionToCancel = activeSession
        resetSessionState()
        if let sessionToCancel {
            Task { await sessionToCancel.cancel() }
        }
        state.phase = .idle
        state.interimTranscript = ""
        state.committedTranscript = ""
        state.isHandsFreeLocked = false
        onDictationEnded?()
        return true
    }

    // MARK: - Session Lifecycle

    private var isErrorPhase: Bool {
        if case .error = state.phase { return true }
        return false
    }

    private var isInsertedPhase: Bool {
        if case .inserted = state.phase { return true }
        return false
    }

    private func beginSession(generation: UUID) async {
        do {
            if transcriber is TinyASREngine && !modelManager.isReady {
                throw TinyASRError.modelNotInstalled
            }

            let microphoneAllowed = await requestMicrophoneAccess()
            guard microphoneAllowed else {
                throw AudioRecorderError.unavailableInput
            }

            guard generation == sessionGeneration else { return }
            if state.phase == .finalizing {
                fail("Microphone setup finished after the trigger was released. Try speaking again.")
                return
            }
            guard state.phase == .listening else { return }

            try audioRecorder.start(
                microphone: preferences.microphonePreference,
                onChunk: { [weak self] samples in
                    DispatchQueue.main.async {
                        self?.receiveAudio(samples, generation: generation)
                    }
                },
                onLevel: { [weak self] level in
                    DispatchQueue.main.async {
                        self?.receiveAudioLevel(level, generation: generation)
                    }
                },
                onError: { [weak self] error in
                    DispatchQueue.main.async {
                        guard let self, generation == self.sessionGeneration else { return }
                        self.fail(error.localizedDescription)
                    }
                }
            )

            let config = makeSessionConfig()
            let liveSession = try await transcriber.startSession(config: config)
            guard generation == sessionGeneration else {
                await liveSession.cancel()
                return
            }

            activeSession = liveSession

            if !pendingChunks.isEmpty {
                scheduleAudioDrain(generation: generation)
            } else if audioInputEnded && state.phase == .finalizing {
                finalizeSession(generation: generation)
            }
        } catch is CancellationError {
            return
        } catch {
            guard generation == sessionGeneration else { return }
            fail(friendlyMessage(for: error))
        }
    }

    private func makeSessionConfig() -> TinyASRSessionConfig {
        let dictionaryTerms = preferences.dictionary
            .prefix(40)
            .map { $0.term.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let snippetCues = preferences.snippets
            .filter(\.isEnabled)
            .prefix(15)
            .map { $0.cue.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let contextDescription = (dictionaryTerms + snippetCues).joined(separator: ", ")
        let categoryTitle = AppCategory.classify(bundleID: state.activeTargetBundleID).title

        return TinyASRSessionConfig(
            preferredLanguageCode: preferences.languageCode,
            contextTitle: state.activeTargetAppName,
            contextDescription: contextDescription,
            contextCaption: categoryTitle,
            enableParagraphs: preferences.enableParagraphFormatting,
            beamWidth: 4
        )
    }

    private func receiveAudio(_ samples: [Float], generation: UUID) {
        guard generation == sessionGeneration,
              !audioInputEnded,
              !samples.isEmpty,
              state.phase == .listening || state.phase == .finalizing else { return }

        pendingChunks.append(samples)
        pendingSampleCount += samples.count
        while pendingSampleCount > Self.maximumBufferedSamples, !pendingChunks.isEmpty {
            pendingSampleCount -= pendingChunks.removeFirst().count
        }
        scheduleAudioDrain(generation: generation)
    }

    private func receiveAudioLevel(_ level: Double, generation: UUID) {
        guard generation == sessionGeneration, state.phase == .listening else { return }
        state.audioLevel = level
    }

    private func scheduleAudioDrain(generation: UUID) {
        guard audioDrainTask == nil,
              let session = activeSession,
              !pendingChunks.isEmpty else { return }

        audioDrainTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled,
                  generation == self.sessionGeneration,
                  !self.pendingChunks.isEmpty {
                let chunk = self.pendingChunks.removeFirst()
                self.pendingSampleCount = max(0, self.pendingSampleCount - chunk.count)
                if let event = await session.pushAudio(chunk) {
                    guard !Task.isCancelled, generation == self.sessionGeneration else { return }
                    self.applyStreamEvent(event, generation: generation)
                }
            }
            guard generation == self.sessionGeneration else { return }
            self.audioDrainTask = nil
            if self.audioInputEnded && self.state.phase == .finalizing {
                self.finalizeSession(generation: generation)
            }
        }
    }

    private func applyStreamEvent(_ event: TinyASRStreamEvent, generation: UUID) {
        guard generation == sessionGeneration,
              state.phase == .listening || state.phase == .finalizing else { return }

        switch event {
        case .partial(let committed, let open, let tail, let detectedLanguage):
            state.committedTranscript = committed
            let liveTail = [open, tail]
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            state.interimTranscript = liveTail
            if let detectedLanguage, !detectedLanguage.isEmpty {
                state.lastDetectedLanguage = detectedLanguage
            }
        case .committed(let text, let detectedLanguage):
            state.committedTranscript = text
            state.interimTranscript = ""
            if let detectedLanguage, !detectedLanguage.isEmpty {
                state.lastDetectedLanguage = detectedLanguage
            }
        case .final(let text, let detectedLanguage):
            state.committedTranscript = text
            state.interimTranscript = ""
            if !detectedLanguage.isEmpty {
                state.lastDetectedLanguage = detectedLanguage
            }
        }
    }

    private func markAudioInputEnded(generation: UUID) {
        guard generation == sessionGeneration,
              state.phase == .finalizing,
              !audioInputEnded else { return }
        audioInputEnded = true

        guard activeSession != nil else { return }
        if !pendingChunks.isEmpty {
            scheduleAudioDrain(generation: generation)
        } else if audioDrainTask == nil {
            finalizeSession(generation: generation)
        }
    }

    private func finalizeSession(generation: UUID) {
        guard generation == sessionGeneration,
              state.phase == .finalizing,
              !finalizationStarted,
              let session = activeSession else { return }

        finalizationStarted = true
        let target = insertionTarget
        let targetAppName = state.activeTargetAppName
        let targetBundleID = state.activeTargetBundleID
        let durationSeconds = dictationStartUptime.map {
            max(0, ProcessInfo.processInfo.systemUptime - $0)
        } ?? 0

        startFinalizationTimeout(seconds: 30, generation: generation)

        completionTask = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await session.finish()
                try Task.checkCancellation()
                guard generation == self.sessionGeneration else { return }
                self.activeSession = nil
                self.finalizationTimeoutTask?.cancel()

                let rawText = result.text.trimmingCharacters(in: .whitespacesAndNewlines)
                let detectedLanguage = result.languageCode.trimmingCharacters(in: .whitespacesAndNewlines)
                if !detectedLanguage.isEmpty {
                    self.state.lastDetectedLanguage = detectedLanguage
                }
                guard !rawText.isEmpty else {
                    self.finishAndReturnToIdle()
                    return
                }

                let (resolvedStyle, customRule) = self.preferences.resolvedStyle(forBundleID: targetBundleID)
                let context = TranscriptFormatter.FormattingContext(
                    style: resolvedStyle,
                    dictionary: self.preferences.dictionary,
                    snippets: self.preferences.snippets,
                    customRule: customRule,
                    enableSmartCleanup: self.preferences.enableSmartCleanup
                )
                let formatted = TranscriptFormatter.format(rawText, context: context)
                guard !formatted.isEmpty else {
                    self.finishAndReturnToIdle()
                    return
                }

                self.state.phase = .inserting
                let effectiveLanguage = detectedLanguage.isEmpty ? self.preferences.languageCode : detectedLanguage

                if let sandboxHandler = self.localSandboxHandler {
                    sandboxHandler(formatted)
                    self.recordCompletedDictation(
                        raw: rawText,
                        formatted: formatted,
                        targetAppName: targetAppName,
                        targetBundleID: targetBundleID,
                        languageCode: effectiveLanguage,
                        style: resolvedStyle,
                        durationSeconds: durationSeconds
                    )
                    self.showInsertedAndReturnToIdle(formatted)
                    return
                }

                do {
                    try await self.insertionService.insert(
                        formatted,
                        mode: self.preferences.insertionMode,
                        target: target
                    )
                    try Task.checkCancellation()
                    guard generation == self.sessionGeneration else { return }

                    self.recordCompletedDictation(
                        raw: rawText,
                        formatted: formatted,
                        targetAppName: targetAppName,
                        targetBundleID: targetBundleID,
                        languageCode: effectiveLanguage,
                        style: resolvedStyle,
                        durationSeconds: durationSeconds
                    )
                    self.showInsertedAndReturnToIdle(formatted)
                } catch TextInsertionError.targetUnavailableCopiedToClipboard {
                    guard !Task.isCancelled, generation == self.sessionGeneration else { return }
                    self.recordCompletedDictation(
                        raw: rawText,
                        formatted: formatted,
                        targetAppName: targetAppName,
                        targetBundleID: targetBundleID,
                        languageCode: effectiveLanguage,
                        style: resolvedStyle,
                        durationSeconds: durationSeconds
                    )
                    self.fail(TextInsertionError.targetUnavailableCopiedToClipboard.localizedDescription)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled, generation == self.sessionGeneration else { return }
                self.fail(self.friendlyMessage(for: error))
            }
        }
    }

    private func recordCompletedDictation(
        raw: String,
        formatted: String,
        targetAppName: String,
        targetBundleID: String,
        languageCode: String,
        style: WritingStyle,
        durationSeconds: Double
    ) {
        state.lastRawTranscript = raw
        state.lastTranscript = formatted
        state.committedTranscript = ""
        state.interimTranscript = ""
        stats.record(transcript: formatted, durationSeconds: durationSeconds)

        if preferences.saveHistory && !preferences.privateMode {
            let record = DictationRecord(
                rawText: raw,
                formattedText: formatted,
                targetAppName: targetAppName.isEmpty ? "Unknown App" : targetAppName,
                targetAppBundleID: targetBundleID,
                languageCode: languageCode,
                style: style,
                durationSeconds: durationSeconds
            )
            history.add(record)
        }
    }

    private func showInsertedAndReturnToIdle(_ text: String) {
        resetSessionState()
        state.phase = .inserted(text)
        onDictationEnded?()

        let insertedGeneration = sessionGeneration
        insertedResetTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(1_200))
            } catch {
                return
            }
            guard let self,
                  insertedGeneration == self.sessionGeneration,
                  case .inserted = self.state.phase else { return }
            self.state.phase = .idle
        }
    }

    private func startFinalizationTimeout(seconds: Int, generation: UUID) {
        finalizationTimeoutTask?.cancel()
        finalizationTimeoutTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(seconds))
            } catch {
                return
            }
            guard let self, generation == self.sessionGeneration else { return }
            self.fail("Local transcription timed out. Try a shorter recording.")
        }
    }

    private func finishAndReturnToIdle() {
        let sessionToCancel = activeSession
        resetSessionState()
        if let sessionToCancel {
            Task { await sessionToCancel.cancel() }
        }
        state.phase = .idle
        onDictationEnded?()
    }

    private func fail(_ message: String) {
        audioRecorder.stop()
        let sessionToCancel = activeSession
        resetSessionState()
        if let sessionToCancel {
            Task { await sessionToCancel.cancel() }
        }
        state.lastError = message
        state.audioLevel = 0
        state.isHandsFreeLocked = false
        state.phase = .error(message)
        onDictationEnded?()

        let errorGeneration = sessionGeneration
        errorResetTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(4))
            } catch {
                return
            }
            guard let self,
                  errorGeneration == self.sessionGeneration,
                  case .error = self.state.phase else { return }
            self.state.phase = .idle
        }
    }

    private func resetSessionState() {
        sessionTask?.cancel()
        audioDrainTask?.cancel()
        completionTask?.cancel()
        finalizationTimeoutTask?.cancel()
        insertedResetTask?.cancel()
        errorResetTask?.cancel()
        pasteTask?.cancel()

        sessionTask = nil
        audioDrainTask = nil
        completionTask = nil
        finalizationTimeoutTask = nil
        insertedResetTask = nil
        errorResetTask = nil
        pasteTask = nil

        activeSession = nil
        pendingChunks.removeAll(keepingCapacity: true)
        pendingSampleCount = 0
        audioInputEnded = false
        finalizationStarted = false
        dictationStartUptime = nil
        insertionTarget = nil
        state.audioLevel = 0
        sessionGeneration = UUID()
    }

    private func playFeedbackSound(named name: String, volume: Float) {
        guard preferences.soundEffectsEnabled,
              ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }
        guard let sound = NSSound(named: NSSound.Name(name)) else { return }
        sound.volume = volume
        sound.play()
    }

    private func friendlyMessage(for error: Error) -> String {
        if let recorderError = error as? AudioRecorderError, recorderError == .unavailableInput {
            return Permissions.microphoneStatus == .denied
                ? "Quill needs Microphone access. Open System Settings → Privacy & Security → Microphone."
                : recorderError.localizedDescription
        }
        if let tinyError = error as? TinyASRError, tinyError == .modelNotInstalled {
            return "Download the TinyASR voice model in Languages to start dictating."
        }
        return error.localizedDescription
    }
}
