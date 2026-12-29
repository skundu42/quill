import XCTest
@testable import Quill

final class TranscriptFormatterTests: XCTestCase {
    // MARK: - Empty & Verbatim

    func testEmptyAndWhitespaceInputsReturnEmpty() {
        let context = TranscriptFormatter.FormattingContext(style: .clean)
        XCTAssertEqual(TranscriptFormatter.format("", context: context), "")
        XCTAssertEqual(TranscriptFormatter.format("   \n\t  ", context: context), "")
    }

    func testVerbatimStylePreservesRawTextWithOuterTrimOnly() {
        let context = TranscriptFormatter.FormattingContext(
            style: .verbatim,
            dictionary: [DictionaryEntry(term: "Siddharth", heardAs: ["Sidharth"])],
            snippets: [VoiceSnippet(cue: "my calendar link", expansion: "https://cal.com/alex")]
        )
        let raw = "  so um friday, no wait, thursday ask sidharth for my calendar link  "
        XCTAssertEqual(
            TranscriptFormatter.format(raw, context: context),
            "so um friday, no wait, thursday ask sidharth for my calendar link"
        )
    }

    // MARK: - Filler Removal & Stutters

    func testRemovesHesitationFillersLeadingDiscourseFillersAndStutters() {
        let clean = TranscriptFormatter.FormattingContext(style: .clean)

        XCTAssertEqual(
            TranscriptFormatter.format("um I think uh we should erm ship it", context: clean),
            "I think we should ship it."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("okay so let's review the roadmap", context: clean),
            "Let's review the roadmap."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("so um quick update on the launch", context: clean),
            "Quick update on the launch."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("I I want to check the the build", context: clean),
            "I want to check the build."
        )
        // Intentional English doubles must not be collapsed.
        XCTAssertEqual(
            TranscriptFormatter.format("I think that that was very very helpful", context: clean),
            "I think that that was very very helpful."
        )
        // Filler-only utterance cleans to empty string.
        XCTAssertEqual(
            TranscriptFormatter.format("um uh erm hmm", context: clean),
            ""
        )
    }

    // MARK: - Self-Correction Backtracking

    func testSelfCorrectionBacktrackingForDayTimePrepositionAndScratchThat() {
        let clean = TranscriptFormatter.FormattingContext(style: .clean)

        XCTAssertEqual(
            TranscriptFormatter.format("let's meet friday, no wait, thursday at three pm", context: clean),
            "Let's meet Thursday at 3 PM."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("let's meet at 2, actually 3", context: clean),
            "Let's meet at 3."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("send it to John, I mean to Alex", context: clean),
            "Send it to Alex."
        )
        XCTAssertEqual(
            TranscriptFormatter.format(
                "First sentence. Wrong second sentence, scratch that. Real second sentence",
                context: clean
            ),
            "First sentence. Real second sentence."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("ignore this whole thing scratch that", context: clean),
            ""
        )
    }

    func testNaturalActuallySentencesAreNotCorrupted() {
        let clean = TranscriptFormatter.FormattingContext(style: .clean)

        XCTAssertEqual(
            TranscriptFormatter.format("Actually, I think that works.", context: clean),
            "Actually, I think that works."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("It was late, actually I think we should reschedule", context: clean),
            "It was late, actually I think we should reschedule."
        )
    }

    // MARK: - Spoken Punctuation, Times, and Lists

    func testSpokenNewLineNewParagraphTimesAndNumberedLists() {
        let clean = TranscriptFormatter.FormattingContext(style: .clean)

        XCTAssertEqual(
            TranscriptFormatter.format("hello team new line check the notes new paragraph thanks", context: clean),
            "Hello team\nCheck the notes\n\nThanks"
        )
        XCTAssertEqual(
            TranscriptFormatter.format("call me at three pm or eight thirty am", context: clean),
            "Call me at 3 PM or 8:30 AM."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("tasks: first write tests, second ship release", context: clean),
            "Tasks:\n1. Write tests\n2. Ship release"
        )
    }

    // MARK: - Personal Dictionary

    func testDictionaryHeardAsAndExactCasing() {
        let dictionary = [
            DictionaryEntry(term: "Siddharth", heardAs: ["Sidharth"]),
            DictionaryEntry(term: "userService.ts"),
            DictionaryEntry(term: "TinyASR", heardAs: ["tiny a s r"]),
        ]
        let context = TranscriptFormatter.FormattingContext(style: .clean, dictionary: dictionary)

        XCTAssertEqual(
            TranscriptFormatter.format("ask sidharth about userservice.ts and tiny a s r", context: context),
            "Ask Siddharth about userService.ts and TinyASR."
        )

        // Lowercase dictionary terms at sentence start keep their exact casing.
        XCTAssertEqual(
            TranscriptFormatter.format("userservice.ts needs unit tests", context: context),
            "userService.ts needs unit tests."
        )
    }

    // MARK: - Voice Snippets

