import Foundation

enum TinyASRPackCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case popular
    case indian
    case european
    case asian
    case middleEastAfrica

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .popular: "Popular"
        case .indian: "Indian & South Asian"
        case .european: "European"
        case .asian: "East, Southeast & Central Asian"
        case .middleEastAfrica: "Middle East & Africa"
        }
    }
}

struct TinyASRLanguagePack: Identifiable, Codable, Hashable, Sendable {
    let id: String
    let fileName: String
    let compressedFileName: String
    let displayName: String
    let languageCodes: [String]
    let sizeMB: Double
    let category: TinyASRPackCategory
    let downloadURL: URL

    init(
        id: String,
        fileName: String,
        displayName: String,
        languageCodes: [String],
        sizeMB: Double,
        category: TinyASRPackCategory
    ) {
        self.id = id
        self.fileName = fileName
        self.compressedFileName = "\(fileName).gz"
        self.displayName = displayName
        self.languageCodes = languageCodes
        self.sizeMB = sizeMB
        self.category = category
        self.downloadURL = TinyASRCatalog.huggingFaceModelsBaseURL.appendingPathComponent("\(fileName).gz")
    }
}

struct TinyASRLanguageOption: Identifiable, Hashable, Sendable {
    let code: String
    let title: String
    let nativeName: String
    let packID: String?

    var id: String { code }
    var isAutoDetect: Bool { code.isEmpty }
}

struct TinyASRSupportAsset: Identifiable, Hashable, Sendable {
    let id: String
    let fileName: String
    let compressedFileName: String
    let displayName: String
    let sizeMB: Double
    let isRequired: Bool
    let downloadURL: URL

    init(
        id: String,
        fileName: String,
        displayName: String,
        sizeMB: Double,
        isRequired: Bool = true
    ) {
        self.id = id
        self.fileName = fileName
        self.compressedFileName = "\(fileName).gz"
        self.displayName = displayName
        self.sizeMB = sizeMB
        self.isRequired = isRequired
        self.downloadURL = TinyASRCatalog.huggingFaceModelsBaseURL.appendingPathComponent("\(fileName).gz")
    }
}

enum TinyASRCatalog {
    static let huggingFaceModelsBaseURL = URL(
        string: "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/"
    )!

    static let defaultPackID = "en-ru-uk"

    static let vadAsset = TinyASRSupportAsset(
        id: "silero_vad",
        fileName: "silero_vad.onnx",
        displayName: "Silero VAD",
        sizeMB: 1.9,
        isRequired: true
    )

    static let lidAsset = TinyASRSupportAsset(
        id: "tinylid",
        fileName: "tinylid.bin",
        displayName: "TinyLID Language Detection",
        sizeMB: 3.9,
        isRequired: true
    )

    static let paraAsset = TinyASRSupportAsset(
        id: "tinypar",
        fileName: "tinypar.tpar",
        displayName: "TinyPar Paragraphing",
        sizeMB: 0.7,
        isRequired: false
    )

    static let supportAssets: [TinyASRSupportAsset] = [
        vadAsset,
        lidAsset,
        paraAsset,
    ]

