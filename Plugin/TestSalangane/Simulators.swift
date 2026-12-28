import Foundation

/// The iPhone simulators of this Mac.
struct Simulators {
    struct Phone: Equatable { let name: String, id: String, isOpen: Bool, system: [Int] }
    /// From the oldest iOS to the newest, then in Xcode's order.
    let phones: [Phone]

    /// What `simctl list devices available --json` writes.
    init(json: Data) throws {
        struct List: Decodable { struct Device: Decodable { let name: String, udid: String, state: String }; let devices: [String: [Device]] }
        let systems = try JSONDecoder().decode(List.self, from: json).devices.compactMap { name, devices -> (version: [Int], devices: [List.Device])? in
            // "com.apple.CoreSimulator.SimRuntime.iOS-18-6"
            guard let words = name.split(separator: ".").last?.split(separator: "-"), words.first == "iOS" else { return nil }
            return (words.dropFirst().compactMap { Int($0) }, devices)
        }
        phones = systems.sorted { $0.version.lexicographicallyPrecedes($1.version) }.flatMap { system in
            system.devices.map { Phone(name: $0.name, id: $0.udid, isOpen: $0.state == "Booted", system: system.version) }
        }
    }

    /// The iPhone that says what is right: with the newest iOS, and already open if there is one. An older one, even open, has another design.
    func newest(_ wanted: String? = nil) throws -> Phone {
        let iPhones = phones.filter { wanted == nil ? $0.name.hasPrefix("iPhone") : $0.name == wanted }, latest = iPhones.filter { $0.system == iPhones.last?.system }
        guard let phone = latest.last(where: \.isOpen) ?? latest.last else { throw Failure(wanted.map { "No simulator named \($0)" } ?? "No iPhone simulator: add one in Xcode, or choose another with --simulator") }
        return phone
    }

    /// An iPhone with the last iOS from before Liquid Glass: the newer ones do not let an app refuse it for long.
    func withoutGlass() throws -> Phone {
        let old = phones.filter { $0.name.hasPrefix("iPhone") && $0.system.first == 18 }
        guard let phone = old.last(where: \.isOpen) ?? old.last else { throw Failure("No iPhone simulator with iOS 18, which shows the design from before Liquid Glass. To download it, about 9 GB:\n  xcodebuild -downloadPlatform iOS -buildVersion 18.6") }
        return phone
    }
}
