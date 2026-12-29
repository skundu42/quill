import XCTest
@testable import Quill

@MainActor
final class DictationControllerTests: XCTestCase {
    override func setUp() {
        super.setUp()
        resetSharedAppState()
    }

    override func tearDown() {
        resetSharedAppState()
        super.tearDown()
    }

    func testLiveStreamingPartialsStopSecondPassFormattingInsertionHistoryAndStats() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let partialDelivered = expectation(description: "partial audio pushed")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(
            streamEvents: [
                .partial(committed: "Let's meet", open: "friday", tail: "no wait"),
            ],
            finalResult: ("so um let's meet friday, no wait, thursday at three pm", "en"),
            onPush: { _ in partialDelivered.fulfill() }
        )
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        context.preferences.addDictionaryTerm("TinyASR")
        context.preferences.addSnippet(cue: "my link", expansion: "https://example.com")
        context.insertion.capturedTarget = TextInsertionTarget(
            processIdentifier: 5001,
            focusedElement: nil,
            pasteEventClassification: nil,
            appName: "Slack",
            bundleIdentifier: "com.tinyspeck.slackmacgap"
        )
        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        // Start dictation and verify session config biasing includes dictionary & snippets.
        context.controller.start(handsFree: false)
        await fulfillment(of: [sessionStarted], timeout: 2)
        XCTAssertEqual(AppState.shared.phase, .listening)
        XCTAssertEqual(transcriber.lastConfig?.contextTitle, "Slack")
        XCTAssertTrue(transcriber.lastConfig?.contextDescription.contains("TinyASR") ?? false)
        XCTAssertTrue(transcriber.lastConfig?.contextDescription.contains("my link") ?? false)

        // Emit audio chunk and verify live streaming partials update AppState.
        context.audio.emitChunk([Float](repeating: 0.15, count: 1_600))
        await fulfillment(of: [partialDelivered], timeout: 2)
        await waitUntil { AppState.shared.interimTranscript == "friday no wait" }
        XCTAssertEqual(AppState.shared.committedTranscript, "Let's meet")
        XCTAssertEqual(AppState.shared.interimTranscript, "friday no wait")

        // Stop dictation: second pass + TranscriptFormatter + insertion + stats + history.
        context.controller.stop()
        await fulfillment(of: [dictationEnded], timeout: 2)

        let expected = "Let's meet Thursday at 3 PM."
        XCTAssertEqual(context.insertion.insertedText, expected)
        XCTAssertEqual(context.insertion.insertedMode, .direct)
        XCTAssertEqual(AppState.shared.lastTranscript, expected)
        XCTAssertEqual(AppState.shared.lastRawTranscript, "so um let's meet friday, no wait, thursday at three pm")
        XCTAssertEqual(AppState.shared.lastDetectedLanguage, "en")
        XCTAssertEqual(AppState.shared.phase, .inserted(expected))
        XCTAssertEqual(AppState.shared.committedTranscript, "")
        XCTAssertEqual(AppState.shared.interimTranscript, "")

