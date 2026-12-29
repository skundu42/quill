import Foundation

struct TinyASRWord: Codable, Equatable, Sendable {
    let text: String
    let start: Double
    let end: Double
    let join: Bool?

    init(text: String, start: Double = 0, end: Double = 0, join: Bool? = nil) {
        self.text = text
        self.start = start
        self.end = end
        self.join = join
    }

    var shouldJoinToPrevious: Bool {
        join == true || isLineBreak
    }

    var isLineBreak: Bool {
        text == "\n" || text == "\n\n"
    }
}

enum TinyASRRawEvent: Equatable, Sendable {
    case commit([TinyASRWord])
    case replace([TinyASRWord])
    case partial(open: [TinyASRWord], tail: [TinyASRWord])
    case eou(at: Double, probability: Double)
}

struct TinyASRTranscriptSnapshot: Equatable, Sendable {
    let committed: String
    let open: String
    let tail: String
    let fullText: String
    let lastEOUProbability: Double?
}

struct TinyASRTranscriptParser: Sendable {
    private struct WireEvent: Decodable {
        let type: String
        let words: [TinyASRWord]?
        let open: [TinyASRWord]?
        let tail: [TinyASRWord]?
        let at: Double?
        let p: Double?
    }

    private(set) var committedWords: [TinyASRWord] = []
    private(set) var openWords: [TinyASRWord] = []
    private(set) var tailWords: [TinyASRWord] = []
    private(set) var lastEOUProbability: Double?

    init() {}

    mutating func reset() {
        committedWords.removeAll(keepingCapacity: true)
        openWords.removeAll(keepingCapacity: true)
        tailWords.removeAll(keepingCapacity: true)
        lastEOUProbability = nil
    }

    static func decodeEvents(from json: String) throws -> [TinyASRRawEvent] {
        guard !json.isEmpty else { return [] }
        let data = Data(json.utf8)
        let wireEvents = try JSONDecoder().decode([WireEvent].self, from: data)
        return wireEvents.compactMap { event in
            switch event.type {
            case "commit":
                return .commit(event.words ?? [])
            case "replace":
                return .replace(event.words ?? [])
            case "partial":
                return .partial(open: event.open ?? [], tail: event.tail ?? [])
            case "eou":
                return .eou(at: event.at ?? 0, probability: event.p ?? 0)
            default:
                return nil
            }
        }
    }

    @discardableResult
    mutating func apply(json: String) throws -> TinyASRTranscriptSnapshot {
        let events = try Self.decodeEvents(from: json)
        return apply(events: events)
    }

    @discardableResult
    mutating func apply(events: [TinyASRRawEvent]) -> TinyASRTranscriptSnapshot {
        for event in events {
            switch event {
            case .commit(let words):
                committedWords.append(contentsOf: words)
                openWords.removeAll(keepingCapacity: true)
                tailWords.removeAll(keepingCapacity: true)
            case .replace(let words):
                committedWords = words
                openWords.removeAll(keepingCapacity: true)
                tailWords.removeAll(keepingCapacity: true)
            case .partial(let open, let tail):
                openWords = open
                tailWords = tail
            case .eou(_, let probability):
                lastEOUProbability = probability
            }
        }
        return snapshot()
    }

    func snapshot() -> TinyASRTranscriptSnapshot {
        let committedText = Self.renderWords(committedWords)
        let openText = Self.renderWords(openWords)
        let tailText = Self.renderWords(tailWords)

        var allWords: [TinyASRWord] = []
        allWords.reserveCapacity(committedWords.count + openWords.count + tailWords.count)
        allWords.append(contentsOf: committedWords)
        allWords.append(contentsOf: openWords)
        allWords.append(contentsOf: tailWords)
        let fullText = Self.renderWords(allWords)

        return TinyASRTranscriptSnapshot(
            committed: committedText,
            open: openText,
            tail: tailText,
            fullText: fullText,
            lastEOUProbability: lastEOUProbability
        )
    }

    var committedText: String {
        Self.renderWords(committedWords)
    }

    static func renderWords(_ words: [TinyASRWord]) -> String {
        guard !words.isEmpty else { return "" }
        var output = ""
        output.reserveCapacity(words.count * 6)

        var previousWasLineBreak = false
        for (index, word) in words.enumerated() {
            if word.isLineBreak {
                output.append(word.text)
                previousWasLineBreak = true
                continue
            }

            if index > 0 && !word.shouldJoinToPrevious && !previousWasLineBreak {
                output.append(" ")
            }
            output.append(word.text)
            previousWasLineBreak = false
        }
        return output
    }
}
