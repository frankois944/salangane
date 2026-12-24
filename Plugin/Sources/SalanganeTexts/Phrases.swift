import CoreGraphics
import Foundation

// Translated texts, for screens and for plain Swift. The text written in the code is the key, as on Apple's side; the catalog is the same file.

/// `LocalizedStringKey` and `String.LocalizationValue`: a key, and what fills its blanks.
public struct Phrase: Hashable, Sendable, ExpressibleByStringInterpolation {
    var key: String
    var arguments: [Argument] = []

    public init(stringLiteral value: String) { key = value }
    public init(stringInterpolation: StringInterpolation) {
        arguments = stringInterpolation.arguments
        // Without a blank, the text is not a format: "100% free" is written as is in the catalog.
        key = arguments.isEmpty ? stringInterpolation.literal : stringInterpolation.key
    }
    public init(_ value: String) { self.init(stringLiteral: value) }

    public struct StringInterpolation: StringInterpolationProtocol, Sendable {
        var key = "", literal = "", arguments: [Argument] = []
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { self.literal += literal; key += literal.replacingOccurrences(of: "%", with: "%%") }
        private mutating func add(_ code: String, _ argument: Argument) { key += code; arguments.append(argument) }
        public mutating func appendInterpolation(_ value: String) { add("%@", .text(value)) }
        public mutating func appendInterpolation(_ value: Substring) { add("%@", .text(String(value))) }
        public mutating func appendInterpolation(_ value: Int) { add("%lld", .int(value)) }
        // The type of the number is part of the key: "%d" for an `Int32`, "%llu" for a `UInt`…
        public mutating func appendInterpolation<N: BinaryInteger>(_ value: N) { appendInterpolation(value, specifier: (value.bitWidth > 32 ? "%ll" : "%") + (N.isSigned ? "d" : "u")) }
        public mutating func appendInterpolation<N: BinaryFloatingPoint>(_ value: N) { appendInterpolation(value, specifier: N.self == Float.self ? "%f" : "%lf") }
        /// "%.2f"… as written in the catalog.
        public mutating func appendInterpolation<N: BinaryInteger>(_ value: N, specifier: String) { add(specifier, Int(exactly: value).map(Argument.int) ?? .text("\(value)")) }
        public mutating func appendInterpolation<N: BinaryFloatingPoint>(_ value: N, specifier: String) { add(specifier, .double(Double(value))) }
        public mutating func appendInterpolation(_ value: Phrase) { add("%@", .phrase(value, table: nil)) }
        public mutating func appendInterpolation(_ value: LocalizedStringResource) { add("%@", .phrase(value.phrase, table: value.table)) }
        public mutating func appendInterpolation<F: FormatStyle>(_ value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { add("%@", .formatted(Formatted { format.locale($0).format(value) })) }
        public mutating func appendInterpolation<T>(_ value: T) { add("%@", .text(String(describing: value))) }
    }

    /// Kept as it is until the text is displayed: only then are the language and the format of the numbers known.
    indirect enum Argument: Hashable, Sendable {
        case text(String), int(Int), double(Double), phrase(Phrase, table: String?), formatted(Formatted)
        /// What chooses between singular and plural.
        var number: Double? {
            switch self {
            case .int(let number): Double(number)
            case .double(let number): number
            default: nil
            }
        }
    }
    /// A date, a price… and the way to write it.
    struct Formatted: Hashable, @unchecked Sendable {
        let write: (Locale) -> String
        init(_ write: @escaping (Locale) -> String) { self.write = write }
        private var reference: String { write(Locale(identifier: "en")) }
        static func == (a: Self, b: Self) -> Bool { a.reference == b.reference }
        func hash(into hasher: inout Hasher) { hasher.combine(reference) }
    }

    /// The text to display. `locale` only changes the numbers, the dates and the plural rule, not the language: that is how Apple's does it.
    public func text(table: String? = nil, locale: Locale? = nil) -> String { Catalog.text(key, self, table: table, language: Catalog.language, locale: locale.appLocale) }
}
public typealias LocalizedStringKey = Phrase

extension Locale? {
    /// On Apple's side, `Locale.current` follows the language of the app. Android's follows the system.
    var appLocale: Locale { if let self, self != .current { self } else { Catalog.locale } }
}

/// A text to translate later, which knows its table and its language. The one Apple's Foundation has, and Android's lacks.
public struct LocalizedStringResource: Hashable, Sendable, ExpressibleByStringInterpolation {
    /// Where the catalog is. There is only one place on Android: the app.
    public enum BundleDescription: Hashable, Sendable {
        case main, atURL(URL)
        public static func forClass(_ type: AnyClass) -> Self { .main }
    }
    public let key: String, defaultValue: String.LocalizationValue, table: String?, bundle: BundleDescription
    /// `nil`: the app's language, even if it changes after this text was created.
    private var chosen: Locale?
    public var locale: Locale {
        get { chosen ?? Catalog.locale }
        set { chosen = newValue == .current ? nil : newValue }
    }

    private init(key: String, _ value: String.LocalizationValue, _ table: String?, _ locale: Locale, _ bundle: BundleDescription) {
        (self.key, defaultValue, self.table, self.bundle) = (key, value, table, bundle)
        self.locale = locale
    }
    public init(_ key: StaticString, defaultValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.init(key: "\(key)", defaultValue, table, locale, bundle)
    }
    public init(_ keyAndValue: String.LocalizationValue, table: String? = nil, locale: Locale = .current, bundle: BundleDescription = .main, comment: StaticString? = nil) {
        self.init(key: keyAndValue.key, keyAndValue, table, locale, bundle)
    }
    public init(stringLiteral value: String) { self.init(String.LocalizationValue(stringLiteral: value)) }
    public init(stringInterpolation: String.LocalizationValue.StringInterpolation) { self.init(String.LocalizationValue(stringInterpolation: stringInterpolation)) }

    /// The key, with what fills its blanks: they are in the default value.
    var phrase: Phrase { var phrase = defaultValue; phrase.key = key; return phrase }
    var text: String { Catalog.text(key, defaultValue, table: table, language: chosen.map(Catalog.language) ?? Catalog.language, locale: locale) }
}

extension String {
    public typealias LocalizationValue = Phrase
    public init(localized keyAndValue: LocalizationValue, table: String? = nil, bundle: AppBundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = keyAndValue.text(table: table, locale: locale)
    }
    public init(localized key: StaticString, defaultValue: LocalizationValue, table: String? = nil, bundle: AppBundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = Catalog.text("\(key)", defaultValue, table: table, language: Catalog.language, locale: Optional(locale).appLocale)
    }
    // A text between quotes is a `LocalizationValue` first.
    @_disfavoredOverload public init(localized resource: LocalizedStringResource) { self = resource.text }
}

/// The app's files, taken out of the APK by Kotlin (`assets/app`). Takes the place of `Bundle`.
public struct AppBundle: Sendable {
    public static let main = AppBundle()
    public func url(forResource name: String, withExtension type: String) -> URL? {
        let url = Folders.resources.appending(path: "\(name).\(type)")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }
    /// The text as the catalog has it: its blanks are not filled.
    public func localizedString(forKey key: String, value: String?, table: String?) -> String {
        Catalog.format(key, table: table, language: Catalog.language) ?? (value?.isEmpty == false ? value! : key)
    }
}
