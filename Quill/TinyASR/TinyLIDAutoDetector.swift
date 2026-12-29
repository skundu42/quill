import Foundation

/// Evaluation of a single TinyLID prediction pass over extracted speech.
struct TinyLIDEvaluation: Equatable, Sendable {
    /// Best candidate language code from the user's installed packs (canonical catalog/pack code).
    let bestInstalledLanguage: String?
    /// Individual restricted probability of `bestInstalledLanguage` (0...1).
    let bestInstalledIndividualProbability: Float
    /// Combined restricted probability of `bestInstalledLanguage` plus any installed close/sister languages (0...1).
    let bestInstalledGroupProbability: Float
    /// Restricted probability of the currently active session language (0...1).
    let currentLanguageIndividualProbability: Float
    /// Combined restricted probability of the currently active session language's sister group (0...1).
    let currentLanguageGroupProbability: Float
    /// Whether `bestInstalledLanguage` belongs to the same close-language sister group as `currentLanguageCode`.
    let isSameSisterGroupAsCurrent: Bool
    /// When the speaker clearly spoke a language that is NOT in any installed pack, its TinyLID code and raw group probability.
    let uninstalledLanguageCode: String?
    let uninstalledGroupProbability: Float
}

/// Decision returned by `TinyLIDSessionState` after a live or final TinyLID check.
enum TinyLIDAction: Equatable, Sendable {
    case none
    case confirmCurrent(languageCode: String, confidence: Float)
    case switchLanguage(languageCode: String, confidence: Float, rememberAsLastDetected: Bool)
    case uninstalledLanguage(languageCode: String, confidence: Float)
}

/// Speech-gated, sister-aware language auto-detection logic for TinyLID.
///
/// Mirrors Telegram's reference `web/index.html` auto-detect behavior (speech-only windows,
/// sliding confidence thresholds, non-locking override on longer speech, and `LID_MOVE = 0.40`
/// final fallback) while fixing multi-language pack sister splitting (e.g., Hindi/Urdu/Marathi,
/// Bengali/Assamese, Tamil/Telugu/Kannada/Malayalam) and quiet-mic Silero VAD drop-offs.
enum TinyLIDAutoDetector {
    static let sampleRate = 16_000
    /// TinyLID only reads the first 30 seconds of speech.
    static let maxLIDSamples = 16_000 * 30
    /// Keep up to 60 seconds of raw audio so late language switches replay the full dictation cleanly.
    static let maxReplayBufferSamples = 16_000 * 60
    /// Poll speech duration at most every 300 ms of incoming raw audio while waiting for the next step.
    static let speechPollIntervalSamples = 4_800

    /// Live checks keyed by *actual speech duration* (pauses excluded), matching Telegram's `LID_AT`.
    static let liveCheckSchedule: [(minSpeechSamples: Int, minConfidence: Float)] = [
        (16_000, 0.85),   // 1.0 s speech
        (32_000, 0.75),   // 2.0 s speech
        (80_000, 0.60),   // 5.0 s speech
        (160_000, 0.60),  // 10.0 s speech
        (320_000, 0.60),  // 20.0 s speech
    ]

    /// A confirmed language only switches on a later check when TinyLID is clearly surer.
    static let confirmedOverrideConfidence: Float = 0.80
    /// Minimum speech duration for the final check at Stop (0.5 s).
    static let finalMinimumSpeechSamples = 8_000
    /// Fallback minimum energy-gated speech duration at Stop when Silero VAD missed soft speech (0.25 s).
    static let finalEnergyFallbackMinimumSamples = 4_000
    /// Confident final-check threshold (saves as last detected language).
    static let finalSureConfidence: Float = 0.60
    /// Telegram's empirical `LID_MOVE` threshold for short/unsure utterances at Stop.
    static let finalMoveConfidence: Float = 0.40
    /// Within the same sister group (e.g., hi <-> ur or ru <-> uk), require clear dominance to avoid flip-flopping.
    static let sameSisterSwitchRatio: Float = 1.35
    static let sameSisterMinimumIndividualProbability: Float = 0.45
    /// Tie margin inside a sister group where current language or system locale breaks near-ties.
    static let sisterTieMargin: Float = 0.04
    /// Thresholds for reporting an uninstalled spoken language instead of emitting wrong-language gibberish.
    static let uninstalledRawGroupThreshold: Float = 0.85
    static let uninstalledInstalledCeiling: Float = 0.12

