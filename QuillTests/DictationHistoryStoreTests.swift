import XCTest
@testable import Quill

@MainActor
final class DictationHistoryStoreTests: XCTestCase {
    private func makeTempFileURL() -> (dir: URL, file: URL) {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("DictationHistoryStoreTests-\(UUID().uuidString)", isDirectory: true)
        let file = dir.appendingPathComponent("history.json")
        return (dir, file)
    }

    private func makeRecord(
        raw: String,
        formatted: String? = nil,
        appName: String = "Slack",
        bundleID: String = "com.tinyspeck.slackmacgap",
        language: String = "en",
        style: WritingStyle = .clean,
        durationSeconds: Double = 3.0
    ) -> DictationRecord {
        DictationRecord(
            rawText: raw,
            formattedText: formatted ?? raw,
            targetAppName: appName,
            targetAppBundleID: bundleID,
            languageCode: language,
            style: style,
            durationSeconds: durationSeconds
        )
    }

    func testAddPrependsPersistsAndReloadsFromDisk() {
        let (dir, fileURL) = makeTempFileURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DictationHistoryStore(fileURL: fileURL)
        XCTAssertTrue(store.records.isEmpty)

        let first = makeRecord(raw: "um first note", formatted: "First note.", appName: "Notes", language: "en")
        let second = makeRecord(raw: "Second note.", formatted: "Second note.", appName: "Slack", language: "hi")

        store.add(first)
        store.add(second)

        XCTAssertEqual(store.records.map(\.id), [second.id, first.id])
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertTrue(first.wasFormatted)
        XCTAssertFalse(second.wasFormatted)

        let reloaded = DictationHistoryStore(fileURL: fileURL)
        XCTAssertEqual(reloaded.records.count, 2)
        XCTAssertEqual(reloaded.records[0].id, second.id)
        XCTAssertEqual(reloaded.records[0].formattedText, "Second note.")
        XCTAssertEqual(reloaded.records[0].languageCode, "hi")
        XCTAssertEqual(reloaded.records[1].id, first.id)
        XCTAssertEqual(reloaded.records[1].rawText, "um first note")
    }

    func testMaxRecordsCapDropsOldestEntries() {
        let (dir, fileURL) = makeTempFileURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DictationHistoryStore(fileURL: fileURL, maxRecords: 3)
        let r1 = makeRecord(raw: "one")
        let r2 = makeRecord(raw: "two")
        let r3 = makeRecord(raw: "three")
        let r4 = makeRecord(raw: "four")

        store.add(r1)
        store.add(r2)
        store.add(r3)
        store.add(r4)

        XCTAssertEqual(store.records.map(\.formattedText), ["four", "three", "two"])

        let reloaded = DictationHistoryStore(fileURL: fileURL, maxRecords: 3)
        XCTAssertEqual(reloaded.records.map(\.formattedText), ["four", "three", "two"])
    }

    func testDeleteByIDAndClearPersist() {
        let (dir, fileURL) = makeTempFileURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DictationHistoryStore(fileURL: fileURL)
        let r1 = makeRecord(raw: "alpha")
        let r2 = makeRecord(raw: "beta")
        store.add(r1)
        store.add(r2)

        store.delete(id: r2.id)
        XCTAssertEqual(store.records.map(\.id), [r1.id])
        XCTAssertEqual(DictationHistoryStore(fileURL: fileURL).records.map(\.id), [r1.id])

        store.clear()
        XCTAssertTrue(store.records.isEmpty)
        XCTAssertTrue(DictationHistoryStore(fileURL: fileURL).records.isEmpty)
    }

    func testFilteredSearchesFormattedRawAppNameAndLanguage() {
        let (dir, fileURL) = makeTempFileURL()
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = DictationHistoryStore(fileURL: fileURL)
        let slack = makeRecord(
            raw: "um deploy auth service",
            formatted: "Deploy auth service.",
            appName: "Slack",
            language: "en"
        )
        let cursor = makeRecord(
            raw: "git commit dash m fix",
            formatted: "git commit -m fix",
            appName: "Cursor",
            language: "en",
            style: .developer
        )
        let mail = makeRecord(
            raw: "namaste team",
            formatted: "Namaste team.",
            appName: "Mail",
            language: "hi-Deva",
            style: .formal
        )
        store.add(slack)
        store.add(cursor)
        store.add(mail)

        XCTAssertEqual(store.filtered(query: "   ").count, 3)
        XCTAssertEqual(store.filtered(query: "Deploy").map(\.id), [slack.id])
        XCTAssertEqual(store.filtered(query: "dash m").map(\.id), [cursor.id])
        XCTAssertEqual(store.filtered(query: "cursor").map(\.id), [cursor.id])
        XCTAssertEqual(store.filtered(query: "hi-deva").map(\.id), [mail.id])
        XCTAssertTrue(store.filtered(query: "nonexistent-needle").isEmpty)
    }
}
