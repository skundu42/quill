import Carbon
import Foundation
import ServiceManagement

@MainActor
final class AppPreferences: ObservableObject {
    static let shared = AppPreferences()

    private enum Key {
        static let onboardingComplete = "onboardingComplete"
        static let launchAtLogin = "launchAtLogin"
        static let showIndicator = "showIndicator"
        static let pillVisibility = "pillVisibility"
        static let pillPosition = "pillPosition"
        static let soundEffectsEnabled = "soundEffectsEnabled"
        static let dictationTrigger = "dictationTrigger"
        static let dictationMode = "dictationMode"
        static let insertionMode = "insertionMode"
        static let legacyShortcut = "shortcut"
        static let dictationShortcut = "dictationShortcut"
        static let pasteLastShortcut = "pasteLastShortcut"
        static let microphonePreference = "microphonePreference"
        static let languageCode = "languageCode"
        static let enableSmartCleanup = "enableSmartCleanup"
        static let enableParagraphFormatting = "enableParagraphFormatting"
        static let saveHistory = "saveHistory"
        static let privateMode = "privateMode"
        static let defaultStyle = "defaultStyle"
        static let categoryStyles = "categoryStyles"
        static let customAppRules = "customAppRules"
        static let dictionary = "dictionary"
        static let legacyVocabulary = "vocabulary"
        static let snippets = "snippets"
        static let legacyTranscriptionMode = "transcriptionMode"
        static let legacyTranscriptionProvider = "transcriptionProvider"
        static let legacyModel = "model"
    }

    private let defaults: UserDefaults

    @Published var onboardingComplete: Bool { didSet { defaults.set(onboardingComplete, forKey: Key.onboardingComplete) } }
    @Published var launchAtLogin: Bool { didSet { defaults.set(launchAtLogin, forKey: Key.launchAtLogin) } }
    @Published var pillVisibility: PillVisibility {
        didSet {
            defaults.set(pillVisibility.rawValue, forKey: Key.pillVisibility)
            defaults.set(pillVisibility != .hidden, forKey: Key.showIndicator)
        }
    }
    @Published var pillPosition: PillPosition { didSet { defaults.set(pillPosition.rawValue, forKey: Key.pillPosition) } }
    @Published var soundEffectsEnabled: Bool { didSet { defaults.set(soundEffectsEnabled, forKey: Key.soundEffectsEnabled) } }
    @Published var dictationTrigger: DictationTrigger { didSet { defaults.set(dictationTrigger.rawValue, forKey: Key.dictationTrigger) } }
    @Published var dictationMode: DictationMode { didSet { defaults.set(dictationMode.rawValue, forKey: Key.dictationMode) } }
    @Published var insertionMode: InsertionMode { didSet { defaults.set(insertionMode.rawValue, forKey: Key.insertionMode) } }
    @Published var dictationShortcut: KeyboardShortcut { didSet { persist(dictationShortcut, forKey: Key.dictationShortcut) } }
    @Published var pasteLastShortcut: KeyboardShortcut { didSet { persist(pasteLastShortcut, forKey: Key.pasteLastShortcut) } }
    @Published var microphonePreference: MicrophonePreference? {
        didSet {
            if let microphonePreference {
                persist(microphonePreference, forKey: Key.microphonePreference)
            } else {
                defaults.removeObject(forKey: Key.microphonePreference)
            }
        }
    }
    @Published var languageCode: String { didSet { defaults.set(languageCode, forKey: Key.languageCode) } }
    @Published var enableSmartCleanup: Bool { didSet { defaults.set(enableSmartCleanup, forKey: Key.enableSmartCleanup) } }
    @Published var enableParagraphFormatting: Bool { didSet { defaults.set(enableParagraphFormatting, forKey: Key.enableParagraphFormatting) } }
    @Published var saveHistory: Bool { didSet { defaults.set(saveHistory, forKey: Key.saveHistory) } }
    @Published var privateMode: Bool { didSet { defaults.set(privateMode, forKey: Key.privateMode) } }
    @Published var defaultStyle: WritingStyle { didSet { defaults.set(defaultStyle.rawValue, forKey: Key.defaultStyle) } }
    @Published var categoryStyles: [AppCategory: WritingStyle] { didSet { persist(categoryStyles, forKey: Key.categoryStyles) } }
    @Published var customAppRules: [CustomAppRule] { didSet { persist(customAppRules, forKey: Key.customAppRules) } }
    @Published var dictionary: [DictionaryEntry] { didSet { persist(dictionary, forKey: Key.dictionary) } }
    @Published var snippets: [VoiceSnippet] { didSet { persist(snippets, forKey: Key.snippets) } }
    @Published var launchAtLoginError: String?