    /// Close-language sister groups matching the embedded groups in `tinylid.bin`.
    static let sisterGroups: [Set<String>] = [
        ["hi", "ur", "mr", "ne"],
        ["bn", "as"],
        ["ta", "te", "kn", "ml"],
        ["ru", "uk", "be"],
        ["hr", "bs", "sr"],
        ["id", "ms"],
        ["cs", "sk"],
        ["da", "no"],
        ["bg", "mk"],
        ["zh", "yue"],
        ["th", "lo"],
        ["tr", "az", "tk"],
        ["fa", "tg"],
        ["kk", "ky"],
        ["tt", "ba"],
        ["ku-sorani", "ku-kurmanji"],
    ]

    /// Normalizes a TinyASR / TinyLID / BCP-47 language code to its TinyLID base key.
    static func normalizedLIDKey(for rawCode: String) -> String {
        let trimmed = rawCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return "" }
        switch trimmed {
        case "ckb", "ku-sorani", "ku_sorani":
            return "ku-sorani"
        case "kmr", "ku-kurmanji", "ku_kurmanji":
            return "ku-kurmanji"
        case "nb", "nn", "no-bokmål", "no-bokmal", "no-nynorsk":
            return "no"
        default:
            return trimmed
                .split(whereSeparator: { $0 == "-" || $0 == "_" })
                .first
                .map(String.init) ?? trimmed
        }
    }

    /// Returns the sister-group identifier for a normalized LID key (languages in the same sister group share an ID).
    static func sisterGroupKey(for rawCode: String) -> String {
        let key = normalizedLIDKey(for: rawCode)
        for (index, group) in sisterGroups.enumerated() where group.contains(key) {
            return "group-\(index)"
        }
        return "solo-\(key)"
    }

    /// Deduplicates candidate language codes across installed packs by distinct spoken TinyLID class.
    ///
    /// Script/dialect variants of the same spoken language (e.g., `hi` + `hi-Deva`, `zh-Hans` + `zh-Hant`,
    /// `ar` + 11 Arabic dialects) collapse to their primary code so single-language packs don't falsely
    /// trigger auto-detect and `tinylid_restrict` receives a clean candidate list.
    static func deduplicatedCandidates(installedPackIDs: Set<String>) -> [String] {
        var candidates: [String] = []
        var seenKeys = Set<String>()

        for pack in TinyASRCatalog.packs where installedPackIDs.contains(pack.id) {
            for code in pack.languageCodes {
                let lidKey = normalizedLIDKey(for: code)
                guard !lidKey.isEmpty else { continue }
                if seenKeys.insert(lidKey).inserted {
                    candidates.append(code)
                }
            }
        }
        return candidates
    }

    /// Adaptive noise-floor speech extractor matching Telegram's `web/index.html` `speechOnly(a)`.
    ///
    /// Keeps 30 ms frames louder than `max(noiseFloor + 12 dB, -55 dBFS)` with ±210 ms padding.
    /// Used as a fallback when Silero VAD's fixed `0.5` threshold drops quiet or short speech.
    static func extractSpeechByEnergy(_ audio: [Float]) -> [Float] {
        let hop = 480 // 30 ms at 16 kHz
        let frameCount = audio.count / hop
        guard frameCount > 0 else { return [] }

        var dbValues = [Float](repeating: -120, count: frameCount)
        for frame in 0..<frameCount {
            let start = frame * hop
            let end = start + hop
            var energy: Float = 0
            for index in start..<end {
                let sample = audio[index]
                energy += sample * sample
            }
            let meanSquare = energy / Float(hop)
            dbValues[frame] = 10 * log10f(meanSquare + 1e-12)
        }

        let sortedDB = dbValues.sorted()
        let floorIndex = min(max(Int(Float(frameCount) * 0.10), 0), frameCount - 1)
        let noiseFloor = sortedDB[floorIndex]
        let threshold = max(noiseFloor + 12.0, -55.0)
        let padFrames = 7 // ~210 ms

        var keep = [Bool](repeating: false, count: frameCount)
        var keptCount = 0
        for frame in 0..<frameCount where dbValues[frame] > threshold {
            let lo = max(0, frame - padFrames)
            let hi = min(frameCount - 1, frame + padFrames)
            for idx in lo...hi where !keep[idx] {
                keep[idx] = true
                keptCount += 1
            }
        }

        guard keptCount > 0 else { return [] }
        var output: [Float] = []
        output.reserveCapacity(keptCount * hop)
        for frame in 0..<frameCount where keep[frame] {
            let start = frame * hop
            output.append(contentsOf: audio[start..<(start + hop)])
        }
        return output
    }

    /// Evaluates raw and restricted TinyLID probability vectors to pick the best installed language
    /// (combining sister-group mass for cross-group switching) and detect clearly uninstalled languages.
    static func evaluate(
        modelLanguages: [String],
        rawProbs: [Float],
        restrictedProbs: [Float],
        installedCandidates: [String],
        currentLanguageCode: String,
        preferredLocaleCodes: [String] = []
    ) -> TinyLIDEvaluation {
        let count = min(modelLanguages.count, min(rawProbs.count, restrictedProbs.count))
        guard count > 0, !installedCandidates.isEmpty else {
            return TinyLIDEvaluation(
                bestInstalledLanguage: nil,
                bestInstalledIndividualProbability: 0,
                bestInstalledGroupProbability: 0,
                currentLanguageIndividualProbability: 0,
                currentLanguageGroupProbability: 0,
                isSameSisterGroupAsCurrent: false,
                uninstalledLanguageCode: nil,
                uninstalledGroupProbability: 0
            )
        }

        // Map normalized LID key -> (candidateCode, orderIndex)
        var candidateByLIDKey: [String: (code: String, order: Int)] = [:]
        for (order, candidate) in installedCandidates.enumerated() {
            let key = normalizedLIDKey(for: candidate)
            if !key.isEmpty, candidateByLIDKey[key] == nil {
                candidateByLIDKey[key] = (candidate, order)
            }
        }

        let currentKey = normalizedLIDKey(for: currentLanguageCode)
        let currentGroup = sisterGroupKey(for: currentLanguageCode)
        let localeKeyOrder = preferredLocaleCodes.map { normalizedLIDKey(for: $0) }

        struct CandidateScore {
            let lidKey: String
            let candidateCode: String
            let order: Int
            let probability: Float
        }

        var installedByGroup: [String: [CandidateScore]] = [:]
        var currentIndividualProb: Float = 0

        for index in 0..<count {
            let modelLang = modelLanguages[index]
            let lower = modelLang.lowercased()
            if lower == "other" || lower == "nospeech" { continue }

            let lidKey = normalizedLIDKey(for: modelLang)
            guard let matched = candidateByLIDKey[lidKey] else { continue }
            let prob = restrictedProbs[index]
            let group = sisterGroupKey(for: lidKey)
            installedByGroup[group, default: []].append(
                CandidateScore(
                    lidKey: lidKey,
                    candidateCode: matched.code,
                    order: matched.order,
                    probability: prob
                )
            )
            if lidKey == currentKey {
                currentIndividualProb += prob
            }
        }

        let currentGroupProb: Float = installedByGroup[currentGroup]?.reduce(0) { $0 + $1.probability } ?? 0

        // Choose the winning sister group by total restricted probability.
        var winningGroupKey: String?
        var winningGroupProb: Float = -1
        var winningMembers: [CandidateScore] = []

        for (groupKey, members) in installedByGroup {
            let total = members.reduce(0) { $0 + $1.probability }
            let shouldReplace: Bool
            if total > winningGroupProb + 1e-6 {
                shouldReplace = true
            } else if abs(total - winningGroupProb) <= 1e-6 {
                // Deterministic tie-break: prefer current group, then lowest catalog order.
                if groupKey == currentGroup {
                    shouldReplace = true
                } else if winningGroupKey == currentGroup {
                    shouldReplace = false
                } else {
                    let minOrder = members.map(\.order).min() ?? Int.max
                    let bestOrder = winningMembers.map(\.order).min() ?? Int.max
                    shouldReplace = minOrder < bestOrder
                }
            } else {
                shouldReplace = false
            }

            if shouldReplace {
                winningGroupKey = groupKey
                winningGroupProb = total
                winningMembers = members
            }
        }

        // Choose the winning language inside the winning group.
        var bestCandidate: CandidateScore?
        if !winningMembers.isEmpty {
            let maxProb = winningMembers.map(\.probability).max() ?? 0
            let contenders = winningMembers.filter { maxProb - $0.probability <= sisterTieMargin }
            if contenders.count == 1 {
                bestCandidate = contenders[0]
            } else if let currentMatch = contenders.first(where: { $0.lidKey == currentKey }) {
                bestCandidate = currentMatch
            } else if let localeMatch = contenders
                .compactMap({ member -> (CandidateScore, Int)? in
                    guard let rank = localeKeyOrder.firstIndex(of: member.lidKey) else { return nil }
                    return (member, rank)
                })
                .min(by: { $0.1 < $1.1 })?.0 {
                bestCandidate = localeMatch
            } else {
                bestCandidate = contenders.min(by: { a, b in
                    if abs(a.probability - b.probability) > 1e-6 {
                        return a.probability > b.probability
                    }
                    return a.order < b.order
                })
            }
        }

        // Check raw unrestricted probabilities for a clearly spoken uninstalled language.
        var uninstalledByGroup: [String: (bestCode: String, bestProb: Float, groupProb: Float)] = [:]
        for index in 0..<count {
            let modelLang = modelLanguages[index]
            let lower = modelLang.lowercased()
            if lower == "other" || lower == "nospeech" { continue }

            let lidKey = normalizedLIDKey(for: modelLang)
            if candidateByLIDKey[lidKey] != nil { continue }
            let group = sisterGroupKey(for: lidKey)
            // Skip if any sister in this group is already installed (that's handled by installed packs).
            if installedByGroup[group] != nil { continue }

            let rawP = rawProbs[index]
            var entry = uninstalledByGroup[group] ?? (bestCode: modelLang, bestProb: -1, groupProb: 0)
            entry.groupProb += rawP
            if rawP > entry.bestProb {
                entry.bestCode = modelLang
                entry.bestProb = rawP
            }
            uninstalledByGroup[group] = entry
        }

        let topUninstalled = uninstalledByGroup.values.max(by: { $0.groupProb < $1.groupProb })
        let uninstalledCode: String?
        let uninstalledProb: Float
        if let topUninstalled,
           topUninstalled.groupProb >= uninstalledRawGroupThreshold,
           max(winningGroupProb, 0) < uninstalledInstalledCeiling {
            uninstalledCode = topUninstalled.bestCode
            uninstalledProb = topUninstalled.groupProb
        } else {
            uninstalledCode = nil
            uninstalledProb = 0
        }

        return TinyLIDEvaluation(
            bestInstalledLanguage: bestCandidate?.candidateCode,
            bestInstalledIndividualProbability: bestCandidate?.probability ?? 0,
            bestInstalledGroupProbability: max(winningGroupProb, 0),
            currentLanguageIndividualProbability: currentIndividualProb,
            currentLanguageGroupProbability: currentGroupProb,
            isSameSisterGroupAsCurrent: winningGroupKey == currentGroup,
            uninstalledLanguageCode: uninstalledCode,
            uninstalledGroupProbability: uninstalledProb
        )
    }
}

