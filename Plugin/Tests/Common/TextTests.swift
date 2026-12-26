import Foundation
import Testing
#if os(Android)
import SalanganeTexts
#endif

/// The same catalog on both sides, `Resources/Localizable.xcstrings`: Apple's Foundation says what each text must be.
@Suite struct TextTests {
    #if os(Android)
    private static let bundle = LocalizedStringResource.BundleDescription.main
    /// The command that starts the tests puts the catalog next to them.
    init() throws { _ = try Self.catalog.get() }
    private static let catalog = Result { Catalog.install(["Localizable": try Data(contentsOf: URL(filePath: "Localizable.xcstrings"))], languages: ["en"]) }
    #else
    private static let bundle = LocalizedStringResource.BundleDescription.atURL(Bundle.module.bundleURL)
    #endif

    private func say(_ text: String.LocalizationValue, _ language: String = "en") -> String {
        String(localized: LocalizedStringResource(text, locale: Locale(identifier: language), bundle: Self.bundle))
    }

    @Test func translation() {
        #expect(say("Hello, \("Ana")!") == "Hello, Ana!")
        #expect(say("Hello, \("Ana")!", "fr") == "Bonjour, Ana !")
        #expect(say("Hello, \("Ana")!", "fr-CA") == "Bonjour, Ana !")
    }
    @Test func missingTranslation() {
        #expect(say("Only in English", "fr") == "Only in English")
        #expect(say("Not in the catalog \(3)", "fr") == "Not in the catalog 3")
        #expect(say("Hello, \("Ana")!", "de") == "Hello, Ana!")
    }
    @Test func percentSigns() {
        #expect(say("100% free", "fr") == "100% gratuit")
        #expect(say("\(50)% done") == "50% done")
        #expect(say("\(50)% done", "fr") == "50 % faits")
    }
    @Test func argumentsInAnotherOrder() { #expect(say("\("a") then \("b")", "fr") == "b après a") }
    @Test func numbers() {
        #expect(say("Price: \(3.14159, specifier: "%.2f")") == "Price: 3.14")
        #expect(say("Price: \(3.14159, specifier: "%.2f")", "fr") == "Prix : 3,14")
        #expect(say("Ratio \(0.5)") == "Ratio 0.500000")
        #expect(say("Ratio \(0.5)", "fr") == "Rapport 0,500000")
        #expect(say("\(1_234_567) petals") == "1,234,567 petals")
    }
    @Test(arguments: [("en", 0, "0 petals"), ("en", 1, "1 petal"), ("en", 2, "2 petals"), ("fr", 0, "0 pétale"), ("fr", 1, "1 pétale"), ("fr", 2, "2 pétales"),
                      ("pl", 1, "1 płatek"), ("pl", 3, "3 płatki"), ("pl", 5, "5 płatków"), ("pl", 12, "12 płatków"), ("pl", 22, "22 płatki")])
    func plurals(_ language: String, _ count: Int, _ expected: String) { #expect(say("\(count) petals", language) == expected) }
    /// Six forms: only the first word matters, the digits depend on the region.
    @Test(arguments: [(0, "zero"), (1, "one"), (2, "two"), (5, "few"), (11, "many"), (100, "other")])
    func arabic(_ count: Int, _ form: String) { #expect(say("\(count) petals", "ar").hasPrefix(form)) }
    @Test func zeroIsUsedInEveryLanguage() {
        #expect(say("\(0) files") == "No file")
        #expect(say("\(0) files", "fr") == "Aucun fichier")
        #expect(say("\(1) files") == "1 file")
    }
    @Test func eachPieceHasItsNumber() {
        #expect(say("\(1) cats and \(3) dogs") == "1 cat and 3 dogs")
        #expect(say("\(2) cats and \(1) dogs", "fr") == "1 chien et 2 chats")
    }
    @Test func keyWithADefaultText() {
        let known = LocalizedStringResource("welcome.title", defaultValue: "Hi", locale: Locale(identifier: "fr"), bundle: Self.bundle)
        #expect(String(localized: known) == "Bienvenue")
        let unknown = LocalizedStringResource("welcome.nothing", defaultValue: "Hi \(2)", locale: Locale(identifier: "fr"), bundle: Self.bundle)
        #expect(String(localized: unknown) == "Hi 2")
    }
    /// Written by hand in the catalog, with a number: as Xcode's own `.basketCount(3)`.
    @Test func keyWrittenByHand() {
        func basket(_ language: String) -> String { String(localized: LocalizedStringResource("basket.count", defaultValue: "\(3) eggs", locale: Locale(identifier: language), bundle: Self.bundle)) }
        #expect(basket("en") == "3 eggs")
        #expect(basket("fr") == "basket.count")
    }
    /// What can be put inside a text.
    @Test func pieces() {
        #expect(say("Hello, \("Anastasia".prefix(3))!") == "Hello, Ana!")
        #expect(say("Hello, \(LocalizedStringResource("Bob", bundle: Self.bundle))!", "fr") == "Bonjour, Bob !")
        #expect(say("small \(Int32(-5))") == "small -5" && say("byte \(UInt8(200))") == "byte 200" && say("big \(UInt64(5))") == "big 5")
        #expect(say("order \(7, specifier: "%03lld")") == "order 007")
        #expect(say("half \(0.5, format: .percent)") == "half 50%")
        #expect(String(localized: "Nothing \(1)") == "Nothing 1" && String(localized: "nothing.at.all", defaultValue: "Nothing \(2)") == "Nothing 2")
        #expect(say(String.LocalizationValue("Only in English")) == "Only in English")
    }
    @Test func sameContent() {
        #expect(String.LocalizationValue("a \(1)") == String.LocalizationValue("a \(1)") && String.LocalizationValue("a \(1)") != String.LocalizationValue("a \(2)"))
    }
}