    func testVoiceSnippetsExpandFullUtteranceInlineAndIgnoreDisabled() {
        let enabledSnippet = VoiceSnippet(
            cue: "my calendar link",
            expansion: "https://cal.com/quill",
            isEnabled: true
        )
        let enabledContext = TranscriptFormatter.FormattingContext(
            style: .clean,
            snippets: [enabledSnippet]
        )

        // Exact full utterance bypasses punctuation rewriting.
        XCTAssertEqual(
            TranscriptFormatter.format("my calendar link", context: enabledContext),
            "https://cal.com/quill"
        )
        // Leading filler before full-utterance snippet still expands verbatim.
        XCTAssertEqual(
            TranscriptFormatter.format("um my calendar link", context: enabledContext),
            "https://cal.com/quill"
        )
        // Inline snippet expansion preserves trailing URL without adding a period.
        XCTAssertEqual(
            TranscriptFormatter.format("book a slot at my calendar link", context: enabledContext),
            "Book a slot at https://cal.com/quill"
        )

        // Disabled snippet is ignored.
        let disabledSnippet = VoiceSnippet(
            cue: "my calendar link",
            expansion: "https://cal.com/quill",
            isEnabled: false
        )
        let disabledContext = TranscriptFormatter.FormattingContext(
            style: .clean,
            snippets: [disabledSnippet]
        )
        XCTAssertEqual(
            TranscriptFormatter.format("my calendar link", context: disabledContext),
            "My calendar link."
        )
    }

    // MARK: - App-Aware Writing Styles & Custom App Rules

    func testCasualStyleUsesLowercaseOpeningAndOmitsTrailingPeriod() {
        let casual = TranscriptFormatter.FormattingContext(style: .casual)

        XCTAssertEqual(
            TranscriptFormatter.format("Hey um are you coming to dinner tonight.", context: casual),
            "hey are you coming to dinner tonight"
        )
        // Standalone pronoun "I" stays capitalized even in casual mode.
        XCTAssertEqual(
            TranscriptFormatter.format("i am on my way.", context: casual),
            "I am on my way"
        )
    }

    func testFormalStyleCapitalizesSentencesAndEnsuresTerminalPunctuation() {
        let formal = TranscriptFormatter.FormattingContext(style: .formal)

        XCTAssertEqual(
            TranscriptFormatter.format("hi team. the quarterly report is ready", context: formal),
            "Hi team. The quarterly report is ready."
        )
    }

    func testDeveloperStyleFormatsFlagsFileExtensionsAndPreservesIdentifiers() {
        let developer = TranscriptFormatter.FormattingContext(style: .developer)

        XCTAssertEqual(
            TranscriptFormatter.format(
                "open user service dot ts and run git commit dash m fixed auth",
                context: developer
            ),
            "Open userService.ts and run git commit -m fixed auth"
        )
        XCTAssertEqual(
            TranscriptFormatter.format("git push double dash force", context: developer),
            "Git push --force"
        )
        XCTAssertEqual(
            TranscriptFormatter.format("open main dot swift and check dot ts files", context: developer),
            "Open main.swift and check .ts files"
        )
        // Code identifier at start of utterance stays uncapitalized.
        XCTAssertEqual(
            TranscriptFormatter.format("userService.ts exports fetchUser", context: developer),
            "userService.ts exports fetchUser"
        )
    }

    func testMentionNamesWithAtFormatsTagAndStarredDictionaryEntries() {
        let slackRule = CustomAppRule(
            appBundleID: "com.tinyspeck.slackmacgap",
            appName: "Slack",
            style: .clean,
            mentionNamesWithAt: true,
            customReplacements: ["p0": "P0"]
        )
        let dictionary = [
            DictionaryEntry(term: "Anika", starred: true),
            DictionaryEntry(term: "Quill", starred: false),
        ]
        let context = TranscriptFormatter.FormattingContext(
            style: .clean,
            dictionary: dictionary,
            customRule: slackRule
        )

        XCTAssertEqual(
            TranscriptFormatter.format("please tag Priya on this p0 issue", context: context),
            "Please @Priya on this P0 issue."
        )
        XCTAssertEqual(
            TranscriptFormatter.format("ask anika to review quill", context: context),
            "Ask @Anika to review Quill."
        )
    }

    func testSmartCleanupDisabledStillAppliesSnippetsAndDictionaryWithoutFillerOrStyleEdits() {
        let context = TranscriptFormatter.FormattingContext(
            style: .clean,
            dictionary: [DictionaryEntry(term: "Siddharth", heardAs: ["Sidharth"])],
            snippets: [VoiceSnippet(cue: "my calendar link", expansion: "https://cal.com/quill")],
            enableSmartCleanup: false
        )

        XCTAssertEqual(
            TranscriptFormatter.format("um ask sidharth for my calendar link", context: context),
            "um ask Siddharth for https://cal.com/quill"
        )
    }
}