    var showIndicator: Bool {
        get { pillVisibility != .hidden }
        set { pillVisibility = newValue ? .whileDictating : .hidden }
    }

    var activeTriggerTitle: String {
        dictationTrigger == .fnKey ? "fn" : dictationShortcut.title
    }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        onboardingComplete = defaults.bool(forKey: Key.onboardingComplete)
        launchAtLogin = defaults.bool(forKey: Key.launchAtLogin)

        if let rawVisibility = defaults.string(forKey: Key.pillVisibility),
           let parsed = PillVisibility(rawValue: rawVisibility) {
            pillVisibility = parsed
        } else {
            let legacyShow = defaults.object(forKey: Key.showIndicator) as? Bool ?? true
            pillVisibility = legacyShow ? .whileDictating : .hidden
        }

        pillPosition = PillPosition(rawValue: defaults.string(forKey: Key.pillPosition) ?? "") ?? .bottomCenter
        soundEffectsEnabled = defaults.object(forKey: Key.soundEffectsEnabled) as? Bool ?? true

        dictationShortcut = Self.loadShortcut(
            defaults: defaults,
            key: Key.dictationShortcut,
            fallback: Self.legacyShortcut(from: defaults.string(forKey: Key.legacyShortcut))
        )
        pasteLastShortcut = Self.loadShortcut(
            defaults: defaults,
            key: Key.pasteLastShortcut,
            fallback: .defaultPasteLast
        )

        if let rawTrigger = defaults.string(forKey: Key.dictationTrigger),
           let parsedTrigger = DictationTrigger(rawValue: rawTrigger) {
            dictationTrigger = parsedTrigger
        } else {
            dictationTrigger = .fnKey
        }

        dictationMode = DictationMode(rawValue: defaults.string(forKey: Key.dictationMode) ?? "") ?? .hybrid
        insertionMode = InsertionMode(rawValue: defaults.string(forKey: Key.insertionMode) ?? "") ?? .direct
        microphonePreference = Self.decode(MicrophonePreference.self, from: defaults.data(forKey: Key.microphonePreference))

        let rawLang = defaults.string(forKey: Key.languageCode) ?? ""
        languageCode = Self.normalizeLegacyLanguageCode(rawLang)

        if defaults.object(forKey: Key.enableSmartCleanup) != nil {
            enableSmartCleanup = defaults.bool(forKey: Key.enableSmartCleanup)
        } else {
            enableSmartCleanup = defaults.string(forKey: Key.legacyTranscriptionMode) != "VERBATIM"
        }

        enableParagraphFormatting = defaults.object(forKey: Key.enableParagraphFormatting) as? Bool ?? true
        saveHistory = defaults.object(forKey: Key.saveHistory) as? Bool ?? true
        privateMode = defaults.bool(forKey: Key.privateMode)

        if let rawStyle = defaults.string(forKey: Key.defaultStyle),
           let parsedStyle = WritingStyle(rawValue: rawStyle) {
            defaultStyle = parsedStyle
        } else {
            defaultStyle = defaults.string(forKey: Key.legacyTranscriptionMode) == "VERBATIM" ? .verbatim : .clean
        }

        if let savedCategoryStyles = Self.decode([AppCategory: WritingStyle].self, from: defaults.data(forKey: Key.categoryStyles)) {
            categoryStyles = savedCategoryStyles
        } else {
            categoryStyles = Dictionary(uniqueKeysWithValues: AppCategory.allCases.map { ($0, $0.defaultStyle) })
        }

        customAppRules = Self.decode([CustomAppRule].self, from: defaults.data(forKey: Key.customAppRules)) ?? []

        if let savedDictionary = Self.decode([DictionaryEntry].self, from: defaults.data(forKey: Key.dictionary)) {
            dictionary = savedDictionary
        } else if let legacyTerms = defaults.stringArray(forKey: Key.legacyVocabulary), !legacyTerms.isEmpty {
            dictionary = legacyTerms.map { DictionaryEntry(term: $0) }
        } else {
            dictionary = []
        }

