import XCTest
@testable import Quill

final class TinyLIDAutoDetectorTests: XCTestCase {
    private let sampleModelLanguages = [
        "en", "ru", "uk", "hi", "ur", "mr", "ne", "bn", "as", "gu", "pa", "si", "or",
        "ta", "te", "kn", "ml", "es", "fr", "de", "ku-Kurmanji", "ku-Sorani", "other",
    ]

    private func makeProbs(_ values: [String: Float]) -> [Float] {
        var out = [Float](repeating: 0, count: sampleModelLanguages.count)
        for (code, value) in values {
            if let idx = sampleModelLanguages.firstIndex(of: code) {
                out[idx] = value
            }
        }
        return out
    }

    func testDeduplicatedCandidatesCollapseScriptVariantsAndKeepDistinctSpokenLanguages() {
        let multi = TinyLIDAutoDetector.deduplicatedCandidates(
            installedPackIDs: ["en-ru-uk", "hi-mr-ur", "bn"]
        )
        XCTAssertEqual(multi, ["en", "ru", "uk", "hi", "mr", "ur", "bn"])

        // Single-language packs with multiple scripts/dialects should collapse to 1 candidate.
        XCTAssertEqual(TinyLIDAutoDetector.deduplicatedCandidates(installedPackIDs: ["zh"]), ["zh-Hans"])
        XCTAssertEqual(TinyLIDAutoDetector.deduplicatedCandidates(installedPackIDs: ["ja"]), ["ja"])
        XCTAssertEqual(TinyLIDAutoDetector.deduplicatedCandidates(installedPackIDs: ["ar"]), ["ar"])

        // Kurdish has two distinct TinyLID classes (Kurmanji & Sorani).
        XCTAssertEqual(
            TinyLIDAutoDetector.deduplicatedCandidates(installedPackIDs: ["ku"]),
            ["ku-Kurmanji", "ku-Sorani"]
        )
    }

    func testHindiUrduSisterSplitSwitchesFromEnglishLiveAndFinal() {
        // Real-world Hindi speech with hi-mr-ur + en-ru-uk installed splits probability across hi/ur/mr.
        let probs = makeProbs([
            "hi": 0.47,
            "ur": 0.41,
            "mr": 0.04,
            "en": 0.05,
            "other": 0.03,
        ])
        let candidates = ["en", "ru", "uk", "hi", "mr", "ur"]

        let eval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: probs,
            restrictedProbs: probs,
            installedCandidates: candidates,
            currentLanguageCode: "en",
            preferredLocaleCodes: ["en-IN", "hi-IN"]
        )

        XCTAssertEqual(eval.bestInstalledLanguage, "hi")
        XCTAssertEqual(eval.bestInstalledIndividualProbability, 0.47, accuracy: 0.001)
        XCTAssertEqual(eval.bestInstalledGroupProbability, 0.92, accuracy: 0.001)
        XCTAssertFalse(eval.isSameSisterGroupAsCurrent)
        XCTAssertNil(eval.uninstalledLanguageCode)

