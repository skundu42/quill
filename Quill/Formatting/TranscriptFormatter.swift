import Foundation

struct TranscriptFormatter {
    struct FormattingContext: Sendable {
        let style: WritingStyle
        let dictionary: [DictionaryEntry]
        let snippets: [VoiceSnippet]
        let customRule: CustomAppRule?
        let enableSmartCleanup: Bool

        init(
            style: WritingStyle = .clean,
            dictionary: [DictionaryEntry] = [],
            snippets: [VoiceSnippet] = [],
            customRule: CustomAppRule? = nil,
            enableSmartCleanup: Bool = true
        ) {
            self.style = style
            self.dictionary = dictionary
            self.snippets = snippets
            self.customRule = customRule
            self.enableSmartCleanup = enableSmartCleanup
        }
    }

    static func format(_ raw: String, context: FormattingContext) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        // Verbatim returns raw TinyASR text with only outer whitespace trimmed.
        if context.style == .verbatim {
            return trimmed
        }

        // Exact full-utterance voice snippet match bypasses further rewriting
        // so URLs, templates, and signatures stay verbatim.
        if let exactSnippet = matchFullUtteranceSnippet(trimmed, snippets: context.snippets) {
            return exactSnippet
        }

        // When smart cleanup is disabled, still apply inline snippets and
        // explicit dictionary / custom-rule corrections.
        if !context.enableSmartCleanup {
            var text = expandInlineSnippets(trimmed, snippets: context.snippets)
            text = applyDictionaryAndRules(text, dictionary: context.dictionary, customRule: context.customRule)
            return normalizeSpacing(text)
        }

        var text = trimmed

