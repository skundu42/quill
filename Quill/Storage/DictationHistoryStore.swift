import Combine
import Foundation

@MainActor
final class DictationHistoryStore: ObservableObject {
    static let shared = DictationHistoryStore()

    @Published private(set) var records: [DictationRecord] = []

    private let fileURL: URL
    private let maxRecords: Int
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileURL: URL? = nil, maxRecords: Int = 500) {
        self.fileURL = fileURL ?? Self.defaultFileURL()
        self.maxRecords = max(1, maxRecords)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder

        load()
    }

    func add(_ record: DictationRecord) {
        records.insert(record, at: 0)
        if records.count > maxRecords {
            records.removeLast(records.count - maxRecords)
        }
        persist()
    }

    func delete(id: UUID) {
        let before = records.count
        records.removeAll { $0.id == id }
        if records.count != before {
            persist()
        }
    }

    func clear() {
        guard !records.isEmpty else { return }
        records.removeAll()
        persist()
    }

    func filtered(query: String) -> [DictationRecord] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return records }
        return records.filter { record in
            record.formattedText.localizedCaseInsensitiveContains(needle)
                || record.rawText.localizedCaseInsensitiveContains(needle)
                || record.targetAppName.localizedCaseInsensitiveContains(needle)
                || record.languageCode.localizedCaseInsensitiveContains(needle)
        }
    }

    private func load() {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            records = []
            return
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoded = try decoder.decode([DictationRecord].self, from: data)
            records = Array(decoded.prefix(maxRecords))
        } catch {
            QuillLogger.app.error("Unable to load dictation history: \(error.localizedDescription)")
            records = []
        }
    }

    private func persist() {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try encoder.encode(records)
            try data.write(to: fileURL, options: .atomic)
        } catch {
            QuillLogger.app.error("Unable to save dictation history: \(error.localizedDescription)")
        }
    }

    private static func defaultFileURL() -> URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("Quill", isDirectory: true)
            .appendingPathComponent("history.json", isDirectory: false)
    }
}