    /// All 37 Telegram TinyASR quantized INT4 language packs.
    static let packs: [TinyASRLanguagePack] = [
        // Popular
        TinyASRLanguagePack(
            id: "en-ru-uk",
            fileName: "en-ru-uk.tzf",
            displayName: "English, Russian, Ukrainian",
            languageCodes: ["en", "ru", "uk"],
            sizeMB: 33.4,
            category: .popular
        ),
        TinyASRLanguagePack(
            id: "en-es-it-pt",
            fileName: "en-es-it-pt.tzf",
            displayName: "Spanish, Italian, Portuguese",
            languageCodes: ["es", "it", "pt"],
            sizeMB: 32.2,
            category: .popular
        ),
        TinyASRLanguagePack(
            id: "fr-de",
            fileName: "fr-de.tzf",
            displayName: "French, German",
            languageCodes: ["fr", "de"],
            sizeMB: 32.3,
            category: .popular
        ),
        TinyASRLanguagePack(
            id: "zh",
            fileName: "zh.tzf",
            displayName: "Chinese (Simplified, Traditional)",
            languageCodes: ["zh-Hans", "zh-Hant"],
            sizeMB: 37.2,
            category: .popular
        ),
        TinyASRLanguagePack(
            id: "ja",
            fileName: "ja.tzf",
            displayName: "Japanese (Standard, Hiragana, Katakana)",
            languageCodes: ["ja", "ja-Hira", "ja-Kana"],
            sizeMB: 37.0,
            category: .popular
        ),
        TinyASRLanguagePack(
            id: "ko",
            fileName: "ko.tzf",
            displayName: "Korean",
            languageCodes: ["ko"],
            sizeMB: 36.0,
            category: .popular
        ),
        TinyASRLanguagePack(
            id: "ar",
            fileName: "ar.tzf",
            displayName: "Arabic (Standard + 11 Dialects)",
            languageCodes: [
                "ar", "ar-EG", "ar-Levantine", "ar-Gulf", "ar-IQ", "ar-MA",
                "ar-DZ", "ar-TN", "ar-LY", "ar-SD", "ar-YE", "ar-MR",
            ],
            sizeMB: 31.3,
            category: .popular
        ),

        // Indian & South Asian
        TinyASRLanguagePack(
            id: "hi-mr-ur",
            fileName: "hi-mr-ur.tzf",
            displayName: "Hindi, Marathi, Urdu",
            languageCodes: ["hi", "hi-Deva", "mr", "mr-Deva", "ur"],
            sizeMB: 31.8,
            category: .indian
        ),
        TinyASRLanguagePack(
            id: "gu-bn-pa-si-or-as",
            fileName: "gu-bn-pa-si-or-as.tzf",
            displayName: "Gujarati, Bengali, Punjabi, Sinhala, Odia, Assamese",
            languageCodes: ["gu", "bn", "pa", "si", "or", "as"],
            sizeMB: 36.5,
            category: .indian
        ),
        TinyASRLanguagePack(
            id: "ta-te-kn-ml",
            fileName: "ta-te-kn-ml.tzf",
            displayName: "Tamil, Telugu, Kannada, Malayalam",
            languageCodes: ["ta", "te", "kn", "ml"],
            sizeMB: 37.0,
            category: .indian
        ),
        TinyASRLanguagePack(
            id: "bn",
            fileName: "bn.tzf",
            displayName: "Bengali (Dedicated)",
            languageCodes: ["bn"],
            sizeMB: 34.2,
            category: .indian
        ),

        // European
        TinyASRLanguagePack(
            id: "pl-cs-sk",
            fileName: "pl-cs-sk.tzf",
            displayName: "Polish, Czech, Slovak",
            languageCodes: ["pl", "cs", "sk"],
            sizeMB: 31.8,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "bg-sr-hr-bs-sl-mk",
            fileName: "bg-sr-hr-bs-sl-mk.tzf",
            displayName: "Bulgarian, Serbian, Croatian, Bosnian, Slovenian, Macedonian",
            languageCodes: ["bg", "sr", "sr_latn", "hr", "bs", "sl", "mk"],
            sizeMB: 35.8,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "nl-sv-no-da-is-af",
            fileName: "nl-sv-no-da-is-af.tzf",
            displayName: "Dutch, Swedish, Norwegian, Danish, Icelandic, Afrikaans",
            languageCodes: ["nl", "sv", "no-Bokmål", "no-Nynorsk", "da", "is", "af"],
            sizeMB: 36.5,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "hu-fi-et",
            fileName: "hu-fi-et.tzf",
            displayName: "Hungarian, Finnish, Estonian",
            languageCodes: ["hu", "fi", "et"],
            sizeMB: 36.2,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "ro-sq",
            fileName: "ro-sq.tzf",
            displayName: "Romanian, Albanian",
            languageCodes: ["ro", "sq"],
            sizeMB: 35.1,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "el",
            fileName: "el.tzf",
            displayName: "Greek",
            languageCodes: ["el"],
            sizeMB: 34.2,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "lt-lv",
            fileName: "lt-lv.tzf",
            displayName: "Lithuanian, Latvian",
            languageCodes: ["lt", "lv"],
            sizeMB: 35.1,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "be",
            fileName: "be.tzf",
            displayName: "Belarusian",
            languageCodes: ["be"],
            sizeMB: 35.1,
            category: .european
        ),
        TinyASRLanguagePack(
            id: "ka-hy",
            fileName: "ka-hy.tzf",
            displayName: "Georgian, Armenian",
            languageCodes: ["ka", "hy"],
            sizeMB: 35.1,
            category: .european
        ),

        // East, Southeast & Central Asian
        TinyASRLanguagePack(
            id: "id-ms",
            fileName: "id-ms.tzf",
            displayName: "Indonesian, Malay",
            languageCodes: ["id", "ms"],
            sizeMB: 31.3,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "vi",
            fileName: "vi.tzf",
            displayName: "Vietnamese",
            languageCodes: ["vi"],
            sizeMB: 35.1,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "th-lo",
            fileName: "th-lo.tzf",
            displayName: "Thai, Lao",
            languageCodes: ["th", "lo"],
            sizeMB: 35.1,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "en-km",
            fileName: "en-km.tzf",
            displayName: "Khmer",
            languageCodes: ["km"],
            sizeMB: 30.1,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "my",
            fileName: "my.tzf",
            displayName: "Burmese",
            languageCodes: ["my"],
            sizeMB: 34.2,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "yue",
            fileName: "yue.tzf",
            displayName: "Cantonese",
            languageCodes: ["yue"],
            sizeMB: 37.9,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "uz",
            fileName: "uz.tzf",
            displayName: "Uzbek",
            languageCodes: ["uz-Latn", "uz-Latin-Russian", "uz-Cyrl"],
            sizeMB: 34.2,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "kk-ky",
            fileName: "kk-ky.tzf",
            displayName: "Kazakh, Kyrgyz",
            languageCodes: ["kk", "ky"],
            sizeMB: 36.0,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "tt-ba",
            fileName: "tt-ba.tzf",
            displayName: "Tatar, Bashkir",
            languageCodes: ["tt", "ba"],
            sizeMB: 36.0,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "mn",
            fileName: "mn.tzf",
            displayName: "Mongolian",
            languageCodes: ["mn"],
            sizeMB: 35.0,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "tg",
            fileName: "tg.tzf",
            displayName: "Tajik",
            languageCodes: ["tg"],
            sizeMB: 35.0,
            category: .asian
        ),
        TinyASRLanguagePack(
            id: "tk",
            fileName: "tk.tzf",
            displayName: "Turkmen",
            languageCodes: ["tk"],
            sizeMB: 35.0,
            category: .asian
        ),

        // Middle East & Africa
        TinyASRLanguagePack(
            id: "tr-az",
            fileName: "tr-az.tzf",
            displayName: "Turkish, Azerbaijani",
            languageCodes: ["tr", "az"],
            sizeMB: 31.3,
            category: .middleEastAfrica
        ),
        TinyASRLanguagePack(
            id: "fa",
            fileName: "fa.tzf",
            displayName: "Persian",
            languageCodes: ["fa"],
            sizeMB: 35.8,
            category: .middleEastAfrica
        ),
        TinyASRLanguagePack(
            id: "he",
            fileName: "he.tzf",
            displayName: "Hebrew",
            languageCodes: ["he"],
            sizeMB: 36.1,
            category: .middleEastAfrica
        ),
        TinyASRLanguagePack(
            id: "ku",
            fileName: "ku.tzf",
            displayName: "Kurdish (Kurmanji, Sorani)",
            languageCodes: ["ku-Kurmanji", "ku-Sorani"],
            sizeMB: 35.1,
            category: .middleEastAfrica
        ),
        TinyASRLanguagePack(
            id: "am",
            fileName: "am.tzf",
            displayName: "Amharic",
            languageCodes: ["am"],
            sizeMB: 35.0,
            category: .middleEastAfrica
        ),
    ]

