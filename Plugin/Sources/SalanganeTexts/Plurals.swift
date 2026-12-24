import Foundation
// The library Foundation already relies on for its dates and numbers, on Android as on Apple's side: the same rules, in every language, with no table to maintain.
// Its functions start with "swift_" there, so as not to be mistaken for those of the system.
internal import _FoundationICU

/// The form a number asks for in a language: "one", "few", "many"… That of the `locale` given for the numbers, as on Apple's side.
enum Plurals {
    private static let lock = NSLock()
    /// Opening the rules of a language reads files: once is enough.
    nonisolated(unsafe) private static var opened: [String: OpaquePointer] = [:]

    static func form(of number: Double, in locale: Locale) -> String {
        let language = locale.identifier
        return lock.withLock {
            var status = U_ZERO_ERROR
            guard let rules = opened[language] ?? swift_uplrules_open(language, &status), status.rawValue <= U_ZERO_ERROR.rawValue else { return "other" }
            opened[language] = rules
            var letters = [UInt16](repeating: 0, count: 16)
            let count = swift_uplrules_select(rules, number, &letters, Int32(letters.count), &status)
            return status.rawValue <= U_ZERO_ERROR.rawValue ? String(decoding: letters.prefix(Int(count)), as: UTF16.self) : "other"
        }
    }
}
