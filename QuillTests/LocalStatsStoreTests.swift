import XCTest
@testable import Quill

@MainActor
final class LocalStatsStoreTests: XCTestCase {
    private func makeDefaults() -> (suite: String, defaults: UserDefaults) {
        let suite = "LocalStatsStoreTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        return (suite, defaults)
    }

    func testRecordingUpdatesDailyAndLifetimeTotals() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStatsStore(defaults: defaults, now: { Date(timeIntervalSince1970: 1_700_000_000) })

        store.record(transcript: "A short local dictation")

        XCTAssertEqual(store.todayDictations, 1)
        XCTAssertEqual(store.todayWords, 4)
        XCTAssertEqual(store.totalDictations, 1)
        XCTAssertEqual(store.totalWords, 4)
        XCTAssertEqual(store.streakDays, 1)
    }

    func testDailyCountsResetWithoutClearingLifetimeTotals() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var date = Date(timeIntervalSince1970: 1_700_000_000)
        let store = LocalStatsStore(defaults: defaults, now: { date })
        store.record(transcript: "one two three")

        date.addTimeInterval(86_400)
        store.refreshDay()

        XCTAssertEqual(store.todayDictations, 0)
        XCTAssertEqual(store.todayWords, 0)
        XCTAssertEqual(store.totalDictations, 1)
        XCTAssertEqual(store.totalWords, 3)
        // Yesterday had activity so streak remains intact until a full day is missed.
        XCTAssertEqual(store.streakDays, 1)
    }

    func testStreakIncrementsAcrossConsecutiveDaysAndExpiresAfterMissedDay() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        var currentDate = calendar.date(from: DateComponents(year: 2026, month: 6, day: 10, hour: 12))!
        let store = LocalStatsStore(defaults: defaults, calendar: calendar, now: { currentDate })

        // Day 1: multiple dictations keep streak at 1
        store.record(transcript: "first dictation today", durationSeconds: 2.0)
        store.record(transcript: "second dictation today", durationSeconds: 2.0)
        XCTAssertEqual(store.streakDays, 1)

        // Day 2: consecutive day increments streak to 2
        currentDate = calendar.date(byAdding: .day, value: 1, to: currentDate)!
        store.record(transcript: "next day dictation", durationSeconds: 2.0)
        XCTAssertEqual(store.streakDays, 2)

        // Day 3: consecutive day increments streak to 3
        currentDate = calendar.date(byAdding: .day, value: 1, to: currentDate)!
        store.record(transcript: "third consecutive day", durationSeconds: 2.0)
        XCTAssertEqual(store.streakDays, 3)

        // Skip Day 4 -> jump to Day 5: streak expires on refreshDay()
        currentDate = calendar.date(byAdding: .day, value: 2, to: currentDate)!
        store.refreshDay()
        XCTAssertEqual(store.streakDays, 0)

        // New dictation restarts streak at 1
        store.record(transcript: "fresh start", durationSeconds: 1.0)
        XCTAssertEqual(store.streakDays, 1)
    }

    func testAverageWPMAndEstimatedMinutesSaved() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStatsStore(defaults: defaults, now: { Date(timeIntervalSince1970: 1_700_000_000) })

        // 120 words dictated in 60 seconds -> 120 WPM
        // Typing at 40 WPM would take 3 minutes vs 1 minute dictating -> 2 minutes saved.
        let transcript = Array(repeating: "word", count: 120).joined(separator: " ")
        store.record(transcript: transcript, durationSeconds: 60.0)

        XCTAssertEqual(store.totalWords, 120)
        XCTAssertEqual(store.totalDurationSeconds, 60.0, accuracy: 0.001)
        XCTAssertEqual(store.averageWPM, 120)
        XCTAssertEqual(store.estimatedMinutesSaved, 2)

        // Reloading from UserDefaults preserves duration, WPM, and streak.
        let reloaded = LocalStatsStore(defaults: defaults, now: { Date(timeIntervalSince1970: 1_700_000_000) })
        XCTAssertEqual(reloaded.totalWords, 120)
        XCTAssertEqual(reloaded.totalDurationSeconds, 60.0, accuracy: 0.001)
        XCTAssertEqual(reloaded.averageWPM, 120)
        XCTAssertEqual(reloaded.estimatedMinutesSaved, 2)
        XCTAssertEqual(reloaded.streakDays, 1)
    }

    func testWhitespaceOnlyTranscriptIsIgnoredAndResetClearsAllMetrics() {
        let (suite, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = LocalStatsStore(defaults: defaults, now: { Date(timeIntervalSince1970: 1_700_000_000) })

        store.record(transcript: "   \n\t  ", durationSeconds: 10.0)
        XCTAssertEqual(store.totalDictations, 0)
        XCTAssertEqual(store.totalWords, 0)
        XCTAssertEqual(store.streakDays, 0)
        XCTAssertEqual(store.averageWPM, 0)

        store.record(transcript: "hello world", durationSeconds: 3.0)
        XCTAssertEqual(store.totalDictations, 1)
        XCTAssertGreaterThan(store.averageWPM, 0)

        store.reset()
        XCTAssertEqual(store.totalDictations, 0)
        XCTAssertEqual(store.totalWords, 0)
        XCTAssertEqual(store.todayDictations, 0)
        XCTAssertEqual(store.todayWords, 0)
        XCTAssertEqual(store.streakDays, 0)
        XCTAssertEqual(store.totalDurationSeconds, 0)
        XCTAssertEqual(store.averageWPM, 0)
        XCTAssertEqual(store.estimatedMinutesSaved, 0)
    }
}
