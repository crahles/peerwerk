import XCTest
import NetworkExtension
@testable import Peerwerk

final class LocalizationTests: XCTestCase {
    func testLanguageChoicesAndMenuStringsUseTheSelectedBundle() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID()).bundle")
        defer { try? FileManager.default.removeItem(at: url) }
        for code in ["de", "en", "Base"] {
            let directory = url.appendingPathComponent("\(code).lproj")
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let strings = code == "de" ? ["Connect %@": "Mit %@ verbinden", "Language": "Sprache"] : [:]
            let data = try PropertyListSerialization.data(fromPropertyList: strings, format: .xml, options: 0)
            try data.write(to: directory.appendingPathComponent("Localizable.strings"))
        }
        let source = try XCTUnwrap(Bundle(url: url))
        XCTAssertEqual(AppLanguage.choices(in: source), ["de", "en"])
        XCTAssertEqual(AppLanguage.nativeName("de"), "Deutsch")
        XCTAssertEqual(AppLanguage.nativeName("en"), "English")
        let german = AppLanguage("de", in: source)
        let english = AppLanguage("en", in: source)
        XCTAssertEqual(german.text("Language"), "Sprache")
        XCTAssertEqual(NEVPNStatus.disconnected.menuTitle(for: "Büro", language: german), "Mit Büro verbinden")
        XCTAssertEqual(NEVPNStatus.disconnected.menuTitle(for: "Büro", language: english), "Connect Büro")
        XCTAssertEqual(AppLanguage("", in: source).bundle, source)
        XCTAssertEqual(AppLanguage("missing", in: source).code, "")
    }

    func testEveryCatalogEntryHasGermanAndMatchingArguments() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let url = root.appendingPathComponent("Sources/Shared/Localization/Localizable.xcstrings")
        let catalog = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        XCTAssertEqual(catalog["sourceLanguage"] as? String, "en")
        let entries = try XCTUnwrap(catalog["strings"] as? [String: [String: Any]])
        XCTAssertNotNil(entries["Recover Unreachable Peers"])
        XCTAssertNotNil(entries["Connect %@"])
        XCTAssertNotNil(entries["Language"])
        XCTAssertNotNil(entries["System default"])
        let arguments = #/%(?:[0-9]+\$)?(?:@|lld|d)/#
        for (key, entry) in entries {
            let languages = try XCTUnwrap(entry["localizations"] as? [String: [String: Any]], key)
            let german = try XCTUnwrap(languages["de"]?["stringUnit"] as? [String: String], key)
            XCTAssertEqual(german["state"], "translated", key)
            let text = try XCTUnwrap(german["value"], key)
            XCTAssertFalse(text.isEmpty, key)
            XCTAssertEqual(key.matches(of: arguments).map(\.output), text.matches(of: arguments).map(\.output), key)
        }
    }
}
