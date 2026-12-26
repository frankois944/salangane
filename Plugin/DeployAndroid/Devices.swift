import Foundation

/// The devices `adb` knows, and the emulators that can be started when there is none.
struct Devices {
    let sdk: URL
    /// Where Android keeps the emulators of this Mac.
    var emulators = ProcessInfo.processInfo.environment["ANDROID_AVD_HOME"].map { URL(filePath: $0) } ?? FileManager.default.homeDirectoryForCurrentUser.appending(path: ".android/avd")
    /// How long an emulator can take to start, in seconds.
    var patience = 240.0
    var adb: URL { sdk.appending(path: "platform-tools/adb") }
    private var emulator: URL { sdk.appending(path: "emulator/emulator") }

    /// An emulator that was just started: it can only receive an app later.
    struct Start { let process: Int32, log: URL }
    struct Choice { let device: String, start: Start? }

    /// What is asked for. Without a name, the first of the list.
    enum Request: Equatable { case device(String?), emulator(String?) }

    /// `--device`, `--device name` or `--device=name`, taken out of the arguments. SwiftPM's own reader wants a name every time.
    static func request(from arguments: inout [String]) throws -> Request? {
        var found: [Request] = [], others: [String] = [], rest = arguments[...]
        while let argument = rest.popFirst() {
            let parts = argument.split(separator: "=", maxSplits: 1).map(String.init)
            guard let option = parts.first, ["--device", "--emulator"].contains(option) else { others.append(argument); continue }
            let name = parts.count == 2 ? parts[1] : rest.first.flatMap { $0.hasPrefix("-") ? nil : $0 }
            if parts.count == 1, name != nil { rest.removeFirst() }
            found.append(option == "--device" ? .device(name) : .emulator(name))
        }
        guard found.count <= 1 else { throw Failure("Choose one device: only one --device or --emulator") }
        arguments = others
        return found.first
    }

    /// A device `adb` sees, ready or not.
    struct Connected { let name: String, state: String; var isReady: Bool { state == "device" } }
    func connected() throws -> [Connected] {
        // The first line is a title; then, "name <tab> state".
        try read(adb, ["devices"]).split(whereSeparator: \.isNewline).compactMap { line in
            let parts = line.split(separator: "\t")
            return parts.count == 2 ? Connected(name: String(parts[0]), state: String(parts[1])) : nil
        }
    }

    /// The emulators that can be started.
    func installed() throws -> [String] {
        // The tool can also say something else there.
        try read(emulator, ["-list-avds"]).split(whereSeparator: \.isNewline).map(String.init).filter { $0.wholeMatch(of: /[A-Za-z0-9._-]+/) != nil }
    }

    /// What Android says of itself, empty if it does not answer.
    func property(_ name: String, of device: String) -> String { ((try? read(adb, ["-s", device, "shell", "getprop", name])) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The device to use. An emulator is started if nothing is ready, or if the one that is named is not open: what it says goes in `log`.
    func choose(_ request: Request, log: URL) throws -> Choice {
        let known = try connected()
        let ready = known.filter(\.isReady).map(\.name)
        switch request {
        case .device(let name?):
            guard ready.contains(name) else { throw Failure("\(name) is not ready. Ready devices:\n\(ready.isEmpty ? "  none" : ready.map { "  \($0)" }.joined(separator: "\n"))") }
            return Choice(device: name, start: nil)
        case .device(nil):
            guard let first = ready.first else { throw Failure("No Android device ready: plug one in, start an emulator with --emulator, or only build with --build-only") }
            return Choice(device: first, start: nil)
        case .emulator(let name):
            if name == nil {
                // One that is starting counts too: a second one would be of no use.
                if let first = ready.first ?? known.first(where: { $0.name.hasPrefix("emulator-") })?.name { return Choice(device: first, start: nil) }
            }
            return try start(name, known: known.map(\.name), log: log)
        }
    }

    /// Waits until Android can receive an app. A device that was already there answers at once.
    func wait(for choice: Choice) throws {
        let end = Date.now.addingTimeInterval(patience)
        while (try? read(adb, ["-s", choice.device, "shell", "getprop", "sys.boot_completed"]).trimmingCharacters(in: .whitespacesAndNewlines)) != "1" {
            if let start = choice.start, kill(start.process, 0) != 0 {
                let said = ((try? String(contentsOf: start.log, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).suffix(8).joined(separator: "\n")
                throw Failure("The emulator stopped before it was ready:\n\(said)")
            }
            guard Date.now < end else { throw Failure("\(choice.device) did not finish starting in \(Int(patience)) seconds") }
            Thread.sleep(forTimeInterval: min(1, patience / 10))
        }
    }

    private func start(_ wanted: String?, known: [String], log: URL) throws -> Choice {
        guard FileManager.default.isExecutableFile(atPath: emulator.path) else { throw Failure("\(emulator.path) is missing: install the emulator with Android Studio") }
        let names = try installed()
        guard !names.isEmpty else { throw Failure("This Mac has no Android emulator: create one with Android Studio") }
        if let wanted, !names.contains(wanted) { throw Failure("\(wanted) is not an emulator of this Mac. Emulators:\n\(names.map { "  \($0)" }.joined(separator: "\n"))") }
        let running = known.filter { $0.hasPrefix("emulator-") }
        if let wanted, let device = running.first(where: { (try? read(adb, ["-s", $0, "emu", "avd", "name"]))?.split(whereSeparator: \.isNewline).first.map(String.init) == wanted }) { return Choice(device: device, start: nil) }
        let name = wanted ?? names[0]
        // Its port gives its name in `adb`.
        guard let port = stride(from: 5554, through: 5682, by: 2).first(where: { !running.contains("emulator-\($0)") }) else { throw Failure("Too many emulators are open") }
        try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
        // `set -m`: a group of its own. It stays open after this command, even stopped with Ctrl-C.
        let process = try read(URL(filePath: "/bin/sh"), ["-c", "set -m; nohup \"$0\" -avd \"$1\" -port \"$2\" < /dev/null > \"$3\" 2>&1 & echo $!", emulator.path, name, "\(port)", log.path])
        guard let id = Int32(process.trimmingCharacters(in: .whitespacesAndNewlines)) else { throw Failure("The emulator \(name) could not be started") }
        print("Starting the emulator \(name)")
        return Choice(device: "emulator-\(port)", start: Start(process: id, log: log))
    }

    /// Without its errors: a device that is starting refuses everything at first.
    private func read(_ tool: URL, _ arguments: [String]) throws -> String {
        let process = Process(), pipe = Pipe()
        (process.executableURL, process.arguments, process.standardOutput, process.standardError) = (tool, arguments, pipe, FileHandle.nullDevice)
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure("\(tool.lastPathComponent) failed (code \(process.terminationStatus))") }
        return String(decoding: data, as: UTF8.self)
    }
}
