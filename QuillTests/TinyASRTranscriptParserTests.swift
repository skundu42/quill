import XCTest
@testable import Quill

final class TinyASRTranscriptParserTests: XCTestCase {
    func testPartialAndCommitLifecycleBuildsSnapshot() throws {
        var parser = TinyASRTranscriptParser()

        let partialJSON = """
        [
          {
            "type": "partial",
            "open": [{"text": "Hello", "start": 0.0, "end": 0.4}],
            "tail": [{"text": "world", "start": 0.4, "end": 0.8}]
          }
        ]
        """
        let snap1 = try parser.apply(json: partialJSON)
        XCTAssertEqual(snap1.committed, "")
        XCTAssertEqual(snap1.open, "Hello")
        XCTAssertEqual(snap1.tail, "world")
        XCTAssertEqual(snap1.fullText, "Hello world")

        let commitJSON = """
        [
          {
            "type": "commit",
            "words": [
              {"text": "Hello", "start": 0.0, "end": 0.4},
              {"text": "world.", "start": 0.4, "end": 0.9}
            ]
          },
          {
            "type": "partial",
            "open": [{"text": "Next", "start": 1.0, "end": 1.3}],
            "tail": [{"text": "line", "start": 1.3, "end": 1.6}]
          }
        ]
        """
        let snap2 = try parser.apply(json: commitJSON)
        XCTAssertEqual(snap2.committed, "Hello world.")
        XCTAssertEqual(snap2.open, "Next")
        XCTAssertEqual(snap2.tail, "line")
        XCTAssertEqual(snap2.fullText, "Hello world. Next line")
    }

    func testReplaceReplacesCommittedWordsViaTinyPar() throws {
        var parser = TinyASRTranscriptParser()
        try parser.apply(json: """
        [
          {"type": "commit", "words": [
            {"text": "First", "start": 0.0, "end": 0.3},
            {"text": "sentence.", "start": 0.3, "end": 0.8}
          ]},
          {"type": "partial", "open": [{"text": "draft", "start": 0.9, "end": 1.1}], "tail": []}
        ]
        """)

        let replaced = try parser.apply(json: """
        [
          {"type": "replace", "words": [
            {"text": "First", "start": 0.0, "end": 0.3},
            {"text": "sentence.", "start": 0.3, "end": 0.8},
            {"text": "\\n\\n", "start": 0.8, "end": 0.8},
            {"text": "Second", "start": 1.0, "end": 1.4},
            {"text": "paragraph.", "start": 1.4, "end": 2.0}
          ]}
        ]
        """)

        XCTAssertEqual(replaced.committed, "First sentence.\n\nSecond paragraph.")
        XCTAssertEqual(replaced.open, "")
        XCTAssertEqual(replaced.tail, "")
        XCTAssertEqual(replaced.fullText, "First sentence.\n\nSecond paragraph.")
        XCTAssertEqual(parser.committedText, "First sentence.\n\nSecond paragraph.")
    }

    func testEOUEventRecordsProbability() throws {
        var parser = TinyASRTranscriptParser()
        let events = try TinyASRTranscriptParser.decodeEvents(from: """
        [{"type": "eou", "at": 2.45, "p": 0.91}]
        """)
        XCTAssertEqual(events, [.eou(at: 2.45, probability: 0.91)])

        let snapshot = parser.apply(events: events)
        XCTAssertEqual(snapshot.lastEOUProbability ?? 0, 0.91, accuracy: 0.0001)
    }

    func testJoinTrueAndNewlinesOmitExtraSpaces() throws {
        var parser = TinyASRTranscriptParser()

        // CJK characters with join: true
        let cjkSnapshot = try parser.apply(json: """
        [
          {"type": "commit", "words": [
            {"text": "你", "start": 0.0, "end": 0.2},
            {"text": "好", "start": 0.2, "end": 0.4, "join": true},
            {"text": "世界", "start": 0.4, "end": 0.8, "join": true},
            {"text": "\\n", "start": 0.8, "end": 0.8},
            {"text": "再见", "start": 1.0, "end": 1.4}
          ]}
        ]
        """)

        XCTAssertEqual(cjkSnapshot.committed, "你好世界\n再见")
        XCTAssertEqual(cjkSnapshot.fullText, "你好世界\n再见")

        // Khmer / attached punctuation with join: true across committed -> partial boundary
        let withSuffix = try parser.apply(json: """
        [
          {"type": "partial", "open": [{"text": "。", "start": 1.4, "end": 1.5, "join": true}], "tail": []}
        ]
        """)
        XCTAssertEqual(withSuffix.fullText, "你好世界\n再见。")
    }

    func testResetClearsAllState() throws {
        var parser = TinyASRTranscriptParser()
        try parser.apply(json: """
        [
          {"type": "commit", "words": [{"text": "Hello", "start": 0.0, "end": 0.3}]},
          {"type": "partial", "open": [{"text": "there", "start": 0.3, "end": 0.5}], "tail": [{"text": "friend", "start": 0.5, "end": 0.8}]},
          {"type": "eou", "at": 0.8, "p": 0.88}
        ]
        """)

        parser.reset()
        let empty = parser.snapshot()

        XCTAssertEqual(empty.committed, "")
        XCTAssertEqual(empty.open, "")
        XCTAssertEqual(empty.tail, "")
        XCTAssertEqual(empty.fullText, "")
        XCTAssertNil(empty.lastEOUProbability)
        XCTAssertTrue(parser.committedWords.isEmpty)
        XCTAssertTrue(parser.openWords.isEmpty)
        XCTAssertTrue(parser.tailWords.isEmpty)
    }

    func testDecodeEmptyJSONAndUnknownEventTypes() throws {
        XCTAssertEqual(try TinyASRTranscriptParser.decodeEvents(from: ""), [])
        XCTAssertEqual(try TinyASRTranscriptParser.decodeEvents(from: """
        [{"type": "unknown_meta", "words": []}]
        """), [])
    }
}