    /// Auto-detect plus all supported languages and script/dialect variants across all 37 TinyASR packs.
    static let languages: [TinyASRLanguageOption] = [
        TinyASRLanguageOption(code: "", title: "Auto-detect", nativeName: "Auto", packID: nil),

        // Popular
        TinyASRLanguageOption(code: "en", title: "English", nativeName: "English", packID: "en-ru-uk"),
        TinyASRLanguageOption(code: "ru", title: "Russian", nativeName: "Русский", packID: "en-ru-uk"),
        TinyASRLanguageOption(code: "uk", title: "Ukrainian", nativeName: "Українська", packID: "en-ru-uk"),
        TinyASRLanguageOption(code: "es", title: "Spanish", nativeName: "Español", packID: "en-es-it-pt"),
        TinyASRLanguageOption(code: "it", title: "Italian", nativeName: "Italiano", packID: "en-es-it-pt"),
        TinyASRLanguageOption(code: "pt", title: "Portuguese", nativeName: "Português", packID: "en-es-it-pt"),
        TinyASRLanguageOption(code: "fr", title: "French", nativeName: "Français", packID: "fr-de"),
        TinyASRLanguageOption(code: "de", title: "German", nativeName: "Deutsch", packID: "fr-de"),
        TinyASRLanguageOption(code: "zh-Hans", title: "Chinese (Simplified)", nativeName: "简体中文", packID: "zh"),
        TinyASRLanguageOption(code: "zh-Hant", title: "Chinese (Traditional)", nativeName: "繁體中文", packID: "zh"),
        TinyASRLanguageOption(code: "ja", title: "Japanese", nativeName: "日本語", packID: "ja"),
        TinyASRLanguageOption(code: "ja-Hira", title: "Japanese (Hiragana)", nativeName: "ひらがな", packID: "ja"),
        TinyASRLanguageOption(code: "ja-Kana", title: "Japanese (Katakana)", nativeName: "カタカナ", packID: "ja"),
        TinyASRLanguageOption(code: "ko", title: "Korean", nativeName: "한국어", packID: "ko"),
        TinyASRLanguageOption(code: "ar", title: "Arabic (Standard)", nativeName: "العربية", packID: "ar"),
        TinyASRLanguageOption(code: "ar-EG", title: "Arabic (Egyptian)", nativeName: "العربية (مصر)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-Levantine", title: "Arabic (Levantine)", nativeName: "العربية (الشام)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-Gulf", title: "Arabic (Gulf)", nativeName: "العربية (الخليج)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-IQ", title: "Arabic (Iraqi)", nativeName: "العربية (العراق)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-MA", title: "Arabic (Moroccan)", nativeName: "العربية (المغرب)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-DZ", title: "Arabic (Algerian)", nativeName: "العربية (الجزائر)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-TN", title: "Arabic (Tunisian)", nativeName: "العربية (تونس)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-LY", title: "Arabic (Libyan)", nativeName: "العربية (ليبيا)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-SD", title: "Arabic (Sudanese)", nativeName: "العربية (السودان)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-YE", title: "Arabic (Yemeni)", nativeName: "العربية (اليمن)", packID: "ar"),
        TinyASRLanguageOption(code: "ar-MR", title: "Arabic (Mauritanian)", nativeName: "العربية (موريتانيا)", packID: "ar"),

        // Indian & South Asian
        TinyASRLanguageOption(code: "hi", title: "Hindi (Hinglish)", nativeName: "हिन्दी", packID: "hi-mr-ur"),
        TinyASRLanguageOption(code: "hi-Deva", title: "Hindi (Devanagari)", nativeName: "हिन्दी (देवनागरी)", packID: "hi-mr-ur"),
        TinyASRLanguageOption(code: "mr", title: "Marathi (Mixed)", nativeName: "मराठी", packID: "hi-mr-ur"),
        TinyASRLanguageOption(code: "mr-Deva", title: "Marathi (Devanagari)", nativeName: "मराठी (देवनागरी)", packID: "hi-mr-ur"),
        TinyASRLanguageOption(code: "ur", title: "Urdu", nativeName: "اردو", packID: "hi-mr-ur"),
        TinyASRLanguageOption(code: "bn", title: "Bengali", nativeName: "বাংলা", packID: "bn"),
        TinyASRLanguageOption(code: "gu", title: "Gujarati", nativeName: "ગુજરાતી", packID: "gu-bn-pa-si-or-as"),
        TinyASRLanguageOption(code: "pa", title: "Punjabi", nativeName: "ਪੰਜਾਬੀ", packID: "gu-bn-pa-si-or-as"),
        TinyASRLanguageOption(code: "si", title: "Sinhala", nativeName: "සිංහල", packID: "gu-bn-pa-si-or-as"),
        TinyASRLanguageOption(code: "or", title: "Odia", nativeName: "ଓଡ଼ିଆ", packID: "gu-bn-pa-si-or-as"),
        TinyASRLanguageOption(code: "as", title: "Assamese", nativeName: "অসমীয়া", packID: "gu-bn-pa-si-or-as"),
        TinyASRLanguageOption(code: "ta", title: "Tamil", nativeName: "தமிழ்", packID: "ta-te-kn-ml"),
        TinyASRLanguageOption(code: "te", title: "Telugu", nativeName: "తెలుగు", packID: "ta-te-kn-ml"),
        TinyASRLanguageOption(code: "kn", title: "Kannada", nativeName: "ಕನ್ನಡ", packID: "ta-te-kn-ml"),
        TinyASRLanguageOption(code: "ml", title: "Malayalam", nativeName: "മലയാളം", packID: "ta-te-kn-ml"),

        // European
        TinyASRLanguageOption(code: "pl", title: "Polish", nativeName: "Polski", packID: "pl-cs-sk"),
        TinyASRLanguageOption(code: "cs", title: "Czech", nativeName: "Čeština", packID: "pl-cs-sk"),
        TinyASRLanguageOption(code: "sk", title: "Slovak", nativeName: "Slovenčina", packID: "pl-cs-sk"),
        TinyASRLanguageOption(code: "bg", title: "Bulgarian", nativeName: "Български", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "sr", title: "Serbian (Cyrillic)", nativeName: "Српски", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "sr_latn", title: "Serbian (Latin)", nativeName: "Srpski (Latinica)", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "hr", title: "Croatian", nativeName: "Hrvatski", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "bs", title: "Bosnian", nativeName: "Bosanski", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "sl", title: "Slovenian", nativeName: "Slovenščina", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "mk", title: "Macedonian", nativeName: "Македонски", packID: "bg-sr-hr-bs-sl-mk"),
        TinyASRLanguageOption(code: "nl", title: "Dutch", nativeName: "Nederlands", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "sv", title: "Swedish", nativeName: "Svenska", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "no-Bokmål", title: "Norwegian (Bokmål)", nativeName: "Norsk bokmål", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "no-Nynorsk", title: "Norwegian (Nynorsk)", nativeName: "Norsk nynorsk", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "da", title: "Danish", nativeName: "Dansk", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "is", title: "Icelandic", nativeName: "Íslenska", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "af", title: "Afrikaans", nativeName: "Afrikaans", packID: "nl-sv-no-da-is-af"),
        TinyASRLanguageOption(code: "hu", title: "Hungarian", nativeName: "Magyar", packID: "hu-fi-et"),
        TinyASRLanguageOption(code: "fi", title: "Finnish", nativeName: "Suomi", packID: "hu-fi-et"),
        TinyASRLanguageOption(code: "et", title: "Estonian", nativeName: "Eesti", packID: "hu-fi-et"),
        TinyASRLanguageOption(code: "ro", title: "Romanian", nativeName: "Română", packID: "ro-sq"),
        TinyASRLanguageOption(code: "sq", title: "Albanian", nativeName: "Shqip", packID: "ro-sq"),
        TinyASRLanguageOption(code: "el", title: "Greek", nativeName: "Ελληνικά", packID: "el"),
        TinyASRLanguageOption(code: "lt", title: "Lithuanian", nativeName: "Lietuvių", packID: "lt-lv"),
        TinyASRLanguageOption(code: "lv", title: "Latvian", nativeName: "Latviešu", packID: "lt-lv"),
        TinyASRLanguageOption(code: "be", title: "Belarusian", nativeName: "Беларуская", packID: "be"),
        TinyASRLanguageOption(code: "ka", title: "Georgian", nativeName: "ქართული", packID: "ka-hy"),
        TinyASRLanguageOption(code: "hy", title: "Armenian", nativeName: "Հայերեն", packID: "ka-hy"),

        // East, Southeast & Central Asian
        TinyASRLanguageOption(code: "id", title: "Indonesian", nativeName: "Bahasa Indonesia", packID: "id-ms"),
        TinyASRLanguageOption(code: "ms", title: "Malay", nativeName: "Bahasa Melayu", packID: "id-ms"),
        TinyASRLanguageOption(code: "vi", title: "Vietnamese", nativeName: "Tiếng Việt", packID: "vi"),
        TinyASRLanguageOption(code: "th", title: "Thai", nativeName: "ไทย", packID: "th-lo"),
        TinyASRLanguageOption(code: "lo", title: "Lao", nativeName: "ລາວ", packID: "th-lo"),
        TinyASRLanguageOption(code: "km", title: "Khmer", nativeName: "ខ្មែរ", packID: "en-km"),
        TinyASRLanguageOption(code: "my", title: "Burmese", nativeName: "မြန်မာဘာသာ", packID: "my"),
        TinyASRLanguageOption(code: "yue", title: "Cantonese", nativeName: "廣東話", packID: "yue"),
        TinyASRLanguageOption(code: "uz-Latn", title: "Uzbek (Latin)", nativeName: "Oʻzbekcha", packID: "uz"),
        TinyASRLanguageOption(code: "uz-Latin-Russian", title: "Uzbek (Mixed Latin/Russian)", nativeName: "Oʻzbekcha (Aralash)", packID: "uz"),
        TinyASRLanguageOption(code: "uz-Cyrl", title: "Uzbek (Cyrillic)", nativeName: "Ўзбекча", packID: "uz"),
        TinyASRLanguageOption(code: "kk", title: "Kazakh", nativeName: "Қазақша", packID: "kk-ky"),
        TinyASRLanguageOption(code: "ky", title: "Kyrgyz", nativeName: "Кыргызча", packID: "kk-ky"),
        TinyASRLanguageOption(code: "tt", title: "Tatar", nativeName: "Татарча", packID: "tt-ba"),
        TinyASRLanguageOption(code: "ba", title: "Bashkir", nativeName: "Башҡортса", packID: "tt-ba"),
        TinyASRLanguageOption(code: "mn", title: "Mongolian", nativeName: "Монгол", packID: "mn"),
        TinyASRLanguageOption(code: "tg", title: "Tajik", nativeName: "Тоҷикӣ", packID: "tg"),
        TinyASRLanguageOption(code: "tk", title: "Turkmen", nativeName: "Türkmençe", packID: "tk"),

        // Middle East & Africa
        TinyASRLanguageOption(code: "tr", title: "Turkish", nativeName: "Türkçe", packID: "tr-az"),
        TinyASRLanguageOption(code: "az", title: "Azerbaijani", nativeName: "Azərbaycan dili", packID: "tr-az"),
        TinyASRLanguageOption(code: "fa", title: "Persian", nativeName: "فارسی", packID: "fa"),
        TinyASRLanguageOption(code: "he", title: "Hebrew", nativeName: "עברית", packID: "he"),
        TinyASRLanguageOption(code: "ku-Kurmanji", title: "Kurdish (Kurmanji)", nativeName: "Kurmancî", packID: "ku"),
        TinyASRLanguageOption(code: "ku-Sorani", title: "Kurdish (Sorani)", nativeName: "کوردیی ناوەندی", packID: "ku"),
        TinyASRLanguageOption(code: "am", title: "Amharic", nativeName: "አማርኛ", packID: "am"),
    ]