        XCTAssertEqual(context.stats.totalDictations, 1)
        XCTAssertEqual(context.stats.totalWords, 6)
        XCTAssertEqual(context.history.records.count, 1)
        XCTAssertEqual(context.history.records[0].formattedText, expected)
        XCTAssertEqual(context.history.records[0].targetAppName, "Slack")
        XCTAssertEqual(context.history.records[0].targetAppBundleID, "com.tinyspeck.slackmacgap")
        XCTAssertEqual(context.history.records[0].languageCode, "en")
        XCTAssertEqual(context.history.records[0].style, .clean)
    }

    func testPrivateModeRecordsStatsAndInsertsButSkipsHistory() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(finalResult: ("confidential update", "en"))
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        context.preferences.saveHistory = true
        context.preferences.privateMode = true
        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        context.controller.start(handsFree: true)
        await fulfillment(of: [sessionStarted], timeout: 2)
        XCTAssertTrue(AppState.shared.isHandsFreeLocked)

        context.controller.stop()
        await fulfillment(of: [dictationEnded], timeout: 2)

        XCTAssertEqual(context.insertion.insertedText, "Confidential update.")
        XCTAssertEqual(context.stats.totalDictations, 1)
        XCTAssertTrue(context.history.records.isEmpty, "Private mode must not save dictation history")
    }

    func testLocalSandboxHandlerReceivesFormattedTextDirectlyWithoutExternalInsertion() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(
            finalResult: ("um hello from the onboarding sandbox", "en")
        )
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        var deliveredToSandbox: String?
        context.controller.setLocalSandboxHandler { deliveredToSandbox = $0 }
        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        context.controller.start(handsFree: false)
        await fulfillment(of: [sessionStarted], timeout: 2)
        XCTAssertEqual(AppState.shared.activeTargetAppName, "Quill Sandbox")

        context.controller.stop()
        await fulfillment(of: [dictationEnded], timeout: 2)

        XCTAssertEqual(deliveredToSandbox, "Hello from the onboarding sandbox.")
        XCTAssertNil(context.insertion.insertedText)
        XCTAssertEqual(AppState.shared.phase, .inserted("Hello from the onboarding sandbox."))
    }

    func testSilentOrEmptyTranscriptReturnsCleanlyToIdleWithoutInserting() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(finalResult: ("   ", "en"))
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        context.controller.start(handsFree: false)
        await fulfillment(of: [sessionStarted], timeout: 2)
        context.controller.stop()
        await fulfillment(of: [dictationEnded], timeout: 2)

        XCTAssertEqual(AppState.shared.phase, .idle)
        XCTAssertNil(context.insertion.insertedText)
        XCTAssertEqual(context.stats.totalDictations, 0)
        XCTAssertTrue(context.history.records.isEmpty)
    }

    func testLiveDetectedLanguageUpdatesBadgeAndResetsStaleLanguageOnStart() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let partialDelivered = expectation(description: "partial with detected language delivered")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(
            streamEvents: [
                .partial(committed: "", open: "नमस्ते", tail: "", detectedLanguage: "hi"),
            ],
            finalResult: ("नमस्ते दुनिया", "hi"),
            onPush: { _ in partialDelivered.fulfill() }
        )
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        // Simulate stale detected language from a prior English dictation.
        AppState.shared.lastDetectedLanguage = "en"
        context.preferences.languageCode = ""
        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        context.controller.start(handsFree: false)
        XCTAssertEqual(AppState.shared.lastDetectedLanguage, "", "Starting a new session should clear stale language badge")
        await fulfillment(of: [sessionStarted], timeout: 2)

        context.audio.emitChunk([Float](repeating: 0.15, count: 1_600))
        await fulfillment(of: [partialDelivered], timeout: 2)
        await waitUntil { AppState.shared.lastDetectedLanguage == "hi" }
        XCTAssertEqual(AppState.shared.lastDetectedLanguage, "hi")

        context.controller.stop()
        await fulfillment(of: [dictationEnded], timeout: 2)
        XCTAssertEqual(AppState.shared.lastDetectedLanguage, "hi")
    }

    func testCancelCancelsActiveSessionStopsRecorderAndReturnsToIdle() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let sessionCancelled = expectation(description: "TinyASR session cancelled")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(
            finalResult: ("should never finish", "en"),
            onCancel: { sessionCancelled.fulfill() }
        )
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        // Cancelling while idle returns false.
        XCTAssertFalse(context.controller.cancel())

        context.controller.start(handsFree: true)
        await fulfillment(of: [sessionStarted], timeout: 2)
        await waitUntil { context.audio.didStart }

        XCTAssertTrue(context.controller.cancel())
        await fulfillment(of: [sessionCancelled, dictationEnded], timeout: 2)

        XCTAssertEqual(AppState.shared.phase, .idle)
        XCTAssertFalse(AppState.shared.isHandsFreeLocked)
        XCTAssertEqual(AppState.shared.interimTranscript, "")
        XCTAssertEqual(AppState.shared.committedTranscript, "")
        XCTAssertTrue(context.audio.didStop)
        XCTAssertNil(context.insertion.insertedText)
        XCTAssertEqual(context.stats.totalDictations, 0)
    }

    func testAppAwareDeveloperStyleAppliedForCodeEditors() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let dictationEnded = expectation(description: "dictation ended")

        let mockSession = MockTinyASRSession(
            finalResult: ("open main dot swift and run git commit dash m fix", "en")
        )
        let transcriber = MockTinyASRTranscriber(session: mockSession) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }

        context.insertion.capturedTarget = TextInsertionTarget(
            processIdentifier: 7001,
            focusedElement: nil,
            pasteEventClassification: nil,
            appName: "VS Code",
            bundleIdentifier: "com.microsoft.VSCode"
        )
        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        context.controller.start(handsFree: false)
        await fulfillment(of: [sessionStarted], timeout: 2)
        context.controller.stop()
        await fulfillment(of: [dictationEnded], timeout: 2)

        XCTAssertEqual(context.insertion.insertedText, "Open main.swift and run git commit -m fix")
        XCTAssertEqual(context.history.records.first?.style, .developer)
    }

    func testDeniedMicrophoneAccessTransitionsToErrorPhase() async throws {
        let dictationEnded = expectation(description: "dictation ended on mic denial")
        let transcriber = MockTinyASRTranscriber(
            session: MockTinyASRSession(finalResult: ("unused", "en"))
        )
        let context = try makeContext(transcriber: transcriber, microphoneAllowed: false)
        defer { context.cleanup() }
        context.controller.onDictationEnded = { dictationEnded.fulfill() }

        context.controller.start(handsFree: false)
        await fulfillment(of: [dictationEnded], timeout: 2)

        if case .error(let message) = AppState.shared.phase {
            XCTAssertFalse(message.isEmpty)
        } else {
            XCTFail("Expected .error phase when microphone permission is denied, got \(AppState.shared.phase)")
        }
        XCTAssertFalse(context.audio.didStart)
    }

    // MARK: - Helpers

    private func resetSharedAppState() {
        AppState.shared.phase = .idle
        AppState.shared.interimTranscript = ""
        AppState.shared.committedTranscript = ""
        AppState.shared.lastTranscript = ""
        AppState.shared.lastRawTranscript = ""
        AppState.shared.lastDetectedLanguage = ""
        AppState.shared.activeTargetAppName = ""
        AppState.shared.activeTargetBundleID = ""
        AppState.shared.isHandsFreeLocked = false
        AppState.shared.lastError = nil
        AppState.shared.audioLevel = 0
    }

    private func waitUntil(
        timeoutIterations: Int = 80,
        condition: @MainActor () -> Bool
    ) async {
        for _ in 0..<timeoutIterations {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func makeContext(
        transcriber: MockTinyASRTranscriber,
        microphoneAllowed: Bool = true
    ) throws -> ControllerTestContext {
        let suiteName = "DictationControllerTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DictationControllerTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let preferences = AppPreferences(defaults: defaults)
        let stats = LocalStatsStore(defaults: defaults)
        let history = DictationHistoryStore(fileURL: tempDir.appendingPathComponent("history.json"))
        let modelManager = TinyASRModelManager(rootDirectory: tempDir.appendingPathComponent("models"))
        let audio = MockAudioRecorder()
        let insertion = MockTextInsertionService()
        let controller = DictationController(
            state: .shared,
            preferences: preferences,
            stats: stats,
            history: history,
            modelManager: modelManager,
            transcriber: transcriber,
            audioRecorder: audio,
            insertionService: insertion,
            requestMicrophoneAccess: { microphoneAllowed }
        )

        return ControllerTestContext(
            suiteName: suiteName,
            defaults: defaults,
            tempDir: tempDir,
            preferences: preferences,
            stats: stats,
            history: history,
            audio: audio,
            insertion: insertion,
            controller: controller
        )
    }
}

@MainActor
private struct ControllerTestContext {
    let suiteName: String
    let defaults: UserDefaults
    let tempDir: URL
    let preferences: AppPreferences
    let stats: LocalStatsStore
    let history: DictationHistoryStore
    let audio: MockAudioRecorder
    let insertion: MockTextInsertionService
    let controller: DictationController

    func cleanup() {
        _ = controller.cancel()
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: tempDir)
    }
}