/// Stateful per-recording scheduler & decision tracker for TinyLID auto-detection.
struct TinyLIDSessionState: Sendable {
    private(set) var nextCheckStep = 0
    private(set) var languageConfirmed = false
    private(set) var lastPolledRawSamples = 0

    init() {}

    /// Returns true when enough raw audio has arrived to justify checking extracted speech duration.
    mutating func shouldPollSpeech(bufferedRawSamples: Int) -> Bool {
        guard nextCheckStep < TinyLIDAutoDetector.liveCheckSchedule.count else { return false }
        let neededSpeech = TinyLIDAutoDetector.liveCheckSchedule[nextCheckStep].minSpeechSamples
        guard bufferedRawSamples >= neededSpeech else { return false }
        guard lastPolledRawSamples == 0
                || bufferedRawSamples - lastPolledRawSamples >= TinyLIDAutoDetector.speechPollIntervalSamples else {
            return false
        }
        lastPolledRawSamples = bufferedRawSamples
        return true
    }

    /// If `speechSamples` has reached the next scheduled speech-duration milestone, advances the step
    /// counter and returns the required confidence threshold for this live check.
    mutating func consumeReadyLiveThreshold(speechSamples: Int) -> Float? {
        guard nextCheckStep < TinyLIDAutoDetector.liveCheckSchedule.count else { return nil }
        guard speechSamples >= TinyLIDAutoDetector.liveCheckSchedule[nextCheckStep].minSpeechSamples else {
            return nil
        }

        var selectedConfidence = TinyLIDAutoDetector.liveCheckSchedule[nextCheckStep].minConfidence
        while nextCheckStep < TinyLIDAutoDetector.liveCheckSchedule.count,
              speechSamples >= TinyLIDAutoDetector.liveCheckSchedule[nextCheckStep].minSpeechSamples {
            selectedConfidence = TinyLIDAutoDetector.liveCheckSchedule[nextCheckStep].minConfidence
            nextCheckStep += 1
        }
        return selectedConfidence
    }

