import Carbon
import XCTest
@testable import Quill

@MainActor
final class AppPreferencesTests: XCTestCase {
    private func makeDefaults() -> (suiteName: String, defaults: UserDefaults) {
        let suiteName = "AppPreferencesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (suiteName, defaults)
    }

    func testFreshInstallDefaults() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = AppPreferences(defaults: defaults)

        XCTAssertFalse(preferences.onboardingComplete)
        XCTAssertEqual(preferences.dictationTrigger, .fnKey)
        XCTAssertEqual(preferences.dictationMode, .hybrid)
        XCTAssertEqual(preferences.insertionMode, .direct)
        XCTAssertEqual(preferences.pillVisibility, .whileDictating)
        XCTAssertEqual(preferences.pillPosition, .bottomCenter)
        XCTAssertTrue(preferences.showIndicator)
        XCTAssertTrue(preferences.soundEffectsEnabled)
        XCTAssertEqual(preferences.languageCode, "")
        XCTAssertTrue(preferences.enableSmartCleanup)
        XCTAssertTrue(preferences.enableParagraphFormatting)
        XCTAssertTrue(preferences.saveHistory)
        XCTAssertFalse(preferences.privateMode)
        XCTAssertEqual(preferences.defaultStyle, .clean)
        XCTAssertEqual(preferences.dictationShortcut, .defaultDictation)
        XCTAssertEqual(preferences.pasteLastShortcut, .defaultPasteLast)
        XCTAssertNil(preferences.microphonePreference)
        XCTAssertTrue(preferences.dictionary.isEmpty)
        XCTAssertTrue(preferences.snippets.isEmpty)
        XCTAssertTrue(preferences.customAppRules.isEmpty)
        XCTAssertEqual(preferences.activeTriggerTitle, "fn")
        XCTAssertNotNil(defaults.data(forKey: "dictationShortcut"))
        XCTAssertNotNil(defaults.data(forKey: "pasteLastShortcut"))
    }

    func testV1MigrationMapsLegacySettingsAndCleansObsoleteKeys() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(["Quill", "TinyASR"], forKey: "vocabulary")
        defaults.set("en-US", forKey: "languageCode")
        defaults.set(false, forKey: "showIndicator")
        defaults.set("VERBATIM", forKey: "transcriptionMode")
        defaults.set("commandShiftSpace", forKey: "shortcut")
        defaults.set("legacy-provider", forKey: "transcriptionProvider")
        defaults.set("legacy-model", forKey: "model")

        let preferences = AppPreferences(defaults: defaults)

        XCTAssertEqual(preferences.dictionary.map(\.term), ["Quill", "TinyASR"])
        XCTAssertEqual(preferences.languageCode, "en")
        XCTAssertEqual(preferences.pillVisibility, .hidden)
        XCTAssertFalse(preferences.showIndicator)
        XCTAssertFalse(preferences.enableSmartCleanup)
        XCTAssertEqual(preferences.defaultStyle, .verbatim)
        XCTAssertEqual(
            preferences.dictationShortcut,
            KeyboardShortcut(keyCode: UInt32(kVK_Space), modifiers: [.command, .shift])
        )
        XCTAssertNil(defaults.object(forKey: "shortcut"))
        XCTAssertNil(defaults.object(forKey: "transcriptionProvider"))
        XCTAssertNil(defaults.object(forKey: "model"))
    }

    func testLegacyLanguageCodesNormalizeToTinyASRCodes() {
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode(""), "")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("en-US"), "en")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("en-GB"), "en")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("en-IN"), "en")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("hi-IN"), "hi")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("bn-IN"), "bn")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("es-ES"), "es")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("es-MX"), "es")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("fr-FR"), "fr")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("de-DE"), "de")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("ja-JP"), "ja")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("ta"), "ta")
        XCTAssertEqual(AppPreferences.normalizeLegacyLanguageCode("zh-Hans"), "zh-Hans")

        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("hi-IN", forKey: "languageCode")
        XCTAssertEqual(AppPreferences(defaults: defaults).languageCode, "hi")
    }

    func testLegacyControlSpaceShortcutMigrates() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set("controlSpace", forKey: "shortcut")

        let preferences = AppPreferences(defaults: defaults)

        XCTAssertEqual(
            preferences.dictationShortcut,
            KeyboardShortcut(keyCode: UInt32(kVK_Space), modifiers: [.control])
        )
        XCTAssertNil(defaults.object(forKey: "shortcut"))
    }

    func testMalformedShortcutDataUsesSafeDefaults() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data("not-json".utf8), forKey: "dictationShortcut")
        defaults.set(Data("not-json".utf8), forKey: "pasteLastShortcut")

        let preferences = AppPreferences(defaults: defaults)

        XCTAssertEqual(preferences.dictationShortcut, .defaultDictation)
        XCTAssertEqual(preferences.pasteLastShortcut, .defaultPasteLast)
    }

    func testPreferencesPersistAcrossReload() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let customShortcut = KeyboardShortcut(keyCode: UInt32(kVK_ANSI_K), modifiers: [.command, .control])

        var preferences: AppPreferences? = AppPreferences(defaults: defaults)
        preferences?.onboardingComplete = true
        preferences?.dictationTrigger = .customShortcut
        preferences?.dictationMode = .toggle
        preferences?.insertionMode = .clipboard
        preferences?.pillVisibility = .alwaysVisible
        preferences?.pillPosition = .topCenter
        preferences?.languageCode = "hi"
        preferences?.enableSmartCleanup = false
        preferences?.enableParagraphFormatting = false
        preferences?.saveHistory = false
        preferences?.privateMode = true
        preferences?.defaultStyle = .formal
        preferences?.dictationShortcut = customShortcut
        preferences?.microphonePreference = MicrophonePreference(uid: "input-1", name: "Studio Mic")
        preferences = nil

        let reloaded = AppPreferences(defaults: defaults)
        XCTAssertTrue(reloaded.onboardingComplete)
        XCTAssertEqual(reloaded.dictationTrigger, .customShortcut)
        XCTAssertEqual(reloaded.activeTriggerTitle, customShortcut.title)
        XCTAssertEqual(reloaded.dictationMode, .toggle)
        XCTAssertEqual(reloaded.insertionMode, .clipboard)
        XCTAssertEqual(reloaded.pillVisibility, .alwaysVisible)
        XCTAssertEqual(reloaded.pillPosition, .topCenter)
        XCTAssertEqual(reloaded.languageCode, "hi")
        XCTAssertFalse(reloaded.enableSmartCleanup)
        XCTAssertFalse(reloaded.enableParagraphFormatting)
        XCTAssertFalse(reloaded.saveHistory)
        XCTAssertTrue(reloaded.privateMode)
        XCTAssertEqual(reloaded.defaultStyle, .formal)
        XCTAssertEqual(reloaded.dictationShortcut, customShortcut)
        XCTAssertEqual(
            reloaded.microphonePreference,
            MicrophonePreference(uid: "input-1", name: "Studio Mic")
        )
    }

    func testResolvedStyleRespectsSmartCleanupCustomRulesAndAppCategories() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = AppPreferences(defaults: defaults)

        // Default category mappings
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.apple.MobileSMS").style, .casual)
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.tinyspeck.slackmacgap").style, .clean)
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.apple.mail").style, .formal)
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.microsoft.VSCode").style, .developer)
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.apple.Notes").style, .clean)
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.unknown.browser").style, .clean)

        // Default style applies to `.other` category
        preferences.defaultStyle = .formal
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.unknown.browser").style, .formal)

        // Category override applies to matching category
        preferences.setStyle(.casual, for: .workChat)
        XCTAssertEqual(preferences.resolvedStyle(forBundleID: "com.tinyspeck.slackmacgap").style, .casual)

        // Custom app rule takes precedence over category (case-insensitive bundle ID)
        let slackRule = CustomAppRule(
            appBundleID: "com.tinyspeck.SlackMacGap",
            appName: "Slack",
            style: .formal,
            mentionNamesWithAt: true
        )
        preferences.customAppRules = [slackRule]
        let resolvedCustom = preferences.resolvedStyle(forBundleID: "com.tinyspeck.slackmacgap")
        XCTAssertEqual(resolvedCustom.style, .formal)
        XCTAssertEqual(resolvedCustom.rule?.id, slackRule.id)

        // Disabling smart cleanup forces verbatim with no custom rule
        preferences.enableSmartCleanup = false
        let resolvedDisabled = preferences.resolvedStyle(forBundleID: "com.tinyspeck.slackmacgap")
        XCTAssertEqual(resolvedDisabled.style, .verbatim)
        XCTAssertNil(resolvedDisabled.rule)
    }

    func testAddDictionaryTermMergesAliasesCaseInsensitivelyAndPersists() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = AppPreferences(defaults: defaults)
        preferences.addDictionaryTerm("   ", heardAs: ["ignored"])
        XCTAssertTrue(preferences.dictionary.isEmpty)

        preferences.addDictionaryTerm("Siddharth", heardAs: ["Sidharth", "siddharth", "  "])
        XCTAssertEqual(preferences.dictionary.count, 1)
        XCTAssertEqual(preferences.dictionary[0].term, "Siddharth")
        XCTAssertEqual(preferences.dictionary[0].heardAs, ["Sidharth"])

        // Adding same term with different casing merges new unique aliases without duplicating entry
        preferences.addDictionaryTerm("siddharth", heardAs: ["Sidharth", "Sid"])
        XCTAssertEqual(preferences.dictionary.count, 1)
        XCTAssertEqual(preferences.dictionary[0].heardAs, ["Sidharth", "Sid"])

        let reloaded = AppPreferences(defaults: defaults)
        XCTAssertEqual(reloaded.dictionary.count, 1)
        XCTAssertEqual(reloaded.dictionary[0].term, "Siddharth")
        XCTAssertEqual(reloaded.dictionary[0].heardAs, ["Sidharth", "Sid"])

        preferences.removeDictionaryEntry(id: preferences.dictionary[0].id)
        XCTAssertTrue(preferences.dictionary.isEmpty)
    }

    func testAddAndRemoveSnippetPersists() {
        let (suiteName, defaults) = makeDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let preferences = AppPreferences(defaults: defaults)
        preferences.addSnippet(cue: "  ", expansion: "https://example.com")
        preferences.addSnippet(cue: "my link", expansion: "   ")
        XCTAssertTrue(preferences.snippets.isEmpty)

        preferences.addSnippet(cue: " my calendar link ", expansion: " https://cal.com/alex ")
        XCTAssertEqual(preferences.snippets.count, 1)
        XCTAssertEqual(preferences.snippets[0].cue, "my calendar link")
        XCTAssertEqual(preferences.snippets[0].expansion, "https://cal.com/alex")
        XCTAssertTrue(preferences.snippets[0].isEnabled)

        let reloaded = AppPreferences(defaults: defaults)
        XCTAssertEqual(reloaded.snippets.count, 1)
        XCTAssertEqual(reloaded.snippets[0].cue, "my calendar link")

        preferences.removeSnippet(id: preferences.snippets[0].id)
        XCTAssertTrue(preferences.snippets.isEmpty)
    }
}
