import Foundation

// Les textes traduits. Le texte écrit dans le code est la clé, comme sur l'iPad ; le catalogue est le même fichier.

public struct Phrase: Hashable, Sendable, ExpressibleByStringInterpolation {
    var key: String
    var arguments: [Argument] = []
    struct Argument: Hashable, Sendable { let text: String; let number: Int? }

    public init(stringLiteral value: String) { key = value.replacingOccurrences(of: "%", with: "%%") }
    public init(stringInterpolation: StringInterpolation) { (key, arguments) = (stringInterpolation.key, stringInterpolation.arguments) }
    public init(_ value: String) { self.init(stringLiteral: value) }

    public struct StringInterpolation: StringInterpolationProtocol, Sendable {
        var key = "", arguments: [Argument] = []
        public init(literalCapacity: Int, interpolationCount: Int) {}
        public mutating func appendLiteral(_ literal: String) { key += literal.replacingOccurrences(of: "%", with: "%%") }
        mutating func add(_ code: String, _ text: String, _ number: Int? = nil) { key += code; arguments.append(Argument(text: text, number: number)) }
        public mutating func appendInterpolation(_ value: String) { add("%@", value) }
        public mutating func appendInterpolation(_ value: Substring) { add("%@", String(value)) }
        public mutating func appendInterpolation(_ value: Int) { add("%lld", value.formatted(), value) }
        public mutating func appendInterpolation(_ value: Double) { add("%lf", value.formatted()) }
        public mutating func appendInterpolation(_ value: Phrase) { add("%@", value.text()) }
        public mutating func appendInterpolation(_ value: Text) { add("%@", value.plain) }
        public mutating func appendInterpolation<F: FormatStyle>(_ value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { add("%@", format.locale(Catalog.locale).format(value)) }
        public mutating func appendInterpolation<T>(_ value: T) { add("%@", String(describing: value)) }
    }

    func text(table: Catalog = .app) -> String { table.text(key, arguments) }
}
public typealias LocalizedStringKey = Phrase
public typealias LocalizedStringResource = Phrase

extension LocalizedStringKey { public typealias LocalizationValue = Phrase }

extension String {
    public typealias LocalizationValue = Phrase
    public init(localized phrase: Phrase, table: String? = nil, bundle: Bundle? = nil, locale: Locale = .current, comment: StaticString? = nil) {
        self = phrase.text(table: table.map(Catalog.named) ?? .app)
    }
}

/// Un catalogue `.xcstrings`, lu une fois au lancement.
public final class Catalog: @unchecked Sendable {
    private struct Entry { var other: String; var one: String? }
    private let entries: [String: Entry]
    nonisolated(unsafe) static var app = Catalog(Data())
    nonisolated(unsafe) private static var others: [String: Catalog] = [:]
    /// La langue de l'app : la première de l'appareil que ses catalogues parlent, sinon celle où elle est écrite.
    nonisolated(unsafe) public private(set) static var language = "en"
    /// Les dates et les nombres suivent la langue de l'app, pas celle du système.
    nonisolated(unsafe) public private(set) static var locale = Locale(identifier: "en")

    /// À appeler au lancement, avant tout écran.
    public static func install(_ catalogs: [String: Data], languages: [String]) {
        choose(from: languages, catalogs["Localizable"])
        for (name, data) in catalogs { if name == "Localizable" { app = Catalog(data) } else { others[name] = Catalog(data) } }
    }
    private static func choose(from languages: [String], _ data: Data?) {
        let root = data.flatMap { try? JSONSerialization.jsonObject(with: $0) } as? [String: Any], source = root?["sourceLanguage"] as? String
        var known = Set(source.map { [$0] } ?? [])
        for case let entry as [String: Any] in (root?["strings"] as? [String: Any] ?? [:]).values { known.formUnion((entry["localizations"] as? [String: Any] ?? [:]).keys) }
        for wanted in languages {
            // « fr-CA » se contente de « fr » ; ses dates et ses nombres restent ceux du Canada.
            var name = wanted
            while true {
                if known.isEmpty || known.contains(name) { (language, locale) = (name, Locale(identifier: wanted)); return }
                guard let cut = name.lastIndex(of: "-") else { break }
                name = String(name[..<cut])
            }
        }
        language = source ?? "en"
        locale = Locale(identifier: language)
    }
    static func named(_ name: String) -> Catalog { others[name] ?? app }

    private init(_ data: Data) {
        var entries: [String: Entry] = [:]
        let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        func value(_ any: Any?) -> String? { ((any as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String }
        for (key, content) in root?["strings"] as? [String: Any] ?? [:] {
            let languages = (content as? [String: Any])?["localizations"] as? [String: Any]
            guard let words = (languages?[Self.language] ?? (root?["sourceLanguage"] as? String).flatMap { languages?[$0] }) as? [String: Any] else { continue }
            let variations = words["variations"] as? [String: Any]
            if let plural = variations?["plural"] as? [String: Any], let other = value(plural["other"]) {
                entries[key] = Entry(other: other, one: value(plural["one"]))
            } else if let device = variations?["device"] as? [String: Any], let other = value(device["other"]) {
                entries[key] = Entry(other: other)
            } else if let text = value(words) { entries[key] = Entry(other: text) }
        }
        self.entries = entries
    }

    /// Zéro est au singulier en français, au pluriel en anglais. Les langues à plus de deux formes ne sont pas suivies.
    private static func isOne(_ number: Int) -> Bool { number == 1 || number == 0 && ["fr", "pt"].contains(language.prefix(2)) }

    func text(_ key: String, _ arguments: [Phrase.Argument]) -> String {
        let entry = entries[key], isOne = arguments.first { $0.number != nil }.map { Self.isOne(abs($0.number!)) } ?? false
        let format = (isOne ? entry?.one : nil) ?? entry?.other ?? key
        guard format.contains("%") else { return format }
        var result = "", next = 0, rest = Substring(format)
        while let mark = rest.firstIndex(of: "%") {
            result += rest[..<mark]
            rest = rest[rest.index(after: mark)...]
            if rest.first == "%" { result += "%"; rest = rest.dropFirst(); continue }
            var index = next
            let digits = rest.prefix { $0.isNumber }
            if !digits.isEmpty, rest.dropFirst(digits.count).first == "$" { index = Int(digits)! - 1; rest = rest.dropFirst(digits.count + 1) } else { next += 1 }
            let code = ["@", "lld", "lf", "d"].first { rest.hasPrefix($0) } ?? ""
            rest = rest.dropFirst(code.count)
            if arguments.indices.contains(index) { result += arguments[index].text }
        }
        return result + rest
    }
}
