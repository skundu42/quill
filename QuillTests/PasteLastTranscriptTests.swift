import XCTest
@testable import Quill

@MainActor
final class PasteLastTranscriptTests: XCTestCase {
    override func setUp() {
        super.setUp()
        resetSharedAppState()
    }

    override func tearDown() {
        resetSharedAppState()
        super.tearDown()
    }

    func testPasteLastUsesDirectInsertionWithoutRecordingStatsOrHistory() async throws {
        let context = try makeContext()
        defer { context.cleanup() }
        AppState.shared.lastTranscript = "Latest words"
        let statsBefore = context.stats.totalDictations
        let historyBefore = context.history.records.count

        context.controller.pasteLastTranscript()
        await waitUntil { context.insertion.insertedText != nil && AppState.shared.phase == .idle }

        XCTAssertEqual(context.insertion.insertedText, "Latest words")
        XCTAssertEqual(context.insertion.insertedMode, .direct)
        XCTAssertEqual(AppState.shared.lastTranscript, "Latest words")
        XCTAssertEqual(context.stats.totalDictations, statsBefore)
        XCTAssertEqual(context.history.records.count, historyBefore)
        XCTAssertEqual(AppState.shared.phase, .idle)
    }

    func testPasteLastWithoutTranscriptShowsError() throws {
        let context = try makeContext()
        defer { context.cleanup() }

        context.controller.pasteLastTranscript()

        XCTAssertEqual(AppState.shared.phase, .error("No recent transcript to paste."))
        XCTAssertEqual(AppState.shared.lastError, "No recent transcript to paste.")
        XCTAssertNil(context.insertion.insertedText)
    }

    func testPasteLastIsIgnoredWhileDictationIsActive() throws {
        let context = try makeContext()
        defer { context.cleanup() }
        AppState.shared.lastTranscript = "Do not paste yet"
        AppState.shared.phase = .listening

        context.controller.pasteLastTranscript()

        XCTAssertNil(context.insertion.insertedText)
        XCTAssertEqual(AppState.shared.phase, .listening)
    }

    func testPasteTextInsertsTrimmedTextAndRoutesToSandboxWhenActive() async throws {
        let context = try makeContext()
        defer { context.cleanup() }

        // Whitespace-only text is ignored.
        context.controller.pasteText("   \n  ")
        XCTAssertNil(context.insertion.insertedText)

        // With sandbox handler set, pasteText delivers directly to the sandbox.
        var sandboxReceived: String?
        context.controller.setLocalSandboxHandler { sandboxReceived = $0 }
        context.controller.pasteText("  Hello sandbox  ")
        XCTAssertEqual(sandboxReceived, "Hello sandbox")
        XCTAssertNil(context.insertion.insertedText)

        // Clearing sandbox handler restores direct insertion.
        context.controller.setLocalSandboxHandler(nil)
        context.controller.pasteText("  Direct paste  ")
        await waitUntil { context.insertion.insertedText != nil && AppState.shared.phase == .idle }
        XCTAssertEqual(context.insertion.insertedText, "Direct paste")
        XCTAssertEqual(context.insertion.insertedMode, .direct)
        XCTAssertEqual(AppState.shared.phase, .idle)
    }

    func testUnavailableTargetFallbackKeepsTranscriptAndStatsUnchanged() async throws {
        let context = try makeContext()
        defer { context.cleanup() }
        AppState.shared.lastTranscript = "Keep this transcript"
        context.insertion.errorToThrow = TextInsertionError.targetUnavailableCopiedToClipboard
        let totalBefore = context.stats.totalDictations

        context.controller.pasteLastTranscript()
        await waitUntil { AppState.shared.lastError != nil }

        XCTAssertEqual(
            AppState.shared.lastError,
            TextInsertionError.targetUnavailableCopiedToClipboard.localizedDescription
        )
        XCTAssertEqual(AppState.shared.lastTranscript, "Keep this transcript")
        XCTAssertEqual(context.stats.totalDictations, totalBefore)
        XCTAssertTrue(context.history.records.isEmpty)
    }

    func testCancelDuringPasteLastStopsInsertionCleanly() async throws {
        let context = try makeContext()
        defer { context.cleanup() }
        let enteredInsertion = expectation(description: "paste insertion suspended")
        var resume: CheckedContinuation<Void, Never>?
        context.insertion.beforeInsert = {
            await withCheckedContinuation {
                resume = $0
                enteredInsertion.fulfill()
            }
            try Task.checkCancellation()
        }
        AppState.shared.lastTranscript = "Cancelled paste"

        context.controller.pasteLastTranscript()
        await fulfillment(of: [enteredInsertion], timeout: 2)
        XCTAssertEqual(AppState.shared.phase, .inserting)

        XCTAssertTrue(context.controller.cancel())
        resume?.resume()
        await Task.yield()

        XCTAssertNil(context.insertion.insertedText)
        XCTAssertEqual(AppState.shared.phase, .idle)
    }