    /// Decides what action to take from a live check during recording.
    mutating func decideLive(
        evaluation: TinyLIDEvaluation,
        currentLanguageCode: String,
        minConfidence: Float
    ) -> TinyLIDAction {
        guard let best = evaluation.bestInstalledLanguage else {
            return .none
        }

        let currentKey = TinyLIDAutoDetector.normalizedLIDKey(for: currentLanguageCode)
        let bestKey = TinyLIDAutoDetector.normalizedLIDKey(for: best)

        if bestKey == currentKey {
            if evaluation.bestInstalledGroupProbability >= minConfidence {
                languageConfirmed = true
                return .confirmCurrent(
                    languageCode: best,
                    confidence: evaluation.bestInstalledGroupProbability
                )
            }
            return .none
        }

        if evaluation.isSameSisterGroupAsCurrent {
            // Switching between close sisters (e.g. hi <-> ur, ru <-> uk): require clear individual dominance.
            let required = max(minConfidence, TinyLIDAutoDetector.sameSisterMinimumIndividualProbability)
            let overrideRequired = languageConfirmed
                ? max(required, TinyLIDAutoDetector.confirmedOverrideConfidence)
                : required
            let individual = evaluation.bestInstalledIndividualProbability
            let ratioOK = individual >= evaluation.currentLanguageIndividualProbability * TinyLIDAutoDetector.sameSisterSwitchRatio
            guard individual >= overrideRequired, ratioOK else {
                return .none
            }
            languageConfirmed = true
            return .switchLanguage(languageCode: best, confidence: individual, rememberAsLastDetected: true)
        }

        // Cross-group switch (e.g. en -> hi, en -> bn, hi -> en): use combined sister-group probability.
        let confidence = evaluation.bestInstalledGroupProbability
        let required = languageConfirmed
            ? max(minConfidence, TinyLIDAutoDetector.confirmedOverrideConfidence)
            : minConfidence
        guard confidence >= required else {
            return .none
        }

        languageConfirmed = true
        return .switchLanguage(languageCode: best, confidence: confidence, rememberAsLastDetected: true)
    }

