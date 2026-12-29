import XCTest
@testable import Quill

final class TinyASRCatalogTests: XCTestCase {
    func testCatalogContainsAll37UniqueLanguagePacks() {
        XCTAssertEqual(TinyASRCatalog.packs.count, 37)

        let uniqueIDs = Set(TinyASRCatalog.packs.map(\.id))
        XCTAssertEqual(uniqueIDs.count, 37, "Every TinyASR pack must have a unique ID")

        for pack in TinyASRCatalog.packs {
            XCTAssertFalse(pack.fileName.isEmpty)
            XCTAssertTrue(pack.fileName.hasSuffix(".tzf"), "Pack \(pack.id) should use .tzf extension")
            XCTAssertEqual(pack.compressedFileName, "\(pack.fileName).gz")
            XCTAssertFalse(pack.displayName.isEmpty)
            XCTAssertFalse(pack.languageCodes.isEmpty, "Pack \(pack.id) must list at least one language code")
            XCTAssertGreaterThan(pack.sizeMB, 0)
        }
    }

    func testDefaultPackIDResolvesToEnglishPack() {
        XCTAssertEqual(TinyASRCatalog.defaultPackID, "en-ru-uk")
        let defaultPack = TinyASRCatalog.pack(id: TinyASRCatalog.defaultPackID)
        XCTAssertNotNil(defaultPack)
        XCTAssertEqual(defaultPack?.id, "en-ru-uk")
        XCTAssertTrue(defaultPack?.languageCodes.contains("en") ?? false)
        XCTAssertEqual(TinyASRCatalog.pack(forLanguageCode: "en")?.id, "en-ru-uk")
    }

    func testAll94PlusLanguageCodesResolveToValidPacks() {
        let nonAutoLanguages = TinyASRCatalog.languages.filter { !$0.isAutoDetect }
        XCTAssertGreaterThanOrEqual(nonAutoLanguages.count, 94)

        let autoOption = TinyASRCatalog.language(code: "")
        XCTAssertNotNil(autoOption)
        XCTAssertTrue(autoOption?.isAutoDetect ?? false)
        XCTAssertNil(autoOption?.packID)

        for option in nonAutoLanguages {
            guard let packID = option.packID else {
                XCTFail("Language option '\(option.code)' must map to a packID")
                continue
            }
            let pack = TinyASRCatalog.pack(id: packID)
            XCTAssertNotNil(pack, "Language '\(option.code)' references unknown pack '\(packID)'")
            XCTAssertEqual(
                TinyASRCatalog.pack(forLanguageCode: option.code)?.id,
                packID,
                "pack(forLanguageCode: \(option.code)) should resolve to '\(packID)'"
            )
            if let pack {
                XCTAssertNotNil(
                    TinyASRCatalog.canonicalLanguageCode(for: option.code, in: pack),
                    "Canonical code missing for '\(option.code)' in pack '\(pack.id)'"
                )
            }
        }
    }

    func testAllPackAndSupportAssetDownloadURLsPointToTelegramHuggingFaceRepo() {
        let expectedPrefix = "https://huggingface.co/TelegramMessenger/TinyASR/resolve/main/models/"
        XCTAssertEqual(TinyASRCatalog.huggingFaceModelsBaseURL.absoluteString, expectedPrefix)

        for pack in TinyASRCatalog.packs {
            XCTAssertEqual(
                pack.downloadURL.absoluteString,
                "\(expectedPrefix)\(pack.fileName).gz"
            )
        }

        XCTAssertEqual(TinyASRCatalog.supportAssets.count, 3)
        for asset in TinyASRCatalog.supportAssets {
            XCTAssertEqual(asset.compressedFileName, "\(asset.fileName).gz")
            XCTAssertEqual(
                asset.downloadURL.absoluteString,
                "\(expectedPrefix)\(asset.fileName).gz"
            )
        }
        XCTAssertTrue(TinyASRCatalog.vadAsset.isRequired)
        XCTAssertTrue(TinyASRCatalog.lidAsset.isRequired)
        XCTAssertFalse(TinyASRCatalog.paraAsset.isRequired)
    }

    func testIndianLanguagesMapToExpectedPacks() {
        let expectedMappings: [String: String] = [
            "hi": "hi-mr-ur",
            "hi-Deva": "hi-mr-ur",
            "mr": "hi-mr-ur",
            "mr-Deva": "hi-mr-ur",
            "ur": "hi-mr-ur",
            "ta": "ta-te-kn-ml",
            "te": "ta-te-kn-ml",
            "kn": "ta-te-kn-ml",
            "ml": "ta-te-kn-ml",
            "bn": "bn",
            "gu": "gu-bn-pa-si-or-as",
            "pa": "gu-bn-pa-si-or-as",
            "or": "gu-bn-pa-si-or-as",
            "as": "gu-bn-pa-si-or-as",
            "si": "gu-bn-pa-si-or-as",
        ]

        for (code, expectedPackID) in expectedMappings {
            let resolved = TinyASRCatalog.pack(forLanguageCode: code)
            XCTAssertEqual(resolved?.id, expectedPackID, "Indian language '\(code)' mapped to wrong pack")
            XCTAssertEqual(resolved?.category, .indian)
        }

        // Bengali is also available inside the multi-language pack as a secondary option.
        let bengaliPacks = TinyASRCatalog.packs(forLanguageCode: "bn").map(\.id)
        XCTAssertEqual(bengaliPacks, ["bn", "gu-bn-pa-si-or-as"])
    }

    func testCanonicalLanguageCodeWorksCaseInsensitivelyAndWithAliases() throws {
        let hindiPack = try XCTUnwrap(TinyASRCatalog.pack(id: "hi-mr-ur"))
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "HI", in: hindiPack), "hi")
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "hi-deva", in: hindiPack), "hi-Deva")
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: " MR-DEVA ", in: hindiPack), "mr-Deva")
        XCTAssertNil(TinyASRCatalog.canonicalLanguageCode(for: "ta", in: hindiPack))
        XCTAssertNil(TinyASRCatalog.canonicalLanguageCode(for: "", in: hindiPack))

        let chinesePack = try XCTUnwrap(TinyASRCatalog.pack(id: "zh"))
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "zh", in: chinesePack), "zh-Hans")
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "ZH-HANT", in: chinesePack), "zh-Hant")

        let nordicPack = try XCTUnwrap(TinyASRCatalog.pack(id: "nl-sv-no-da-is-af"))
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "nn", in: nordicPack), "no-Nynorsk")
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "nb", in: nordicPack), "no-Bokmål")

        let kurdishPack = try XCTUnwrap(TinyASRCatalog.pack(id: "ku"))
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "kmr", in: kurdishPack), "ku-Kurmanji")
        XCTAssertEqual(TinyASRCatalog.canonicalLanguageCode(for: "ckb", in: kurdishPack), "ku-Sorani")
    }
}
