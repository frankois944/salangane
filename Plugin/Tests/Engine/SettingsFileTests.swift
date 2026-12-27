import Foundation
import Testing
@testable import CoreGraphics

/// What an app finds again when it is opened the next time. Each test has a file of its own: what another one left there would hide a mistake.
@Suite struct SettingsFileTests {
    private let file = URL(filePath: FileManager.default.currentDirectoryPath).appending(path: "settings-\(UUID().uuidString).json")

    /// The same settings, as another launch of the app reads them. They are written a little later: it waits for them, without counting on an exact time.
    private func reopened(until isWritten: (SavedDefaults) -> Bool) async throws -> SavedDefaults {
        for _ in 0..<200 {
            let settings = SavedDefaults(file: file)
            if isWritten(settings) { return settings }
            try await Task.sleep(for: .milliseconds(25))
        }
        return SavedDefaults(file: file)
    }

    @Test func everyTypeComesBack() async throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let settings = SavedDefaults(file: file)
        settings.set(true, forKey: "bool"); settings.set(1, forKey: "int"); settings.set(1.5, forKey: "double"); settings.set("é \"a\"\n", forKey: "text"); settings.set(Data([0, 255]), forKey: "data")
        settings.set(["a", "b"], forKey: "list"); settings.set([["name": "a", "on": true], ["count": 2]], forKey: "rows"); settings.set(["deep": ["x": 2.5]], forKey: "table")
        settings.set("last", forKey: "last")

        let again = try await reopened { $0.string(forKey: "last") == "last" }
        #expect(again.object(forKey: "bool") as? Bool == true && again.object(forKey: "int") as? Int == 1 && again.object(forKey: "double") as? Double == 1.5)
        // `true` and `1` are not the same setting.
        #expect(again.object(forKey: "bool") as? Int == nil && again.object(forKey: "int") as? Bool == nil)
        #expect(again.string(forKey: "text") == "é \"a\"\n" && again.data(forKey: "data") == Data([0, 255]) && again.stringArray(forKey: "list") == ["a", "b"])
        let rows = again.object(forKey: "rows") as? [[String: Any]]
        #expect(rows?.count == 2 && rows?.first?["name"] as? String == "a" && rows?.first?["on"] as? Bool == true && rows?.last?["count"] as? Int == 2)
        #expect((again.dictionary(forKey: "table")?["deep"] as? [String: Any])?["x"] as? Double == 2.5)
        #expect(again.dictionaryRepresentation().count == 9)
    }

    @Test func removedStaysRemoved() async throws {
        defer { try? FileManager.default.removeItem(at: file) }
        let settings = SavedDefaults(file: file)
        settings.set("a", forKey: "kept"); settings.set("b", forKey: "removed")
        let first = try await reopened { $0.string(forKey: "removed") == "b" }
        #expect(first.string(forKey: "kept") == "a" && first.string(forKey: "removed") == "b")
        first.removeObject(forKey: "removed")
        let second = try await reopened { $0.string(forKey: "removed") == nil }
        #expect(second.string(forKey: "kept") == "a" && second.object(forKey: "removed") == nil)
    }

    /// A first launch, then a file nobody can read: the app starts without settings, and can save again.
    @Test func nothingToRead() async throws {
        defer { try? FileManager.default.removeItem(at: file) }
        #expect(SavedDefaults(file: file).dictionaryRepresentation().isEmpty)
        try Data("{ \"a\": ".utf8).write(to: file)
        let settings = SavedDefaults(file: file)
        #expect(settings.dictionaryRepresentation().isEmpty)
        settings.set(3, forKey: "a")
        #expect(try await reopened { $0.integer(forKey: "a") == 3 }.integer(forKey: "a") == 3)
    }
}
