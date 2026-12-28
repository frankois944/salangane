import Foundation
import Testing
@testable import Tool

@Suite struct SimulatorsTests {
    /// What `simctl` writes: each iOS, with its devices.
    private func list(_ systems: [String: [(name: String, state: String)]]) throws -> Simulators {
        let devices = systems.mapValues { $0.map { ["name": $0.name, "udid": "id of \($0.name)", "state": $0.state, "isAvailable": true] as [String: Any] } }
        return try Simulators(json: JSONSerialization.data(withJSONObject: ["devices": Dictionary(uniqueKeysWithValues: devices.map { ("com.apple.CoreSimulator.SimRuntime.\($0)", $1) })]))
    }
    private func said(_ choice: () throws -> Simulators.Phone) -> String { do { return "chose \(try choice().name)" } catch { return "\(error)" } }

    @Test func fromTheOldestToTheNewest() throws {
        // As numbers: 9 comes before 18, and 18.6 before 18.10.
        let phones = try list(["iOS-27-3": [("iPhone 18 Pro", "Shutdown"), ("iPad mini", "Shutdown")], "iOS-9-3": [("iPhone 6", "Shutdown")], "iOS-18-10": [("iPhone 16e", "Shutdown")], "iOS-18-6": [("iPhone 16", "Booted")], "tvOS-27-3": [("Apple TV", "Booted")]]).phones
        #expect(phones.map(\.name) == ["iPhone 6", "iPhone 16", "iPhone 16e", "iPhone 18 Pro", "iPad mini"])
        #expect(phones[1] == Simulators.Phone(name: "iPhone 16", id: "id of iPhone 16", isOpen: true, system: [18, 6]))
    }
    @Test func bothDesigns() throws {
        let closed = try list(["iOS-27-3": [("iPhone 18 Pro", "Shutdown"), ("iPhone 18", "Shutdown"), ("iPad mini", "Booted")], "iOS-18-6": [("iPhone 16 Pro", "Shutdown"), ("iPhone 16", "Shutdown"), ("iPad Air", "Booted")]])
        #expect(try closed.newest().name == "iPhone 18")
        #expect(try closed.withoutGlass().name == "iPhone 16")
        // Open: no need to start another one.
        let open = try list(["iOS-27-3": [("iPhone 18 Pro", "Booted"), ("iPhone 18", "Shutdown")], "iOS-18-6": [("iPhone 16 Pro", "Booted"), ("iPhone 16", "Shutdown")]])
        #expect(try open.newest().name == "iPhone 18 Pro")
        #expect(try open.withoutGlass().name == "iPhone 16 Pro")
    }
    @Test func anOldOneIsNeverTheModel() throws {
        let list = try list(["iOS-27-3": [("iPhone 18 Pro", "Shutdown")], "iOS-26-5": [("iPhone 17", "Booted")], "iOS-18-6": [("iPhone 16", "Booted")]])
        #expect(try list.newest().name == "iPhone 18 Pro")
        #expect(try list.withoutGlass().name == "iPhone 16")
        // Unless it is asked for.
        #expect(try list.newest("iPhone 16").name == "iPhone 16")
    }
    @Test func sameNameTwice() throws {
        let list = try list(["iOS-27-3": [("iPhone 16", "Shutdown")], "iOS-18-6": [("iPhone 16", "Booted")]])
        #expect(try list.newest("iPhone 16").system == [27, 3])
    }
    @Test func missing() throws {
        let none = try list([:]), onlyNew = try list(["iOS-27-3": [("iPhone 18 Pro", "Shutdown")], "iOS-18-6": [("iPad Air", "Shutdown")]])
        #expect(said { try none.newest() }.hasPrefix("No iPhone simulator: add one in Xcode"))
        #expect(said { try onlyNew.newest("iPhone 3") } == "No simulator named iPhone 3")
        // It says how to get it.
        #expect(said { try onlyNew.withoutGlass() }.contains("xcodebuild -downloadPlatform iOS -buildVersion 18.6"))
        #expect(throws: (any Error).self) { try Simulators(json: Data("nothing".utf8)) }
    }
}