        var state = TinyLIDSessionState()
        let threshold = state.consumeReadyLiveThreshold(speechSamples: 16_000)
        XCTAssertEqual(threshold, 0.85)
        let action = state.decideLive(evaluation: eval, currentLanguageCode: "en", minConfidence: threshold!)
        XCTAssertEqual(
            action,
            .switchLanguage(languageCode: "hi", confidence: eval.bestInstalledGroupProbability, rememberAsLastDetected: true)
        )
    }

    func testBengaliAssameseSisterSplitSwitchesFromEnglish() {
        // With gu-bn-pa-si-or-as + en-ru-uk installed, Bengali splits probability with Assamese.
        let probs = makeProbs([
            "bn": 0.46,
            "as": 0.38,
            "en": 0.08,
            "other": 0.08,
        ])
        let candidates = ["en", "ru", "uk", "gu", "bn", "pa", "si", "or", "as"]

        let eval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: probs,
            restrictedProbs: probs,
            installedCandidates: candidates,
            currentLanguageCode: "en"
        )

        XCTAssertEqual(eval.bestInstalledLanguage, "bn")
        XCTAssertEqual(eval.bestInstalledGroupProbability, 0.84, accuracy: 0.001)

        var state = TinyLIDSessionState()
        // At 1s speech (0.85 required), 0.84 waits for 2s instead of prematurely locking English.
        let firstThreshold = state.consumeReadyLiveThreshold(speechSamples: 16_000)!
        XCTAssertEqual(state.decideLive(evaluation: eval, currentLanguageCode: "en", minConfidence: firstThreshold), .none)
        XCTAssertFalse(state.languageConfirmed)

        // At 2s speech (0.75 required), 0.84 switches cleanly to Bengali.
        let secondThreshold = state.consumeReadyLiveThreshold(speechSamples: 32_000)!
        XCTAssertEqual(secondThreshold, 0.75)
        let action = state.decideLive(evaluation: eval, currentLanguageCode: "en", minConfidence: secondThreshold)
        XCTAssertEqual(
            action,
            .switchLanguage(languageCode: "bn", confidence: eval.bestInstalledGroupProbability, rememberAsLastDetected: true)
        )
    }

    func testHinglishCombinedGroupBeatsEnglishAtFinalCheck() {
        let probs = makeProbs([
            "en": 0.35,
            "hi": 0.32,
            "ur": 0.25,
            "other": 0.08,
        ])
        let candidates = ["en", "ru", "uk", "hi", "mr", "ur"]

        let eval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: probs,
            restrictedProbs: probs,
            installedCandidates: candidates,
            currentLanguageCode: "en"
        )

        XCTAssertEqual(eval.bestInstalledLanguage, "hi")
        XCTAssertEqual(eval.bestInstalledGroupProbability, 0.57, accuracy: 0.001)

        var state = TinyLIDSessionState()
        let action = state.decideFinal(evaluation: eval, currentLanguageCode: "en")
        XCTAssertEqual(
            action,
            .switchLanguage(languageCode: "hi", confidence: eval.bestInstalledGroupProbability, rememberAsLastDetected: false)
        )
    }

    func testSisterNearTieUsesLocaleWhileClearLeadRespectsWinner() {
        let nearTie = makeProbs(["ur": 0.45, "hi": 0.43, "en": 0.07, "other": 0.05])
        let candidates = ["en", "ru", "uk", "hi", "mr", "ur"]

        let hindiLocaleEval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: nearTie,
            restrictedProbs: nearTie,
            installedCandidates: candidates,
            currentLanguageCode: "en",
            preferredLocaleCodes: ["en-IN", "hi-IN"]
        )
        XCTAssertEqual(hindiLocaleEval.bestInstalledLanguage, "hi")

        let urduLocaleEval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: nearTie,
            restrictedProbs: nearTie,
            installedCandidates: candidates,
            currentLanguageCode: "en",
            preferredLocaleCodes: ["ur-PK", "en-US"]
        )
        XCTAssertEqual(urduLocaleEval.bestInstalledLanguage, "ur")

        // When Urdu clearly leads (> 0.04 margin), Urdu wins regardless of locale.
        let clearUrdu = makeProbs(["ur": 0.65, "hi": 0.22, "en": 0.08, "other": 0.05])
        let clearUrduEval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: clearUrdu,
            restrictedProbs: clearUrdu,
            installedCandidates: candidates,
            currentLanguageCode: "en",
            preferredLocaleCodes: ["hi-IN"]
        )
        XCTAssertEqual(clearUrduEval.bestInstalledLanguage, "ur")
    }

    func testSameSisterDoesNotFlipFlopWithoutClearDominance() {
        let slightEdge = makeProbs(["ur": 0.48, "hi": 0.42, "en": 0.05, "other": 0.05])
        let candidates = ["en", "ru", "uk", "hi", "mr", "ur"]
        let eval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: slightEdge,
            restrictedProbs: slightEdge,
            installedCandidates: candidates,
            currentLanguageCode: "hi"
        )
        XCTAssertTrue(eval.isSameSisterGroupAsCurrent)

        var state = TinyLIDSessionState()
        XCTAssertEqual(state.decideFinal(evaluation: eval, currentLanguageCode: "hi"), .none)

        let dominantUrdu = makeProbs(["ur": 0.72, "hi": 0.18, "en": 0.05, "other": 0.05])
        let dominantEval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: dominantUrdu,
            restrictedProbs: dominantUrdu,
            installedCandidates: candidates,
            currentLanguageCode: "hi"
        )
        XCTAssertEqual(
            state.decideFinal(evaluation: dominantEval, currentLanguageCode: "hi"),
            .switchLanguage(languageCode: "ur", confidence: 0.72, rememberAsLastDetected: true)
        )
    }

    func testLeadingSilenceDoesNotBurnStepsAndEarlyConfirmationCanBeOverridden() {
        var state = TinyLIDSessionState()

        // 3 seconds of pure silence (0 speech samples) must not advance any step.
        XCTAssertTrue(state.shouldPollSpeech(bufferedRawSamples: 48_000))
        XCTAssertNil(state.consumeReadyLiveThreshold(speechSamples: 0))
        XCTAssertEqual(state.nextCheckStep, 0)

        // 1s speech briefly confirms English (0.86 >= 0.85).
        let candidates = ["en", "ru", "uk", "hi", "mr", "ur"]
        let earlyEnglish = makeProbs(["en": 0.86, "hi": 0.06, "other": 0.08])
        let earlyEval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: earlyEnglish,
            restrictedProbs: earlyEnglish,
            installedCandidates: candidates,
            currentLanguageCode: "en"
        )
        let t1 = state.consumeReadyLiveThreshold(speechSamples: 16_000)!
        XCTAssertEqual(
            state.decideLive(evaluation: earlyEval, currentLanguageCode: "en", minConfidence: t1),
            .confirmCurrent(languageCode: "en", confidence: 0.86)
        )
        XCTAssertTrue(state.languageConfirmed)

        // Later at 2s speech, Hindi dominates (>= 0.80 override) and still switches cleanly.
        let laterHindi = makeProbs(["hi": 0.50, "ur": 0.38, "en": 0.08, "other": 0.04])
        let laterEval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: laterHindi,
            restrictedProbs: laterHindi,
            installedCandidates: candidates,
            currentLanguageCode: "en"
        )
        let t2 = state.consumeReadyLiveThreshold(speechSamples: 32_000)!
        XCTAssertEqual(
            state.decideLive(evaluation: laterEval, currentLanguageCode: "en", minConfidence: t2),
            .switchLanguage(languageCode: "hi", confidence: laterEval.bestInstalledGroupProbability, rememberAsLastDetected: true)
        )
    }

    func testShortBengaliPhraseUsesFinalMoveFallbackWithoutSavingStickyLang() {
        let shortBengali = makeProbs(["bn": 0.48, "en": 0.22, "other": 0.30])
        let candidates = ["en", "ru", "uk", "bn"]
        let eval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: shortBengali,
            restrictedProbs: shortBengali,
            installedCandidates: candidates,
            currentLanguageCode: "en"
        )

        var state = TinyLIDSessionState()
        let action = state.decideFinal(evaluation: eval, currentLanguageCode: "en")
        XCTAssertEqual(
            action,
            .switchLanguage(languageCode: "bn", confidence: 0.48, rememberAsLastDetected: false)
        )
    }

    func testUninstalledLanguageIsReportedInsteadOfEnglishGibberish() {
        // User only has en-ru-uk installed, but speaks Bengali.
        let raw = makeProbs(["bn": 0.86, "as": 0.06, "en": 0.03, "other": 0.05])
        let restricted = makeProbs(["en": 0.03, "ru": 0.0, "uk": 0.0, "other": 0.97])
        let candidates = ["en", "ru", "uk"]

        let eval = TinyLIDAutoDetector.evaluate(
            modelLanguages: sampleModelLanguages,
            rawProbs: raw,
            restrictedProbs: restricted,
            installedCandidates: candidates,
            currentLanguageCode: "en"
        )

        XCTAssertEqual(eval.uninstalledLanguageCode, "bn")
        XCTAssertEqual(eval.uninstalledGroupProbability, 0.92, accuracy: 0.001)

        var state = TinyLIDSessionState()
        let action = state.decideFinal(evaluation: eval, currentLanguageCode: "en")
        XCTAssertEqual(action, .uninstalledLanguage(languageCode: "bn", confidence: eval.uninstalledGroupProbability))
    }

    func testEnergySpeechExtractorSkipsSilenceAndRecoversQuietSpeech() {
        let silence = [Float](repeating: 0, count: 32_000)
        XCTAssertTrue(TinyLIDAutoDetector.extractSpeechByEnergy(silence).isEmpty)

        // 1s silence + 1s quiet speech (-34 dBFS, amplitude ~0.02) + 1s silence.
        var audio = [Float](repeating: 0, count: 48_000)
        for i in 16_000..<32_000 {
            audio[i] = 0.02 * sinf(Float(i) * 0.15)
        }
        let extracted = TinyLIDAutoDetector.extractSpeechByEnergy(audio)
        XCTAssertGreaterThanOrEqual(extracted.count, 16_000, "Quiet speech should be recovered by energy fallback")
        XCTAssertLessThan(extracted.count, 32_000, "Leading and trailing silence should be trimmed")
    }
}
