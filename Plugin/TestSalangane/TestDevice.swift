import Foundation

/// The only Android device the app and the pictures are tested on: always the same screen and the same Android, or the pictures of reference would mean nothing.
///
/// Changing it means looking at every picture again, then `--record`.
enum TestDevice {
    private static let width = 1080, height = 2400, density = 420, version = 37
    static let advice = "Create an emulator \"Medium Phone\" in Android Studio, with Android API \(version) for arm64, or only test the engine with --engine"

    static func choose(_ wanted: String?, among devices: Devices, any: Bool, log: URL) throws -> Devices.Choice {
        if let wanted { return try devices.choose(.device(wanted), log: log) }
        let lines = try start(devices.adb, ["devices"]).text.split(whereSeparator: \.isNewline).map { $0.split(separator: "\t") }
        let ready = lines.filter { $0.count == 2 && $0[1] == "device" }.map { String($0[0]) }
        if let device = try ready.first(where: { try gap($0, devices.adb) == nil }) ?? (any ? ready.first : nil) { return Devices.Choice(device: device, start: nil) }
        // None is open: the settings of the emulators say which one has this screen.
        let folders = ((try? FileManager.default.contentsOfDirectory(atPath: devices.emulators.path)) ?? []).filter { $0.hasSuffix(".avd") }.sorted()
        let fitting = folders.first { folder in
            let lines = ((try? String(contentsOf: devices.emulators.appending(path: "\(folder)/config.ini"), encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).map { $0.replacing(" ", with: "") }
            return ["hw.lcd.width=\(width)", "hw.lcd.height=\(height)", "hw.lcd.density=\(density)"].allSatisfy(lines.contains) && lines.contains { $0.hasPrefix("image.sysdir.1=system-images/android-\(version)") }
        }
        guard let fitting else { throw Failure("The device of the tests is missing. \(advice)") }
        return try devices.choose(.emulator(String(fitting.dropLast(4))), log: log)
    }

    /// What makes a device different from the one of the tests, if anything.
    static func gap(_ device: String, _ adb: URL) throws -> String? {
        func ask(_ command: String) throws -> String { try start(adb, ["-s", device, "shell", command]).text }
        // A changed size comes after the real one: the last line counts.
        func last(_ text: String) -> String { text.split(whereSeparator: \.isNewline).last?.split(separator: " ").last.map(String.init) ?? "" }
        let screen = last(try ask("wm size")), dots = last(try ask("wm density")), api = last(try ask("getprop ro.build.version.sdk")), letters = last(try ask("settings get system font_scale"))
        if screen != "\(width)x\(height)" { return "its screen is \(screen), not \(width)x\(height)" }
        if dots != "\(density)" { return "its density is \(dots), not \(density)" }
        if api != "\(version)" { return "its Android API is \(api), not \(version)" }
        // Never changed, Android has no value for it.
        return ["1.0", "1", "null"].contains(letters) ? nil : "its text size is \(letters), not 1.0"
    }
}
