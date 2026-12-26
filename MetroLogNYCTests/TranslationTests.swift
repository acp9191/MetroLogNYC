import Foundation
import Testing
@testable import MetroLogNYC

struct TranslationTests {
    private struct Catalog: Decodable {
        struct Entry: Decodable {
            let shouldTranslate: Bool?
            let localizations: [String: Localization]?
        }
        struct Localization: Decodable { let stringUnit: Unit }
        struct Unit: Decodable { let state: String, value: String }
        let strings: [String: Entry]
    }

    /// Reads the catalogs from the repo, since the app only contains the compiled result.
    /// Text missing from a catalog altogether isn't caught.
    @Test(arguments: ["Localizable", "InfoPlist"], ["es"])
    func everyEntryIsTranslated(catalog: String, language: String) throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        let file = folder.appendingPathComponent("MetroLogNYC/\(catalog).xcstrings")
        let strings = try JSONDecoder().decode(Catalog.self, from: Data(contentsOf: file)).strings

        for (key, entry) in strings where !key.isEmpty && entry.shouldTranslate != false {
            let translation = entry.localizations?[language]?.stringUnit
            #expect(translation?.state == "translated", "\(key)")
            let english = entry.localizations?["en"]?.stringUnit.value ?? key
            #expect(placeholders(in: translation?.value ?? "") == placeholders(in: english), "\(key)")
        }
    }

    @Test func theAppIncludesSpanish() throws {
        #expect(Bundle.main.localizations.contains("es"))
        let path = try #require(Bundle.main.path(forResource: "es", ofType: "lproj"))
        let spanish = try #require(Bundle(path: path))
        #expect(spanish.localizedString(forKey: "Stops", value: nil, table: nil) == "Paradas")
    }

    /// Such as ["%@", "%lld"], ignoring the positions in "%1$@"
    private func placeholders(in text: String) -> [String] {
        text.matches(of: /%(?:\d+\$)?(lld|@|%)/).map { "%" + $0.output.1 }.sorted()
    }
}