    private static let packsByID: [String: TinyASRLanguagePack] = Dictionary(
        uniqueKeysWithValues: packs.map { ($0.id, $0) }
    )

    private static let languagesByLowercasedCode: [String: TinyASRLanguageOption] = Dictionary(
        uniqueKeysWithValues: languages.map { ($0.code.lowercased(), $0) }
    )

    private static let tinylidAliases: [String: String] = [
        "nn": "no-Nynorsk",
        "nb": "no-Bokmål",
        "no": "no-Bokmål",
        "kmr": "ku-Kurmanji",
        "ckb": "ku-Sorani",
        "sr-latn": "sr_latn",
        "zh": "zh-Hans",
        "uz": "uz-Latn",
    ]

    static func pack(id: String) -> TinyASRLanguagePack? {
        packsByID[id]
    }

    static func packs(forLanguageCode code: String) -> [TinyASRLanguagePack] {
        let normalized = normalizeIncomingCode(code)
        guard !normalized.isEmpty else { return [] }

        var matches: [TinyASRLanguagePack] = []
        if let option = language(code: normalized),
           let preferredPackID = option.packID,
           let preferred = pack(id: preferredPackID) {
            matches.append(preferred)
        }

        for candidate in packs where !matches.contains(candidate) {
            if canonicalLanguageCode(for: normalized, in: candidate) != nil {
                matches.append(candidate)
            }
        }
        return matches
    }

