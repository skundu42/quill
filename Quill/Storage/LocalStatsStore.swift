import Combine
import Foundation

@MainActor
final class LocalStatsStore: ObservableObject {
    static let shared = LocalStatsStore()

    private enum Key {
        static let totalDictations = "stats.totalDictations"
        static let totalWords = "stats.totalWords"
        static let todayDictations = "stats.todayDictations"
        static let todayWords = "stats.todayWords"
        static let dayStamp = "stats.dayStamp"
        static let streakDays = "stats.streakDays"
        static let lastActiveDayStamp = "stats.lastActiveDayStamp"
        static let totalDurationSeconds = "stats.totalDurationSeconds"
    }

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date

    @Published private(set) var totalDictations: Int
    @Published private(set) var totalWords: Int
    @Published private(set) var todayDictations: Int
    @Published private(set) var todayWords: Int
    @Published private(set) var streakDays: Int
    @Published private(set) var totalDurationSeconds: Double
    @Published private(set) var averageWPM: Int

    var estimatedMinutesSaved: Int {
        max(0, Int((Double(totalWords) / 40.0) - (totalDurationSeconds / 60.0)))
    }

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .current,
        now: @escaping () -> Date = Date.init
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
        let savedTotalWords = defaults.integer(forKey: Key.totalWords)
        let savedDuration = max(0, defaults.double(forKey: Key.totalDurationSeconds))
        totalDictations = defaults.integer(forKey: Key.totalDictations)
        totalWords = savedTotalWords
        todayDictations = defaults.integer(forKey: Key.todayDictations)
        todayWords = defaults.integer(forKey: Key.todayWords)
        streakDays = defaults.integer(forKey: Key.streakDays)
        totalDurationSeconds = savedDuration
        averageWPM = Self.computeAverageWPM(words: savedTotalWords, durationSeconds: savedDuration)
        rollToCurrentDayIfNeeded()
    }

    func record(transcript: String, durationSeconds: Double = 0) {
        rollToCurrentDayIfNeeded()
        let words = transcript.split(whereSeparator: { $0.isWhitespace }).count
        guard words > 0 else { return }

        let currentDate = now()
        let todayStamp = Self.dayStamp(for: currentDate, calendar: calendar)
        updateStreak(for: currentDate, todayStamp: todayStamp)

        totalDictations += 1
        totalWords += words
        todayDictations += 1
        todayWords += words
        totalDurationSeconds += max(0, durationSeconds)
        averageWPM = Self.computeAverageWPM(words: totalWords, durationSeconds: totalDurationSeconds)
        persist(todayStamp: todayStamp)
    }

    func refreshDay() {
        rollToCurrentDayIfNeeded()
    }

    func reset() {
        totalDictations = 0
        totalWords = 0
        todayDictations = 0
        todayWords = 0
        streakDays = 0
        totalDurationSeconds = 0
        averageWPM = 0
        defaults.removeObject(forKey: Key.lastActiveDayStamp)
        persist(todayStamp: Self.dayStamp(for: now(), calendar: calendar))
    }

    private func updateStreak(for currentDate: Date, todayStamp: String) {
        let lastStamp = defaults.string(forKey: Key.lastActiveDayStamp)
        if lastStamp == todayStamp {
            if streakDays == 0 { streakDays = 1 }
        } else if let yesterday = calendar.date(byAdding: .day, value: -1, to: currentDate),
                  lastStamp == Self.dayStamp(for: yesterday, calendar: calendar) {
            streakDays = max(1, streakDays + 1)
        } else {
            streakDays = 1
        }
        defaults.set(todayStamp, forKey: Key.lastActiveDayStamp)
    }

    private func rollToCurrentDayIfNeeded() {
        let currentDate = now()
        let stamp = Self.dayStamp(for: currentDate, calendar: calendar)
        if defaults.string(forKey: Key.dayStamp) != stamp {
            todayDictations = 0
            todayWords = 0
            defaults.set(stamp, forKey: Key.dayStamp)
            defaults.set(0, forKey: Key.todayDictations)
            defaults.set(0, forKey: Key.todayWords)
        }

        // Expire streak if neither today nor yesterday had activity.
        if let lastStamp = defaults.string(forKey: Key.lastActiveDayStamp) {
            let yesterdayStamp = calendar.date(byAdding: .day, value: -1, to: currentDate)
                .map { Self.dayStamp(for: $0, calendar: calendar) }
            if lastStamp != stamp && lastStamp != yesterdayStamp && streakDays != 0 {
                streakDays = 0
                defaults.set(0, forKey: Key.streakDays)
            }
        }
    }

    private func persist(todayStamp: String) {
        defaults.set(totalDictations, forKey: Key.totalDictations)
        defaults.set(totalWords, forKey: Key.totalWords)
        defaults.set(todayDictations, forKey: Key.todayDictations)
        defaults.set(todayWords, forKey: Key.todayWords)
        defaults.set(todayStamp, forKey: Key.dayStamp)
        defaults.set(streakDays, forKey: Key.streakDays)
        defaults.set(totalDurationSeconds, forKey: Key.totalDurationSeconds)
    }

    private static func computeAverageWPM(words: Int, durationSeconds: Double) -> Int {
        guard words > 0, durationSeconds > 0 else { return 0 }
        return Int((Double(words) / (durationSeconds / 60.0)).rounded())
    }

    private static func dayStamp(for date: Date, calendar: Calendar) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }
}
