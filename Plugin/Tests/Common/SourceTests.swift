#if !os(Android)
import Foundation
import Testing

/// Swift and Kotlin only know each other by name: a forgotten one closes the app when it is called. Read from the sources, which the simulator can open.
@Suite struct SourceTests {
    private func read(_ path: String) throws -> String {
        try String(contentsOf: URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../..").appending(path: path), encoding: .utf8)
    }
    private let kotlin = "Android/Kotlin/src/main/kotlin/io/github/frankois944/salangane/"
    private func names(_ text: String, _ pattern: Regex<(Substring, Substring)>) -> Set<String> { Set(text.matches(of: pattern).map { String($0.output.1) }) }

    @Test func kotlinFindsEverySwiftFunction() throws {
        let asked = names(try read(kotlin + "Bridge.kt"), #/external fun (\w+)\(/#)
        let given = names(try read("Sources/AndroidBridge/Bridge.swift"), #/@_cdecl\("Java_io_github_frankois944_salangane_Bridge_(\w+)"\)/#)
        #expect(!asked.isEmpty && asked == given)
    }
    /// Java looks for a function by its name and the types of its values: `(ILjava/lang/String;)V`.
    @Test func swiftFindsEveryKotlinFunction() throws {
        let swift = try read("Sources/AndroidBridge/Bridge.swift"), system = try read(kotlin + "AndroidSystem.kt")
        let codes = ["String": "Ljava/lang/String;", "Int": "I", "Float": "F", "Long": "J", "Double": "D", "Boolean": "Z", "IntArray": "[I"]
        var given: [String: String] = [:]
        for match in system.matches(of: #/\n    fun (\w+)\(([^)]*)\)/#) {
            given[String(match.output.1)] = "(" + match.output.2.split(separator: ",").map { codes[$0.split(separator: ":").last!.trimmingCharacters(in: .whitespaces)] ?? "?" }.joined() + ")"
        }
        let asked = swift.matches(of: #/\("(\w+)", "(\([^"]*\))[^"]*"\)/#).map { (String($0.output.1), String($0.output.2)) }
        #expect(asked.count > 5)
        for (name, types) in asked { #expect(given[name] == types, "\(name)") }
        // What Swift calls must have been looked up first.
        #expect(names(swift, #/call\("(\w+)"/#).isSubset(of: Set(asked.map(\.0))))
    }
    @Test func everyDrawingHasItsReplay() throws {
        let host = try read("Sources/SwiftUI/Host.swift"), drawings = try read(kotlin + "Drawings.kt")
        let line = try #require(host.split(separator: "\n").first { $0.contains("enum Order: Int32") })
        let count = line.split(separator: ",").count
        for number in 1...count { #expect(drawings.contains("\n            \(number) -> "), "drawing \(number) is unknown to Kotlin") }
        #expect(!drawings.contains("\n            \(count + 1) -> "))
    }
}
#endif