    func testDictationTargetUnavailableFallbackStillRecordsHistoryAndStats() async throws {
        let sessionStarted = expectation(description: "TinyASR session started")
        let ended = expectation(description: "dictation ended")
        let session = PasteMockTinyASRSession(finalText: "fallback note", finalLanguage: "en")
        let transcriber = PasteMockTinyASRTranscriber(session: session) {
            sessionStarted.fulfill()
        }
        let context = try makeContext(transcriber: transcriber)
        defer { context.cleanup() }
        context.insertion.capturedTarget = TextInsertionTarget(
            processIdentifier: 4242,
            focusedElement: nil,
            pasteEventClassification: nil,
            appName: "Notes",
            bundleIdentifier: "com.apple.Notes"
        )
        context.insertion.errorToThrow = TextInsertionError.targetUnavailableCopiedToClipboard
        context.controller.onDictationEnded = { ended.fulfill() }

        context.controller.start(handsFree: false)
        await fulfillment(of: [sessionStarted], timeout: 2)
        context.audio.emitChunk([Float](repeating: 0.1, count: 1_600))
        context.controller.stop()
        await fulfillment(of: [ended], timeout: 2)

        XCTAssertEqual(AppState.shared.lastTranscript, "Fallback note.")
        XCTAssertEqual(
            AppState.shared.lastError,
            TextInsertionError.targetUnavailableCopiedToClipboard.localizedDescription
        )
        XCTAssertEqual(context.stats.totalDictations, 1)
        XCTAssertEqual(context.history.records.count, 1)
        XCTAssertEqual(context.history.records.first?.formattedText, "Fallback note.")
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
        timeoutIterations: Int = 60,
        condition: @MainActor () -> Bool
    ) async {
        for _ in 0..<timeoutIterations {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }

    private func makeContext(
        transcriber: any TinyASRTranscribing = PasteMockTinyASRTranscriber(
            session: PasteMockTinyASRSession(finalText: "", finalLanguage: "en")
        )
    ) throws -> PasteTestContext {
        let suiteName = "PasteLastTranscriptTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("PasteLastTranscriptTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)

        let preferences = AppPreferences(defaults: defaults)
        let stats = LocalStatsStore(defaults: defaults)
        let history = DictationHistoryStore(fileURL: tempDir.appendingPathComponent("history.json"))
        let modelManager = TinyASRModelManager(rootDirectory: tempDir.appendingPathComponent("models"))
        let audio = PasteMockAudioRecorder()
        let insertion = PasteMockTextInsertionService()
        let controller = DictationController(
            state: .shared,
            preferences: preferences,
            stats: stats,
            history: history,
            modelManager: modelManager,
            transcriber: transcriber,
            audioRecorder: audio,
            insertionService: insertion,
            requestMicrophoneAccess: { true }
        )

        return PasteTestContext(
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
private struct PasteTestContext {
    let suiteName: String
    let defaults: UserDefaults
    let tempDir: URL
    let preferences: AppPreferences
    let stats: LocalStatsStore
    let history: DictationHistoryStore
    let audio: PasteMockAudioRecorder
    let insertion: PasteMockTextInsertionService
    let controller: DictationController

    func cleanup() {
        _ = controller.cancel()
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: tempDir)
    }
}

@MainActor
private final class PasteMockTextInsertionService: TextInsertionServing {
    var capturedTarget: TextInsertionTarget?
    var insertedText: String?
    var insertedMode: InsertionMode?
    var errorToThrow: Error?
    var beforeInsert: (() async throws -> Void)?

    func rememberFrontmostTarget() {}
    func captureTarget() -> TextInsertionTarget? { capturedTarget }

    func insert(_ text: String, mode: InsertionMode, target: TextInsertionTarget?) async throws {
        try await beforeInsert?()
        insertedText = text
        insertedMode = mode
        if let errorToThrow { throw errorToThrow }
    }
}

private final class PasteMockAudioRecorder: AudioRecording, @unchecked Sendable {
    private let lock = NSLock()
    private var chunkHandler: AudioRecorder.ChunkHandler?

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
            chunkHandler = onChunk
        }
        return AudioInputResolution(
            device: AudioInputDevice(deviceID: 1, uid: "mock-mic", name: "Mock Mic"),
            usedFallback: false
        )
    }

    func stop() {
        lock.withLock {
            chunkHandler = nil
        }
    }

    func emitChunk(_ samples: [Float]) {
        let handler = lock.withLock { chunkHandler }
        handler?(samples)
    }
}

private final class PasteMockTinyASRSession: TinyASRSessionHandle, @unchecked Sendable {
    let finalText: String
    let finalLanguage: String

    init(finalText: String, finalLanguage: String) {
        self.finalText = finalText
        self.finalLanguage = finalLanguage
    }

    func pushAudio(_ samples: [Float]) async -> TinyASRStreamEvent? { nil }
    func finish() async throws -> (text: String, languageCode: String) { (finalText, finalLanguage) }
    func cancel() async {}
}

private final class PasteMockTinyASRTranscriber: TinyASRTranscribing, @unchecked Sendable {
    let session: PasteMockTinyASRSession
    let onStart: (@Sendable () -> Void)?

    init(session: PasteMockTinyASRSession, onStart: (@Sendable () -> Void)? = nil) {
        self.session = session
        self.onStart = onStart
    }

    func startSession(config: TinyASRSessionConfig) async throws -> any TinyASRSessionHandle {
        onStart?()
        return session
    }

    func preloadDefaultModel() async {}
    func unloadModels() async {}
}