@MainActor
private final class MockTextInsertionService: TextInsertionServing {
    var capturedTarget: TextInsertionTarget?
    var insertedText: String?
    var insertedMode: InsertionMode?
    var errorToThrow: Error?

    func rememberFrontmostTarget() {}
    func captureTarget() -> TextInsertionTarget? { capturedTarget }

    func insert(_ text: String, mode: InsertionMode, target: TextInsertionTarget?) async throws {
        insertedText = text
        insertedMode = mode
        if let errorToThrow { throw errorToThrow }
    }
}

private final class MockAudioRecorder: AudioRecording, @unchecked Sendable {
    private let lock = NSLock()
    private var chunkHandler: AudioRecorder.ChunkHandler?
    private var levelHandler: AudioRecorder.LevelHandler?
    private var _didStart = false
    private var _didStop = false

    var didStart: Bool { lock.withLock { _didStart } }
    var didStop: Bool { lock.withLock { _didStop } }

    func prewarm(microphone: MicrophonePreference?) throws -> AudioInputResolution {
        AudioInputResolution(
            device: AudioInputDevice(deviceID: 1, uid: "mock-mic", name: "Mock Mic"),
            usedFallback: false
        )
    }

    func start(
        microphone: MicrophonePreference?,
        onChunk: @escaping AudioRecorder.ChunkHandler,
        onLevel: @escaping AudioRecorder.LevelHandler,
        onError: @escaping AudioRecorder.ErrorHandler
    ) throws -> AudioInputResolution {
        lock.withLock {
            _didStart = true
            chunkHandler = onChunk
            levelHandler = onLevel
        }
        return AudioInputResolution(
            device: AudioInputDevice(deviceID: 1, uid: "mock-mic", name: "Mock Mic"),
            usedFallback: false
        )
    }