    static func pack(forLanguageCode code: String) -> TinyASRLanguagePack? {
        packs(forLanguageCode: code).first
    }

    static func language(code: String) -> TinyASRLanguageOption? {
        let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return languagesByLowercasedCode[""]
        }
        let lower = trimmed.lowercased()
        if let exact = languagesByLowercasedCode[lower] {
            return exact
        }
        if let aliased = tinylidAliases[lower],
           let mapped = languagesByLowercasedCode[aliased.lowercased()] {
            return mapped
        }
        let base = baseLanguageTag(of: lower)
        if let baseOption = languagesByLowercasedCode[base] {
            return baseOption
        }
        return nil
    }

    static func canonicalLanguageCode(for rawCode: String, in pack: TinyASRLanguagePack) -> String? {
        let normalized = normalizeIncomingCode(rawCode)
        guard !normalized.isEmpty else { return nil }

        // 1. Case-insensitive exact match.
        if let exact = pack.languageCodes.first(where: { $0.caseInsensitiveCompare(normalized) == .orderedSame }) {
            return exact
        }

        // 2. Match via known TinyLID/ISO alias (e.g., "nn" -> "no-Nynorsk", "kmr" -> "ku-Kurmanji").
        if let aliased = tinylidAliases[normalized.lowercased()],
           let match = pack.languageCodes.first(where: { $0.caseInsensitiveCompare(aliased) == .orderedSame }) {
            return match
        }

        // 3. Fallback to first variant sharing the same base language subtag (e.g., "zh" -> "zh-Hans", "uz" -> "uz-Latn").
        let base = baseLanguageTag(of: normalized)
        return pack.languageCodes.first(where: { baseLanguageTag(of: $0) == base })
    }

    private static func normalizeIncomingCode(_ code: String) -> String {
        code.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func baseLanguageTag(of code: String) -> String {
        code
            .lowercased()
            .split(whereSeparator: { $0 == "-" || $0 == "_" })
            .first
            .map(String.init) ?? code.lowercased()
    }
}