        snippets = Self.decode([VoiceSnippet].self, from: defaults.data(forKey: Key.snippets)) ?? []

        // Persist migrated defaults and clean obsolete v1 model/provider keys
        defaults.set(Self.encode(dictationShortcut), forKey: Key.dictationShortcut)
        defaults.set(Self.encode(pasteLastShortcut), forKey: Key.pasteLastShortcut)
        defaults.removeObject(forKey: Key.legacyShortcut)
        defaults.removeObject(forKey: Key.legacyTranscriptionProvider)
        defaults.removeObject(forKey: Key.legacyModel)
    }

    func style(for category: AppCategory) -> WritingStyle {
        categoryStyles[category] ?? category.defaultStyle
    }

    func setStyle(_ style: WritingStyle, for category: AppCategory) {
        var updated = categoryStyles
        updated[category] = style
        categoryStyles = updated
    }

    func resolvedStyle(forBundleID bundleID: String) -> (style: WritingStyle, rule: CustomAppRule?) {
        if !enableSmartCleanup {
            return (.verbatim, nil)
        }
        let lower = bundleID.lowercased()
        if let rule = customAppRules.first(where: { $0.appBundleID.lowercased() == lower }) {
            return (rule.style, rule)
        }
        let category = AppCategory.classify(bundleID: bundleID)
        let style = category == .other ? defaultStyle : (categoryStyles[category] ?? category.defaultStyle)
        return (style, nil)
    }

    func addDictionaryTerm(_ term: String, heardAs: [String] = []) {
        let trimmed = term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let cleanedAliases = heardAs
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.caseInsensitiveCompare(trimmed) != .orderedSame }
        if let index = dictionary.firstIndex(where: { $0.term.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            var existing = dictionary[index]
            for alias in cleanedAliases where !existing.heardAs.contains(where: { $0.caseInsensitiveCompare(alias) == .orderedSame }) {
                existing.heardAs.append(alias)
            }
            dictionary[index] = existing
        } else {
            dictionary.insert(DictionaryEntry(term: trimmed, heardAs: cleanedAliases), at: 0)
        }
    }

    func removeDictionaryEntry(id: UUID) {
        dictionary.removeAll { $0.id == id }
    }

    func addSnippet(cue: String, expansion: String) {
        let cleanCue = cue.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanExpansion = expansion.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanCue.isEmpty, !cleanExpansion.isEmpty else { return }
        snippets.insert(VoiceSnippet(cue: cleanCue, expansion: cleanExpansion), at: 0)
    }

    func removeSnippet(id: UUID) {
        snippets.removeAll { $0.id == id }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = enabled
            launchAtLoginError = nil
        } catch {
            launchAtLogin = false
            launchAtLoginError = "Launch at login is available after Quill is moved to Applications."
        }
    }

    private func persist<T: Encodable>(_ value: T, forKey key: String) {
        defaults.set(Self.encode(value), forKey: key)
    }

    static func normalizeLegacyLanguageCode(_ code: String) -> String {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return "" }
        switch trimmed {
        case "en-US", "en-GB", "en-IN": return "en"
        case "hi-IN": return "hi"
        case "bn-IN": return "bn"
        case "es-ES", "es-MX": return "es"
        case "fr-FR": return "fr"
        case "de-DE": return "de"
        case "ja-JP": return "ja"
        default: return trimmed
        }
    }

    private static func loadShortcut(
        defaults: UserDefaults,
        key: String,
        fallback: KeyboardShortcut
    ) -> KeyboardShortcut {
        guard let shortcut = decode(KeyboardShortcut.self, from: defaults.data(forKey: key)),
              shortcut.isValid else { return fallback }
        return shortcut
    }

    private static func legacyShortcut(from rawValue: String?) -> KeyboardShortcut {
        switch rawValue {
        case "controlSpace":
            KeyboardShortcut(keyCode: UInt32(kVK_Space), modifiers: [.control])
        case "commandShiftSpace":
            KeyboardShortcut(keyCode: UInt32(kVK_Space), modifiers: [.command, .shift])
        default:
            .defaultDictation
        }
    }

    private static func encode<T: Encodable>(_ value: T) -> Data? {
        try? JSONEncoder().encode(value)
    }

    private static func decode<T: Decodable>(_ type: T.Type, from data: Data?) -> T? {
        guard let data else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