    func stop() {
        lock.withLock {
            _didStop = true
            chunkHandler = nil
            levelHandler = nil
        }
    }

    func emitChunk(_ samples: [Float]) {
        let handler = lock.withLock { chunkHandler }
        handler?(samples)
    }

    func emitLevel(_ level: Double) {
        let handler = lock.withLock { levelHandler }
        handler?(level)
    }
}

private final class MockTinyASRSession: TinyASRSessionHandle, @unchecked Sendable {
    private let lock = NSLock()
    private var events: [TinyASRStreamEvent]
    private let finalResult: (text: String, languageCode: String)
    private let onPush: (@Sendable ([Float]) -> Void)?
    private let onCancel: (@Sendable () -> Void)?

    init(
        streamEvents: [TinyASRStreamEvent] = [],
        finalResult: (text: String, languageCode: String),
        onPush: (@Sendable ([Float]) -> Void)? = nil,
        onCancel: (@Sendable () -> Void)? = nil
    ) {
        self.events = streamEvents
        self.finalResult = finalResult
        self.onPush = onPush
        self.onCancel = onCancel
    }

    func pushAudio(_ samples: [Float]) async -> TinyASRStreamEvent? {
        let next = lock.withLock { () -> TinyASRStreamEvent? in
            events.isEmpty ? nil : events.removeFirst()
        }
        onPush?(samples)
        return next
    }

    func finish() async throws -> (text: String, languageCode: String) {
        finalResult
    }

    func cancel() async {
        onCancel?()
    }
}

private final class MockTinyASRTranscriber: TinyASRTranscribing, @unchecked Sendable {
    private let lock = NSLock()
    private let session: MockTinyASRSession
    private let onStart: (@Sendable () -> Void)?
    private var _lastConfig: TinyASRSessionConfig?

    var lastConfig: TinyASRSessionConfig? { lock.withLock { _lastConfig } }

    init(session: MockTinyASRSession, onStart: (@Sendable () -> Void)? = nil) {
        self.session = session
        self.onStart = onStart
    }

    func startSession(config: TinyASRSessionConfig) async throws -> any TinyASRSessionHandle {
        lock.withLock { _lastConfig = config }
        onStart?()
        return session
    }

    func preloadDefaultModel() async {}
    func unloadModels() async {}
}