    /// Decides what action to take on the full recording at `finish()`.
    mutating func decideFinal(
        evaluation: TinyLIDEvaluation,
        currentLanguageCode: String
    ) -> TinyLIDAction {
        // If the speaker clearly spoke a language whose pack isn't installed, report it instead of gibberish.
        if let uninstalled = evaluation.uninstalledLanguageCode {
            return .uninstalledLanguage(
                languageCode: uninstalled,
                confidence: evaluation.uninstalledGroupProbability
            )
        }

        guard let best = evaluation.bestInstalledLanguage else {
            return .none
        }

        let currentKey = TinyLIDAutoDetector.normalizedLIDKey(for: currentLanguageCode)
        let bestKey = TinyLIDAutoDetector.normalizedLIDKey(for: best)

        if bestKey == currentKey {
            if evaluation.bestInstalledGroupProbability >= TinyLIDAutoDetector.finalSureConfidence {
                languageConfirmed = true
                return .confirmCurrent(
                    languageCode: best,
                    confidence: evaluation.bestInstalledGroupProbability
                )
            }
            return .none
        }

        if evaluation.isSameSisterGroupAsCurrent {
            let individual = evaluation.bestInstalledIndividualProbability
            let ratioOK = individual >= evaluation.currentLanguageIndividualProbability * TinyLIDAutoDetector.sameSisterSwitchRatio
            let required = languageConfirmed
                ? TinyLIDAutoDetector.confirmedOverrideConfidence
                : TinyLIDAutoDetector.sameSisterMinimumIndividualProbability
            guard individual >= required, ratioOK else {
                return .none
            }
            let sure = individual >= TinyLIDAutoDetector.finalSureConfidence
            if sure { languageConfirmed = true }
            return .switchLanguage(languageCode: best, confidence: individual, rememberAsLastDetected: sure)
        }

        let confidence = evaluation.bestInstalledGroupProbability
        if languageConfirmed {
            // Only override an already-confirmed language at finish if full-clip evidence is strongly sure.
            guard confidence >= TinyLIDAutoDetector.confirmedOverrideConfidence else {
                return .none
            }
            return .switchLanguage(languageCode: best, confidence: confidence, rememberAsLastDetected: true)
        }

        if confidence >= TinyLIDAutoDetector.finalSureConfidence {
            languageConfirmed = true
            return .switchLanguage(languageCode: best, confidence: confidence, rememberAsLastDetected: true)
        }

        // Telegram's `LID_MOVE = 0.40` fallback for short / uncertain phrases at Stop.
        if confidence >= TinyLIDAutoDetector.finalMoveConfidence,
           confidence > evaluation.currentLanguageGroupProbability {
            return .switchLanguage(languageCode: best, confidence: confidence, rememberAsLastDetected: false)
        }

        return .none
    }
}
