import CoreGraphics
import Foundation

/// An `.xcstrings` catalog, read once at launch.
public final class Catalog: Sendable {
    /// A text, in all the forms its language gives it depending on a number. "other" always exists.
    private struct Forms {
        var other: String, others: [String: String] = [:]
        func text(for number: Double?, _ locale: Locale) -> String {
            guard let number, !others.isEmpty else { return other }
            // A text written for zero is used even where the language has no such form: "No file".
            return (number == 0 ? others["zero"] : nil) ?? others[Plurals.form(of: number, in: locale)] ?? other
        }
    }
    /// `parts`: the pieces that vary each with their own number, "%#@cats@ and %#@dogs@". `place` is the position of that number.
    private struct Entry {
        var forms: Forms, parts: [String: (place: Int, forms: Forms)] = [:]
        var hasBlanks: Bool { !parts.isEmpty || forms.other.replacingOccurrences(of: "%%", with: "").contains(#/%(\d+\$)?[-+0-9.]*[hlq]*[@diufFeEgG]/#) }
    }
    /// By language, then by key. All of them: a text can ask for another language than the app's.
    private let entries: [String: [String: Entry]]
    nonisolated(unsafe) private static var tables: [String: Catalog] = [:]
    /// The language the app is written in, and those it is translated into.
    nonisolated(unsafe) private static var source = "en", known: Set<String> = []
    /// The app's language: the first of the device's that its catalogs speak, otherwise the one it is written in.
    nonisolated(unsafe) public private(set) static var language = "en"
    /// Dates and numbers follow the app's language, not the system's.
    nonisolated(unsafe) public private(set) static var locale = Locale(identifier: "en")

    /// Call at launch, before any screen.
    public static func install(_ catalogs: [String: Data], languages: [String]) {
        let roots = catalogs.compactMapValues { (try? JSONSerialization.jsonObject(with: $0)) as? [String: Any] }
        tables = roots.mapValues(Catalog.init)
        source = roots["Localizable"]?["sourceLanguage"] as? String ?? "en"
        known = Set(tables["Localizable"].map { Array($0.entries.keys) } ?? []).union([source])
        (language, locale) = (source, Locale(identifier: source))
        for wanted in languages {
            // "fr-CA" settles for "fr"; its dates and numbers remain Canadian.
            if let name = translated(wanted) { (language, locale) = (name, Locale(identifier: wanted)); return }
        }
    }
    private static func translated(_ wanted: String) -> String? {
        var name = wanted.replacingOccurrences(of: "_", with: "-")
        while !known.contains(name) {
            guard let cut = name.lastIndex(of: "-") else { return nil }
            name = String(name[..<cut])
        }
        return name
    }
    static func language(for locale: Locale) -> String { translated(locale.identifier) ?? source }

    private init(_ root: [String: Any]) {
        var entries: [String: [String: Entry]] = [:]
        let strings = (root["strings"] as? [String: Any] ?? [:]).compactMapValues { $0 as? [String: Any] }
        for (key, content) in strings {
            for case let (language, words as [String: Any]) in content["localizations"] as? [String: Any] ?? [:] {
                guard let forms = Self.forms(words) else { continue }
                var entry = Entry(forms: forms)
                for case let (name, part as [String: Any]) in words["substitutions"] as? [String: Any] ?? [:] {
                    guard let place = part["argNum"] as? Int, var forms = Self.forms(part) else { continue }
                    // "%arg" is the number of this piece.
                    let number = "%\(place)$\(part["formatSpecifier"] as? String ?? "lld")"
                    forms.other = forms.other.replacingOccurrences(of: "%arg", with: number)
                    forms.others = forms.others.mapValues { $0.replacingOccurrences(of: "%arg", with: number) }
                    entry.parts[name] = (place, forms)
                }
                entries[language, default: [:]][key] = entry
            }
        }
        // A key written by hand and with blanks, `.cartCount(3)`, shows its name where its translation is missing: the numbers alone would mean nothing.
        let source = root["sourceLanguage"] as? String ?? "en"
        for key in strings.keys where strings[key]?["extractionState"] as? String == "manual" && entries[source]?[key]?.hasBlanks == true {
            for language in entries.keys where entries[language]?[key] == nil { entries[language]?[key] = Entry(forms: Forms(other: key)) }
        }
        self.entries = entries
    }

    private static func forms(_ words: [String: Any]) -> Forms? {
        func value(_ any: Any?) -> String? {
            guard let text = ((any as? [String: Any])?["stringUnit"] as? [String: Any])?["value"] as? String else { return nil }
            // "%1$(name)@": the name is only for the code.
            return text.contains("(") ? text.replacing(#/%%|%(\d+\$)?\(\w+\)/#) { $0.output.0 == "%%" ? "%%" : "%\($0.output.1 ?? "")" } : text
        }
        let variations = words["variations"] as? [String: Any]
        if let plural = variations?["plural"] as? [String: Any], let other = value(plural["other"]) { return Forms(other: other, others: plural.compactMapValues(value)) }
        return (value((variations?["device"] as? [String: Any])?["other"]) ?? value(words)).map { Forms(other: $0) }
    }

    /// A table that is not translated at all into this language stays in the one it is written in.
    private static func entry(_ key: String, _ table: String?, _ language: String) -> Entry? {
        let entries = tables[table ?? "Localizable"]?.entries
        return (entries?[language] ?? entries?[source])?[key]
    }
    static func format(_ key: String, table: String?, language: String) -> String? { entry(key, table, language)?.forms.other }

    /// Without a translation, `value` is displayed: it is the key, unless the code gives a default text.
    static func text(_ key: String, _ value: Phrase, table: String?, language: String, locale: Locale) -> String {
        let entry = entry(key, table, language), arguments = value.arguments
        // Without pieces, the first number decides for the whole text.
        let format = entry?.forms.text(for: arguments.lazy.compactMap(\.number).first, locale) ?? value.key
        guard !arguments.isEmpty else { return format }
        return fill(format, arguments, entry, language, locale)
    }
    private static func fill(_ format: String, _ arguments: [Phrase.Argument], _ entry: Entry?, _ language: String, _ locale: Locale) -> String {
        var result = "", next = 0, rest = Substring(format)
        while let mark = rest.firstIndex(of: "%") {
            result += rest[..<mark]
            rest = rest[rest.index(after: mark)...]
            if rest.first == "%" { result += "%"; rest = rest.dropFirst(); continue }
            var index = next
            let digits = rest.prefix { $0.isNumber }
            if let place = Int(digits), rest.dropFirst(digits.count).first == "$" { index = place - 1; rest = rest.dropFirst(digits.count + 1) } else { next += 1 }
            if rest.hasPrefix("#@"), let end = rest.dropFirst(2).firstIndex(of: "@") {
                if let part = entry?.parts[String(rest.dropFirst(2)[..<end])] {
                    let number = arguments.indices.contains(part.place - 1) ? arguments[part.place - 1].number : nil
                    result += fill(part.forms.text(for: number, locale), arguments, nil, language, locale)
                }
                rest = rest[rest.index(after: end)...]
                continue
            }
            // "%.2f", "%05lld": the way to write the number, then its type, already known.
            let style = rest.prefix { "+-0123456789.".contains($0) }, type = rest.dropFirst(style.count)
            let letter = type.drop { "hlq".contains($0) }.first.flatMap { "@diufFeEgG".contains($0) ? $0 : nil }
            if let letter { rest = type[type.index(after: type.firstIndex(of: letter)!)...] }
            if arguments.indices.contains(index) { result += write(arguments[index], String(style), letter ?? "@", language, locale) }
        }
        return result + rest
    }
    private static func write(_ argument: Phrase.Argument, _ style: String, _ letter: Character, _ language: String, _ locale: Locale) -> String {
        switch argument {
        case .text(let text): text
        case .int(let number): style.isEmpty ? number.formatted(.number.locale(locale)) : String(format: "%\(style)lld", locale: locale, number)
        case .double(let number):
            // Six decimals, like every "%lf" that does not say how many.
            if letter == "f" || letter == "@", let decimals = style.isEmpty ? 6 : style.first == "." ? Int(style.dropFirst()) : nil { number.formatted(.number.precision(.fractionLength(decimals)).locale(locale)) }
            else { String(format: "%\(style)\(letter == "@" ? "f" : letter)", locale: locale, number) }
        case .phrase(let phrase, let table): text(phrase.key, phrase, table: table, language: language, locale: locale)
        case .formatted(let value): value.write(locale)
        }
    }
}
