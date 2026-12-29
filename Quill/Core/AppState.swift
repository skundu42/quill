import Foundation

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published var phase: DictationPhase = .idle
    @Published var interimTranscript = ""
    @Published var committedTranscript = ""
    @Published var lastTranscript = ""
    @Published var lastRawTranscript = ""
    @Published var lastDetectedLanguage = ""
    @Published var activeTargetAppName = ""
    @Published var activeTargetBundleID = ""
    @Published var isHandsFreeLocked = false
    @Published var lastError: String?
    @Published var audioLevel = 0.0

    private init() {}

    func resetTranscript() {
        interimTranscript = ""
        committedTranscript = ""
        lastError = nil
        audioLevel = 0
        isHandsFreeLocked = false
    }
}