        // 1. Self-correction & backtracking ("scratch that", "no wait", "I mean", "make that", ", actually").
        text = applySelfCorrections(text)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return ""
        }

        // 2. Filler word & stutter removal.
        text = removeFillersAndStutters(text, style: context.style)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return ""
        }

        // Re-check exact full-utterance snippet after filler removal (e.g. "um my calendar link").
        if let exactSnippet = matchFullUtteranceSnippet(text, snippets: context.snippets) {
            return exactSnippet
        }

        // 3. Inline voice snippet expansion.
        text = expandInlineSnippets(text, snippets: context.snippets)

        // 4. Spoken punctuation, time formatting, and numbered list structuring.
        text = applySpokenFormatting(text)

        // 5. Developer spoken idioms before dictionary/style capitalization.
        if context.style == .developer {
            text = applyDeveloperIdioms(text)
        }

        // 6. Personal dictionary, auto-correction memory, and custom app rules.
        text = applyDictionaryAndRules(text, dictionary: context.dictionary, customRule: context.customRule)

        // 7. App-aware persona styling & final spacing polish.
        text = applyStyle(text, style: context.style, dictionary: context.dictionary)

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Stage 1: Voice Snippets

    private static func matchFullUtteranceSnippet(_ text: String, snippets: [VoiceSnippet]) -> String? {
        let normalizedInput = normalizeCue(text)
        guard !normalizedInput.isEmpty else { return nil }
        for snippet in snippets where snippet.isEnabled {
            let cue = normalizeCue(snippet.cue)
            if !cue.isEmpty && cue == normalizedInput {
                return snippet.expansion
            }
        }
        return nil
    }

    private static func expandInlineSnippets(_ text: String, snippets: [VoiceSnippet]) -> String {
        let active = snippets
            .filter { $0.isEnabled && !$0.cue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.cue.count > $1.cue.count }
        guard !active.isEmpty else { return text }

        var result = text
        for snippet in active {
            let cueTokens = snippet.cue
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .split(whereSeparator: { $0.isWhitespace })
                .map { NSRegularExpression.escapedPattern(for: String($0)) }
            guard !cueTokens.isEmpty else { continue }
            let pattern = #"(?i)(?<![\p{L}\p{N}_])"# + cueTokens.joined(separator: #"\s+"#) + #"(?![\p{L}\p{N}_])"#
            result = replacingRegex(pattern, in: result, withLiteral: snippet.expansion)
        }
        return result
    }

    private static func normalizeCue(_ text: String) -> String {
        let lowered = text.lowercased()
        let stripped = lowered.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) || CharacterSet.whitespaces.contains(scalar)
                ? Character(scalar)
                : " "
        }
        return String(stripped)
            .split(whereSeparator: { $0.isWhitespace })
            .joined(separator: " ")
    }

    // MARK: - Stage 2: Self-Correction / Backtracking

    private static func applySelfCorrections(_ input: String) -> String {
        var text = applyScratchThat(input)
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return ""
        }
        text = applyMidSentencePivots(text)
        return normalizeSpacing(text)
    }

    private static func applyScratchThat(_ input: String) -> String {
        var text = input
        let pattern = #"(?i)(?:[,;—–-]\s*)?\b(?:scratch\s+that|never\s*mind)\b(?:[.!?,;—–-]\s*|\s*)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }

        while let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) {
            let prefix = String(text[..<range.lowerBound])
            let suffix = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
            let keptPrefix = dropTrailingClause(from: prefix)

            if keptPrefix.isEmpty {
                text = suffix
            } else if suffix.isEmpty {
                text = keptPrefix
            } else {
                let separator = keptPrefix.hasSuffix("\n") ? "" : " "
                text = keptPrefix + separator + suffix
            }
        }
        return text
    }

    private static func dropTrailingClause(from prefix: String) -> String {
        let trimmed = prefix.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        // Strip trailing punctuation directly attached to the cancelled clause
        // before searching for an earlier sentence boundary.
        var body = trimmed
        while let last = body.last, ".,;!?—–-".contains(last) {
            body.removeLast()
        }
        body = body.trimmingCharacters(in: .whitespaces)
        guard !body.isEmpty else { return "" }

        // Keep everything up through the previous sentence terminator or newline.
        if let boundaryIndex = body.lastIndex(where: { ".!?\n".contains($0) }) {
            let kept = body[...boundaryIndex]
            return String(kept).trimmingCharacters(in: .whitespaces)
        }

        return ""
    }

    private static func applyMidSentencePivots(_ input: String) -> String {
        var text = input

        // Strong explicit correction pivots (safe with or without commas).
        let strongPivotPattern = #"(?i)(?:[,;—–-]\s*|\s+)(?:no[\s,]+wait|wait[\s,]+no|sorry[\s,]+make\s+that|make\s+that|i\s+mean)(?:[,;—–-]\s*|\s+)"#
        text = resolvePivotRegex(strongPivotPattern, in: text, requireShortOverride: false)

        // Conservative ", actually" pivot: only triggers after a comma/semicolon/dash
        // AND only when overriding a short value (time, number, day, name, 1–2 word entity),
        // never when introducing a new full clause or starting a sentence.
        let actuallyPivotPattern = #"(?i)[,;—–-]\s*actually(?:[,;—–-]\s*|\s+)"#
        text = resolvePivotRegex(actuallyPivotPattern, in: text, requireShortOverride: true)

        return text
    }

    private static func resolvePivotRegex(
        _ pattern: String,
        in input: String,
        requireShortOverride: Bool
    ) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        var text = input
        var searchLocation = text.startIndex

        while searchLocation < text.endIndex {
            let nsRange = NSRange(searchLocation..., in: text)
            guard let match = regex.firstMatch(in: text, range: nsRange),
                  let range = Range(match.range, in: text) else { break }

            let prefix = String(text[..<range.lowerBound])
            let suffix = String(text[range.upperBound...])

            guard !prefix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !suffix.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                searchLocation = range.upperBound
                continue
            }

            let prefixTokens = tokenizeWords(prefix)
            let suffixTokens = tokenizeWords(suffix)
            guard !prefixTokens.isEmpty, !suffixTokens.isEmpty else {
                searchLocation = range.upperBound
                continue
            }

            if requireShortOverride && !looksLikeShortValueOverride(prefixTokens: prefixTokens, suffixTokens: suffixTokens) {
                searchLocation = range.upperBound
                continue
            }

            let dropCount = wordsToBacktrack(prefixTokens: prefixTokens, suffixTokens: suffixTokens)
            guard dropCount > 0, dropCount <= prefixTokens.count else {
                searchLocation = range.upperBound
                continue
            }

            let cutToken = prefixTokens[prefixTokens.count - dropCount]
            let keptPrefix = String(prefix[..<cutToken.range.lowerBound])
            let cleanSuffix = suffix.trimmingCharacters(in: .whitespaces)
            let combined: String
            if keptPrefix.isEmpty {
                combined = cleanSuffix
            } else if keptPrefix.last?.isWhitespace == true {
                combined = keptPrefix + cleanSuffix
            } else {
                combined = keptPrefix + " " + cleanSuffix
            }

            let nextOffset = keptPrefix.count
            text = combined
            searchLocation = text.index(text.startIndex, offsetBy: min(nextOffset, text.count))
        }

        return text
    }

    private struct WordToken {
        let raw: String
        let lower: String
        let range: Range<String.Index>
    }

    private static func tokenizeWords(_ text: String) -> [WordToken] {
        guard let regex = try? NSRegularExpression(pattern: #"[\p{L}\p{N}]+(?:['’:-][\p{L}\p{N}]+)*"#) else {
            return []
        }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let range = Range(match.range, in: text) else { return nil }
            let raw = String(text[range])
            return WordToken(raw: raw, lower: raw.lowercased(), range: range)
        }
    }

    private static func looksLikeShortValueOverride(
        prefixTokens: [WordToken],
        suffixTokens: [WordToken]
    ) -> Bool {
        guard let prevLast = prefixTokens.last, let nextFirst = suffixTokens.first else { return false }

        // If both sides end/start with time/number/day/month, it's clearly a value override.
        if isTimeOrNumberWord(prevLast.lower) && isTimeOrNumberWord(nextFirst.lower) { return true }
        if isDayOrMonth(prevLast.lower) && isDayOrMonth(nextFirst.lower) { return true }

        // If suffix is a very short 1-2 word override (e.g. ", actually 3", ", actually Alex", ", actually Thursday"),
        // allow backtracking when the suffix doesn't start with a clause verb/subject.
        if suffixTokens.count <= 2 && !clauseStarterWords.contains(nextFirst.lower) {
            return true
        }

        // If both share a leading preposition within the last 3 tokens (e.g. "at 2, actually at 3").
        if prepositionWords.contains(nextFirst.lower) {
            let window = prefixTokens.suffix(4)
            if window.contains(where: { $0.lower == nextFirst.lower }) {
                return true
            }
        }

        return false
    }

    private static func wordsToBacktrack(
        prefixTokens: [WordToken],
        suffixTokens: [WordToken]
    ) -> Int {
        guard let nextFirst = suffixTokens.first else { return 0 }

        // 1. Repeated preposition pivot: "at 2, no wait, at 3" or "to John, I mean to Alex".
        if prepositionWords.contains(nextFirst.lower) {
            let maxLookback = min(prefixTokens.count, 5)
            for distance in 1...maxLookback {
                if prefixTokens[prefixTokens.count - distance].lower == nextFirst.lower {
                    return distance
                }
            }
        }

        // 2. Time/number override: "at 2 pm, no wait, 3 pm" or "at two, actually 3".
        if isTimeOrNumberWord(nextFirst.lower) {
            if prefixTokens.count >= 2,
               isMeridiem(prefixTokens[prefixTokens.count - 1].lower),
               isTimeOrNumberWord(prefixTokens[prefixTokens.count - 2].lower) {
                return 2
            }
            if let last = prefixTokens.last, isTimeOrNumberWord(last.lower) {
                return 1
            }
        }

        // 3. Day / month override: "meet friday no wait thursday at three pm".
        if isDayOrMonth(nextFirst.lower) {
            if let last = prefixTokens.last, isDayOrMonth(last.lower) {
                return 1
            }
        }

        // 4. General short replacement span (1–2 words before boundary preposition).
        var replacementCount = 0
        for token in suffixTokens.prefix(3) {
            if replacementCount > 0 && (prepositionWords.contains(token.lower) || conjunctionWords.contains(token.lower)) {
                break
            }
            replacementCount += 1
            if isDayOrMonth(token.lower) || isTimeOrNumberWord(token.lower) {
                break
            }
        }
        return min(max(1, replacementCount), min(2, prefixTokens.count))
    }

    // MARK: - Stage 3: Filler Words & Stutters

    private static func removeFillersAndStutters(_ input: String, style: WritingStyle) -> String {
        var text = input

        // Leading discourse fillers at start of utterance or sentence.
        let leadingPatterns = [
            #"(?i)(^|[.!?\n]\s*)(?:okay|ok)\s+so\b(?:,\s*|\s+)"#,
            #"(?i)(^|[.!?\n]\s*)(?:so|like|well)\s+(?:um+|uh+|erm+|hmm+)\b(?:,\s*|\s+)"#,
            #"(?i)(^|[.!?\n]\s*)(?:um+|uh+|erm+|hmm+)\s+(?:so|well)\b(?:,\s*|\s+)"#
        ]
        for pattern in leadingPatterns {
            text = replacingRegex(pattern, in: text, withTemplate: "$1")
        }

        // Standalone hesitation fillers everywhere (kept strict so natural casual words stay intact).
        let fillerPattern = #"(?i)(?:,\s*)?\b(?:um+|uh+|erm+|hmm+)\b(?:,\s*|\s*)"#
        text = replacingRegex(fillerPattern, in: text, withTemplate: " ")

        // Remove accidental immediate word stutters ("I I want" -> "I want", "the the" -> "the").
        text = removeImmediateStutters(text)

        // Clean stray leading punctuation left behind by filler deletion.
        text = replacingRegex(#"(?m)^\s*[,;:]+\s*"#, in: text, withTemplate: "")
        text = replacingRegex(#"([.!?])\s*[,;]+\s*"#, in: text, withTemplate: "$1 ")
        text = replacingRegex(#",\s*,"#, in: text, withTemplate: ",")

        _ = style
        return normalizeSpacing(text)
    }

    private static func removeImmediateStutters(_ input: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"(?i)\b([A-Za-z]+)\s+\1\b"#) else {
            return input
        }
        var text = input
        var didChange = true
        var guardCount = 0

        while didChange && guardCount < 16 {
            didChange = false
            guardCount += 1
            let matches = regex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: text),
                      let wordRange = Range(match.range(at: 1), in: text) else { continue }
                let firstWord = String(text[wordRange])
                if intentionalDoubles.contains(firstWord.lowercased()) { continue }
                text.replaceSubrange(fullRange, with: firstWord)
                didChange = true
            }
        }
        return text
    }

    // MARK: - Stage 4: Spoken Punctuation, Times, Lists

    private static func applySpokenFormatting(_ input: String) -> String {
        var text = input

        // Spoken newlines.
        text = replacingRegex(#"(?i)\s*\bnew\s+paragraph\b[.,]?\s*"#, in: text, withLiteral: "\n\n")
        text = replacingRegex(#"(?i)\s*\bnew\s+line\b[.,]?\s*"#, in: text, withLiteral: "\n")

        // Spoken time expressions ("three pm" -> "3 PM", "8 am" -> "8 AM", "three thirty pm" -> "3:30 PM").
        text = formatSpokenTimes(text)

        // Capitalize unambiguous days of the week and months.
        text = capitalizeCalendarProperNouns(text)

        // Numbered list structuring ("first ... second ... third ..." or "number one ... number two ...").
        text = formatNumberedLists(text)

        return text
    }

    private static func formatSpokenTimes(_ input: String) -> String {
        var text = input

        // Numeric hour + optional minutes + am/pm: "3 pm", "8:30 a.m.", "12pm"
        if let numericRegex = try? NSRegularExpression(
            pattern: #"(?i)\b(1[0-2]|[1-9])(?::([0-5][0-9]))?\s*(a\.?m\.?|p\.?m\.?)(?![\p{L}\p{N}])"#
        ) {
            let matches = numericRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: text),
                      let hourRange = Range(match.range(at: 1), in: text),
                      let meridiemRange = Range(match.range(at: 3), in: text) else { continue }
                let hour = String(text[hourRange])
                let meridiem = text[meridiemRange].lowercased().hasPrefix("a") ? "AM" : "PM"
                let replacement: String
                if let minRange = Range(match.range(at: 2), in: text) {
                    replacement = "\(hour):\(text[minRange]) \(meridiem)"
                } else {
                    replacement = "\(hour) \(meridiem)"
                }
                text.replaceSubrange(fullRange, with: replacement)
            }
        }

        // Word hour + optional spoken minutes ("thirty"/"fifteen"/"forty five") + am/pm: "three pm", "eight thirty am"
        let hourWords = "twelve|eleven|ten|nine|eight|seven|six|five|four|three|two|one"
        let spokenPattern = #"(?i)\b("# + hourWords + #")(?:\s+(fifteen|thirty|forty[\s-]five))?\s+(a\.?m\.?|p\.?m\.?)(?![\p{L}\p{N}])"#
        if let spokenRegex = try? NSRegularExpression(pattern: spokenPattern) {
            let matches = spokenRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let fullRange = Range(match.range, in: text),
                      let hourRange = Range(match.range(at: 1), in: text),
                      let meridiemRange = Range(match.range(at: 3), in: text),
                      let hourNum = spokenHourMap[text[hourRange].lowercased()] else { continue }
                let meridiem = text[meridiemRange].lowercased().hasPrefix("a") ? "AM" : "PM"
                let replacement: String
                if let minRange = Range(match.range(at: 2), in: text) {
                    let minKey = text[minRange].lowercased().replacingOccurrences(of: "-", with: " ")
                    let mins = spokenMinuteMap[minKey] ?? "00"
                    replacement = "\(hourNum):\(mins) \(meridiem)"
                } else {
                    replacement = "\(hourNum) \(meridiem)"
                }
                text.replaceSubrange(fullRange, with: replacement)
            }
        }

        return text
    }

    private static func capitalizeCalendarProperNouns(_ input: String) -> String {
        var text = input
        for proper in unambiguousCalendarNouns {
            let pattern = #"(?i)\b"# + proper.lowercased() + #"\b"#
            text = replacingRegex(pattern, in: text, withLiteral: proper)
        }
        return text
    }

    private static func formatNumberedLists(_ input: String) -> String {
        // Avoid re-formatting text that already has line breaks.
        guard !input.contains("\n") else { return input }

        let numberMarkerGroups: [[String]] = [
            ["number one", "number two", "number three", "number four", "number five"],
            ["number 1", "number 2", "number 3", "number 4", "number 5"],
            ["first", "second", "third", "fourth", "fifth"]
        ]

        for markers in numberMarkerGroups {
            if let formatted = tryFormatList(input, markers: markers) {
                return formatted
            }
        }
        return input
    }

    private static func tryFormatList(_ input: String, markers: [String]) -> String? {
        var found: [(markerIndex: Int, range: Range<String.Index>)] = []
        var searchStart = input.startIndex

        for (index, marker) in markers.enumerated() {
            let escaped = NSRegularExpression.escapedPattern(for: marker)
            // Require marker to appear at start or after whitespace/punctuation,
            // and for ordinal markers ("first", "second"), do NOT match after determiners ("the first", "my second").
            let pattern = #"(?i)(?<![\p{L}\p{N}])"# + escaped + #"(?:[,.:]\s*|\s+)"#
            guard let regex = try? NSRegularExpression(pattern: pattern),
                  let match = regex.firstMatch(in: input, range: NSRange(searchStart..., in: input)),
                  let fullRange = Range(match.range, in: input) else {
                break
            }

            if marker == "first" || marker == "second" || marker == "third" || marker == "fourth" || marker == "fifth" {
                let before = input[..<fullRange.lowerBound].trimmingCharacters(in: .whitespaces)
                if let lastWord = before.split(whereSeparator: { $0.isWhitespace }).last?.lowercased(),
                   ["the", "a", "an", "my", "our", "your", "his", "her", "their", "its", "this", "that", "real", "other", "next", "new", "same", "only", "very", "every", "each", "another"].contains(lastWord) {
                    return nil
                }
                if let previous = found.last {
                    let between = input[previous.range.upperBound..<fullRange.lowerBound].trimmingCharacters(in: .whitespaces)
                    if let lastSentenceEnd = between.lastIndex(where: { ".!?".contains($0) }) {
                        let afterBreak = between[between.index(after: lastSentenceEnd)...].trimmingCharacters(in: .whitespaces)
                        if !afterBreak.isEmpty {
                            return nil
                        }
                    }
                }
            }

            found.append((index, fullRange))
            searchStart = fullRange.upperBound
        }

        // Require at least items 1 and 2 in sequence.
        guard found.count >= 2, found[0].markerIndex == 0, found[1].markerIndex == 1 else {
            return nil
        }

        let intro = String(input[..<found[0].range.lowerBound])
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",")))

        var items: [String] = []
        for idx in found.indices {
            let contentStart = found[idx].range.upperBound
            let contentEnd = (idx + 1 < found.count) ? found[idx + 1].range.lowerBound : input.endIndex
            var item = String(input[contentStart..<contentEnd])
                .trimmingCharacters(in: .whitespacesAndNewlines)
            while let last = item.last, ",;".contains(last) {
                item.removeLast()
            }
            item = item.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !item.isEmpty else { return nil }
            items.append("\(idx + 1). \(capitalizeLeadingLetter(item))")
        }

        let listBody = items.joined(separator: "\n")
        if intro.isEmpty {
            return listBody
        }
        return "\(capitalizeLeadingLetter(intro))\n\(listBody)"
    }

    // MARK: - Stage 5: Developer Idioms

    private static func applyDeveloperIdioms(_ input: String) -> String {
        var text = input

        // Spoken CLI flags: "double dash force" -> "--force", "double dash" -> "--", "dash m" -> "-m"
        if let doubleDashArg = try? NSRegularExpression(pattern: #"(?i)\bdouble\s+dash\s+([a-zA-Z][a-zA-Z0-9_-]*)\b"#) {
            let matches = doubleDashArg.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let arg = Range(match.range(at: 1), in: text) else { continue }
                text.replaceSubrange(full, with: "--\(text[arg].lowercased())")
            }
        }
        text = replacingRegex(#"(?i)\bdouble\s+dash\b"#, in: text, withLiteral: "--")

        if let shortFlag = try? NSRegularExpression(pattern: #"(?i)\bdash\s+([a-zA-Z0-9])\b"#) {
            let matches = shortFlag.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let flag = Range(match.range(at: 1), in: text) else { continue }
                text.replaceSubrange(full, with: "-\(text[flag].lowercased())")
            }
        }

        // Spoken file extensions: "user service dot ts" -> "userService.ts", "main dot swift" -> "main.swift", "dot json" -> ".json"
        let extList = developerExtensions.joined(separator: "|")
        let twoWordFilePattern = #"(?i)\b([a-zA-Z_][a-zA-Z0-9_]*)\s+([a-zA-Z_][a-zA-Z0-9_]*)\s+dot\s+("# + extList + #")\b"#
        if let twoWordRegex = try? NSRegularExpression(pattern: twoWordFilePattern) {
            let matches = twoWordRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let firstRange = Range(match.range(at: 1), in: text),
                      let secondRange = Range(match.range(at: 2), in: text),
                      let extRange = Range(match.range(at: 3), in: text) else { continue }
                let first = String(text[firstRange])
                let second = String(text[secondRange])
                let ext = text[extRange].lowercased()

                if developerFilePrefixStopwords.contains(second.lowercased()) {
                    let replacement = "\(first) \(second) .\(ext)"
                    text.replaceSubrange(full, with: replacement)
                } else if developerFilePrefixStopwords.contains(first.lowercased()) {
                    // Only combine the second word with the extension (e.g. "open main dot swift" -> "open main.swift").
                    let replacement = "\(first) \(second).\(ext)"
                    text.replaceSubrange(full, with: replacement)
                } else {
                    let camel = first.lowercased() + second.prefix(1).uppercased() + second.dropFirst().lowercased()
                    text.replaceSubrange(full, with: "\(camel).\(ext)")
                }
            }
        }

        let oneWordFilePattern = #"(?i)\b([a-zA-Z_][a-zA-Z0-9_-]*)\s+dot\s+("# + extList + #")\b"#
        if let oneWordRegex = try? NSRegularExpression(pattern: oneWordFilePattern) {
            let matches = oneWordRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let nameRange = Range(match.range(at: 1), in: text),
                      let extRange = Range(match.range(at: 2), in: text) else { continue }
                let name = String(text[nameRange])
                let ext = text[extRange].lowercased()
                if developerFilePrefixStopwords.contains(name.lowercased()) {
                    text.replaceSubrange(full, with: "\(name) .\(ext)")
                } else {
                    text.replaceSubrange(full, with: "\(name).\(ext)")
                }
            }
        }

        let bareExtPattern = #"(?i)\bdot\s+("# + extList + #")\b"#
        if let bareExtRegex = try? NSRegularExpression(pattern: bareExtPattern) {
            let matches = bareExtRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
            for match in matches.reversed() {
                guard let full = Range(match.range, in: text),
                      let extRange = Range(match.range(at: 1), in: text) else { continue }
                text.replaceSubrange(full, with: ".\(text[extRange].lowercased())")
            }
        }

        return text
    }

    // MARK: - Stage 6: Dictionary & Custom App Rules

    private static func applyDictionaryAndRules(
        _ input: String,
        dictionary: [DictionaryEntry],
        customRule: CustomAppRule?
    ) -> String {
        var text = input

        // Collect all alias -> term and term -> term replacements, longest source first.
        var pairs: [(source: String, target: String)] = []
        for entry in dictionary {
            let canonical = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !canonical.isEmpty else { continue }
            for alias in entry.heardAs {
                let cleanAlias = alias.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanAlias.isEmpty {
                    pairs.append((cleanAlias, canonical))
                }
            }
            pairs.append((canonical, canonical))
        }
        if let customReplacements = customRule?.customReplacements {
            for (source, target) in customReplacements {
                let cleanSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
                if !cleanSource.isEmpty {
                    pairs.append((cleanSource, target))
                }
            }
        }

        pairs.sort { $0.source.count > $1.source.count }

        for (source, target) in pairs {
            let escaped = NSRegularExpression.escapedPattern(for: source)
            let pattern = #"(?i)(?<![\p{L}\p{N}_])"# + escaped + #"(?![\p{L}\p{N}_])"#
            text = replacingRegex(pattern, in: text, withLiteral: target)
        }

        // Work Chat / Slack @mentions when custom rule enables mentionNamesWithAt.
        if customRule?.mentionNamesWithAt == true {
            // Explicit "tag <Name>" -> "@<Name>"
            if let tagRegex = try? NSRegularExpression(pattern: #"(?i)\btag\s+([A-Za-z][A-Za-z0-9._-]*)\b"#) {
                let matches = tagRegex.matches(in: text, range: NSRange(text.startIndex..., in: text))
                for match in matches.reversed() {
                    guard let full = Range(match.range, in: text),
                          let nameRange = Range(match.range(at: 1), in: text) else { continue }
                    let name = String(text[nameRange])
                    text.replaceSubrange(full, with: "@\(name)")
                }
            }

            // Starred dictionary terms automatically receive @ prefix unless already tagged.
            let starredEntries = dictionary
                .filter { $0.starred && !$0.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                .sorted { $0.term.count > $1.term.count }
            for entry in starredEntries {
                let canonical = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
                let escaped = NSRegularExpression.escapedPattern(for: canonical)
                let pattern = #"(?i)(?<![@\p{L}\p{N}_])"# + escaped + #"(?![\p{L}\p{N}_])"#
                text = replacingRegex(pattern, in: text, withLiteral: "@\(canonical)")
            }
        }

        return text
    }

    // MARK: - Stage 7: Persona Style Polishing

    private static func applyStyle(
        _ input: String,
        style: WritingStyle,
        dictionary: [DictionaryEntry]
    ) -> String {
        var text = normalizeSpacing(input)
        guard !text.isEmpty else { return "" }

        // Always capitalize standalone English pronoun "I" and contractions ("I'm", "I'll", "I've", "I'd").
        text = capitalizePronounI(text)

        let protectedLowercaseTerms = Set(
            dictionary
                .map { $0.term.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && ($0.first?.isLowercase == true) }
        )

        switch style {
        case .clean:
            text = capitalizeSentenceStarts(text, protectedLowercase: protectedLowercaseTerms, preserveCodeIdentifiers: false)
            text = ensureTerminalPunctuationIfAppropriate(text, onlyForMultiWord: false)

        case .formal:
            text = capitalizeSentenceStarts(text, protectedLowercase: protectedLowercaseTerms, preserveCodeIdentifiers: false)
            text = ensureTerminalPunctuationIfAppropriate(text, onlyForMultiWord: false)

        case .casual:
            text = applyCasualStyle(text, dictionary: dictionary)

        case .developer:
            text = capitalizeSentenceStarts(text, protectedLowercase: protectedLowercaseTerms, preserveCodeIdentifiers: true)

        case .verbatim:
            break
        }

        return text
    }

    private static func applyCasualStyle(_ input: String, dictionary: [DictionaryEntry]) -> String {
        var text = input

        // Keep sentence starts after `.`, `?`, `!`, `\n` natural, then relax the opening letter.
        let uppercaseDictionaryTerms = Set(
            dictionary
                .map { $0.term.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { $0.first?.isUppercase == true }
                .map { $0.lowercased() }
        )

        if let firstWord = text.split(whereSeparator: { $0.isWhitespace }).first {
            let word = String(firstWord)
            let bareWord = word.trimmingCharacters(in: .punctuationCharacters)
            let isPronounI = bareWord == "I" || bareWord.hasPrefix("I'") || bareWord.hasPrefix("I’")
            let isAcronym = bareWord.count >= 2 && bareWord == bareWord.uppercased() && bareWord.contains(where: { $0.isLetter })
            let isCalendarProper = unambiguousCalendarNouns.contains { $0.caseInsensitiveCompare(bareWord) == .orderedSame }
            let isDictionaryProper = uppercaseDictionaryTerms.contains(bareWord.lowercased())

            if !isPronounI && !isAcronym && !isCalendarProper && !isDictionaryProper,
               let firstChar = text.first, firstChar.isUppercase {
                text = firstChar.lowercased() + text.dropFirst()
            }
        }

        // Strip stiff trailing period on short single-sentence casual messages.
        let wordCount = text.split(whereSeparator: { $0.isWhitespace }).count
        let internalSentenceEnders = text.dropLast().filter { ".!?\n".contains($0) }.count
        if wordCount <= 18 && internalSentenceEnders == 0 && text.hasSuffix(".") && !text.hasSuffix("...") {
            text.removeLast()
        }

        return text
    }

    private static func capitalizePronounI(_ input: String) -> String {
        var text = input
        text = replacingRegex(#"\bi\b"#, in: text, withLiteral: "I")
        text = replacingRegex(#"\bi('m|'ll|'ve|'d|’m|’ll|’ve|’d)\b"#, in: text, withTemplate: "I$1")
        return text
    }

    private static func capitalizeSentenceStarts(
        _ input: String,
        protectedLowercase: Set<String>,
        preserveCodeIdentifiers: Bool
    ) -> String {
        let lines = input.components(separatedBy: "\n")
        let processedLines = lines.map { line -> String in
            guard !line.isEmpty else { return line }
            var chars = Array(line)
            var shouldCapitalize = true
            var index = 0

            while index < chars.count {
                let ch = chars[index]
                if shouldCapitalize {
                    if ch.isWhitespace {
                        index += 1
                        continue
                    }
                    // Extract the token starting at `index`.
                    var end = index
                    while end < chars.count && !chars[end].isWhitespace {
                        end += 1
                    }
                    let token = String(chars[index..<end])
                    let cleanToken = token.trimmingCharacters(in: CharacterSet(charactersIn: ",.!?;:()[]\"'"))
                    let shouldPreserve = protectedLowercase.contains(cleanToken)
                        || (preserveCodeIdentifiers && looksLikeCodeIdentifier(token))

                    if !shouldPreserve && ch.isLetter && ch.isLowercase {
                        chars[index] = Character(ch.uppercased())
                    }
                    shouldCapitalize = false
                }

                if ".!?".contains(chars[index]) {
                    let nextIdx = index + 1
                    if nextIdx >= chars.count || chars[nextIdx].isWhitespace {
                        shouldCapitalize = true
                    }
                }
                index += 1
            }

            return String(chars)
        }
        return processedLines.joined(separator: "\n")
    }

    private static func looksLikeCodeIdentifier(_ token: String) -> Bool {
        if token.hasPrefix("-") || token.hasPrefix(".") || token.hasPrefix("/") || token.hasPrefix("@") {
            return true
        }
        if token.contains("_") || token.contains("::") || token.contains("->") || token.contains("/") {
            return true
        }
        // camelCase or dotted identifier (e.g. userService.ts, fooBar)
        let scalars = Array(token)
        if scalars.dropFirst().contains(where: { $0.isUppercase }) {
            return true
        }
        if token.contains(".") && !token.hasSuffix(".") {
            return true
        }
        return false
    }

    private static func ensureTerminalPunctuationIfAppropriate(_ text: String, onlyForMultiWord: Bool) -> String {
        guard !text.isEmpty else { return text }
        // Do not append periods to numbered/multiline lists or trailing URLs.
        if text.contains("\n") { return text }
        if let lastToken = text.split(whereSeparator: { $0.isWhitespace }).last,
           lastToken.contains("://") || lastToken.hasPrefix("www.") {
            return text
        }
        if onlyForMultiWord && text.split(whereSeparator: { $0.isWhitespace }).count < 2 {
            return text
        }
        guard let last = text.last else { return text }
        if ".!?:;…".contains(last) {
            return text
        }
        if last.isLetter || last.isNumber || last == ")" || last == "\"" || last == "'" {
            return text + "."
        }
        return text
    }

    private static func capitalizeLeadingLetter(_ text: String) -> String {
        guard let first = text.first, first.isLetter && first.isLowercase else { return text }
        return first.uppercased() + text.dropFirst()
    }

    // MARK: - Spacing & Regex Helpers

    private static func normalizeSpacing(_ input: String) -> String {
        let lines = input.components(separatedBy: "\n")
        let cleaned = lines.map { line -> String in
            var value = line
            value = replacingRegex(#"[ \t]+"#, in: value, withLiteral: " ")
            value = replacingRegex(#"\s+([,;:!?])"#, in: value, withTemplate: "$1")
            value = replacingRegex(#"\s+\.(?![\p{L}\p{N}])"#, in: value, withLiteral: ".")
            value = replacingRegex(#"([,;!?])([^\s\d.,;:!?)\]"'])"#, in: value, withTemplate: "$1 $2")
            return value.trimmingCharacters(in: .whitespaces)
        }
        return cleaned.joined(separator: "\n")
    }

    private static func replacingRegex(_ pattern: String, in input: String, withLiteral literal: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        let escaped = NSRegularExpression.escapedTemplate(for: literal)
        return regex.stringByReplacingMatches(
            in: input,
            range: NSRange(input.startIndex..., in: input),
            withTemplate: escaped
        )
    }

    private static func replacingRegex(_ pattern: String, in input: String, withTemplate template: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return input }
        return regex.stringByReplacingMatches(
            in: input,
            range: NSRange(input.startIndex..., in: input),
            withTemplate: template
        )
    }

    // MARK: - Lookup Tables

    private static func isTimeOrNumberWord(_ lower: String) -> Bool {
        if lower.allSatisfy({ $0.isNumber || $0 == ":" }) && lower.contains(where: { $0.isNumber }) {
            return true
        }
        return spokenHourMap[lower] != nil || ["zero", "thirteen", "fourteen", "fifteen", "twenty", "thirty", "forty", "fifty"].contains(lower)
    }

    private static func isMeridiem(_ lower: String) -> Bool {
        ["am", "pm", "a.m.", "p.m.", "a.m", "p.m"].contains(lower)
    }

    private static func isDayOrMonth(_ lower: String) -> Bool {
        dayAndMonthLower.contains(lower)
    }

    private static let spokenHourMap: [String: Int] = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6,
        "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12
    ]

    private static let spokenMinuteMap: [String: String] = [
        "fifteen": "15",
        "thirty": "30",
        "forty five": "45"
    ]

    private static let unambiguousCalendarNouns: [String] = [
        "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday",
        "January", "February", "April", "June", "July", "August", "September", "October", "November", "December"
    ]

    private static let dayAndMonthLower: Set<String> = [
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december",
        "today", "tomorrow", "yesterday"
    ]

    private static let prepositionWords: Set<String> = [
        "at", "on", "in", "to", "for", "by", "from", "with", "about", "after", "before", "until"
    ]

    private static let conjunctionWords: Set<String> = [
        "and", "or", "but", "so", "because", "then", "if", "when"
    ]

    private static let clauseStarterWords: Set<String> = [
        "send", "make", "let", "let's", "we", "i", "you", "they", "he", "she", "it",
        "please", "can", "could", "should", "would", "do", "don't", "check", "update"
    ]

    private static let intentionalDoubles: Set<String> = [
        "had", "that", "very", "no", "bye", "ha", "heh", "so", "blah"
    ]

    private static let developerExtensions: [String] = [
        "tsx", "jsx", "swift", "json", "yaml", "toml", "html", "scss", "java",
        "ts", "js", "py", "md", "rs", "go", "rb", "sh", "yml", "css", "sql", "env", "txt", "xml", "kt", "cpp", "h", "c"
    ]

    private static let developerFilePrefixStopwords: Set<String> = [
        "open", "edit", "read", "create", "delete", "check", "update", "fix", "run",
        "see", "file", "change", "modify", "save", "close", "show", "find", "search",
        "add", "remove", "inspect", "view", "in", "the", "a", "an", "to", "from",
        "and", "or", "into", "at", "of", "with", "for", "on", "my", "this", "that"
    ]
}
