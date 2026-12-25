import Foundation
import PackagePlugin

/// `swift package --disable-sandbox deploy-android`: builds the Android app, installs it and opens it.
///
/// The work is still done by Gradle, which also builds the Swift: this command only spares you from knowing it.
@main
struct DeployAndroid: CommandPlugin {
    private static let usage = """
        swift package --disable-sandbox deploy-android [options] [-- Gradle options]

          --build-only        builds without installing
          --debug             installs a version Xcode can debug, without opening it: the Run button does (see the "Android" scheme)
          --device <name>     the device, as "adb devices" names it; not needed if there is only one
        """

    func performCommand(context: PluginContext, arguments: [String]) async throws {
        // What follows "--" is for Gradle, even if one of our options has the same name.
        let own = Array(arguments.prefix { $0 != "--" })
        var options = ArgumentExtractor(own)
        let wantsHelp = options.extractFlag(named: "help") > 0
        let buildOnly = options.extractFlag(named: "build-only") > 0
        let debug = options.extractFlag(named: "debug") > 0
        let device = options.extractOption(named: "device").last
        if wantsHelp { return print(Self.usage) }
        guard options.remainingArguments.isEmpty else { throw Failure("Unknown option: \(options.remainingArguments.joined(separator: " "))\n\n\(Self.usage)") }

        guard !(buildOnly && debug) else { throw Failure("--debug needs a device: it does not go with --build-only") }

        let package = context.package.directoryURL
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure("This package does not depend on Salangane") }
        try checkSandbox(package)
        try updateManifest(of: package, from: salangane)
        let project = try AndroidProject(package: package, salangane: salangane, description: describe(package, scratch: package)).write()

        // Before building: no point in waiting several minutes to learn that there is no device.
        let adb = buildOnly ? nil : try findADB(package)
        let target = try adb.map { try chooseDevice(device, adb: $0) }

        try run(salangane.appending(path: "Plugin/Android/Gradle/gradlew"), ["-p", project.path, ":app:assembleDebug"] + (debug ? ["-Psalangane.swift=debug"] : []) + arguments.dropFirst(own.count + 1))

        // Gradle writes the name of the app and of its file there.
        let output = project.appending(path: "app/build/outputs/apk/debug")
        let app = try JSONDecoder().decode(Output.self, from: Data(contentsOf: output.appending(path: "output-metadata.json")))
        guard let file = app.elements.first?.outputFile else { throw Failure("Gradle did not produce an app in \(output.path)") }
        let apk = output.appending(path: file)
        guard let adb, let target else { return print("App built: \(apk.path)") }

        // `-d`: go back to an older version, when switching branches for example.
        try run(adb, ["-s", target, "install", "-r", "-d", apk.path])
        // `am start` does not find the launch page by itself: it wants one in the DEFAULT category, which it usually is not.
        let answer = try read(adb, ["-s", target, "shell", "cmd", "package", "resolve-activity", "--brief", "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", app.applicationId])
        guard let page = answer.split(whereSeparator: \.isNewline).last, page.contains("/") else { throw Failure("\(app.applicationId) is installed, but has no launch page") }
        if debug {
            try prepareDebugger(in: package.appending(path: ".build/debugger", directoryHint: .isDirectory), build: project.appending(path: "app/build/debugger.json"),
                                salangane: salangane, adb: adb, device: target, app: app.applicationId, page: String(page))
            return print("\(app.applicationId) is ready to be debugged on \(target)")
        }
        // In single quotes: Android's shell reads this name, and a "$" would be a variable there.
        try run(adb, ["-s", target, "shell", "am", "start", "-n", "'\(page)'"])
        print("\(app.applicationId) is open on \(target)")
    }

    /// Puts in `folder` what Xcode's debugger reads when Run is pressed. Its path never changes: the scheme refers to it.
    private func prepareDebugger(in folder: URL, build: URL, salangane: URL, adb: URL, device: String, app: String, page: String) throws {
        guard var settings = try JSONSerialization.jsonObject(with: Data(contentsOf: build)) as? [String: String], let server = settings["server"] else { throw Failure("\(build.path) is not readable") }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Only the app can look at its own process: it needs its own copy of the server.
        let shared = "/data/local/tmp/salangane-lldb-server"
        try run(adb, ["-s", device, "push", server, shared])
        try run(adb, ["-s", device, "shell", "run-as \(app) sh -c 'rm -f lldb-server && cp \(shared) lldb-server && chmod 700 lldb-server'"])
        // The program every Android app runs in: it is what Xcode believes it launches.
        // Shared by all apps, because a scheme understands "~" in this path, but not "$(SRCROOT)".
        let programs = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Caches/Salangane/debugger", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: programs, withIntermediateDirectories: true)
        try run(adb, ["-s", device, "pull", "/system/bin/app_process64", programs.appending(path: "app_process64").path])

        settings.merge(["adb": adb.path, "device": device, "app": app, "page": page]) { $1 }
        try JSONSerialization.data(withJSONObject: settings, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]).write(to: folder.appending(path: "debugger.json"))
        try """
            script import os; os.environ["SALANGANE_DEBUGGER"] = \(literal(folder.path))
            command script import \(literal(salangane.appending(path: "Plugin/DeployAndroid/Debugger/salangane_lldb.py").path))

            """.write(to: folder.appending(path: "lldbinit"), atomically: true, encoding: .utf8)
    }

    /// In quotes, as LLDB and Python both read them.
    private func literal(_ text: String) -> String { "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\"" }

    /// After a change of Salangane version, updates the extensions at the bottom of `Package.swift`.
    private func updateManifest(of package: URL, from salangane: URL) throws {
        let manifest = package.appending(path: "Package.swift")
        let extensions = try String(contentsOf: salangane.appending(path: "Plugin/DeployAndroid/Template/Extensions.swift"), encoding: .utf8)
        guard let block = try ManifestBlock(updating: String(contentsOf: manifest, encoding: .utf8), with: extensions) else { return }
        // Tried on the side first: a manifest that no longer compiles would prevent running this command again.
        let trial = package.appending(path: ".build/migration", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: trial, withIntermediateDirectories: true)
        try block.text.write(to: trial.appending(path: "Package.swift"), atomically: true, encoding: .utf8)
        do { _ = try describe(trial, scratch: package) } catch {
            throw Failure("The extensions of this version of Salangane no longer fit Package.swift, which was not modified.\nFix the copy that is already up to date, at the lines SwiftPM reports, then put it in place:\n\n    cp .build/migration/Package.swift Package.swift")
        }
        try block.text.write(to: manifest, atomically: true, encoding: .utf8)
        try FileManager.default.removeItem(at: trial)
        print(block.wasEdited ? "Package.swift: Salangane's block had been edited, its content was replaced" : "Package.swift: Salangane extensions updated")
    }

    /// The manifest, as SwiftPM understands it.
    private func describe(_ package: URL, scratch: URL) throws -> String {
        // Separate: this command already holds `.build`.
        try read(URL(filePath: "/usr/bin/env"), ["swift", "package", "--package-path", package.path, "--scratch-path", scratch.appending(path: ".build/manifest").path, "dump-package"])
    }

    private struct Output: Decodable {
        struct Element: Decodable { let outputFile: String }
        let applicationId: String
        let elements: [Element]
    }

    // MARK: - Find

    /// Gradle writes outside the package and talks to other programs: SwiftPM's sandbox prevents it, with obscure errors.
    private func checkSandbox(_ package: URL) throws {
        let trial = package.appending(path: ".trial-\(UUID().uuidString)")
        guard FileManager.default.createFile(atPath: trial.path, contents: nil) else {
            throw Failure("Cannot write to \(package.path). Gradle does not work inside SwiftPM's sandbox:\n\n    swift package --disable-sandbox deploy-android")
        }
        try FileManager.default.removeItem(at: trial)
    }

    /// The same SDK as Gradle: `local.properties` comes before the environment.
    private func findADB(_ project: URL) throws -> URL {
        let properties = (try? String(contentsOf: project.appending(path: "local.properties"), encoding: .utf8)) ?? ""
        let written = properties.split(whereSeparator: \.isNewline).first { $0.hasPrefix("sdk.dir=") }.map { String($0.dropFirst("sdk.dir=".count)) }
        let environment = ProcessInfo.processInfo.environment
        guard let sdk = written ?? environment["ANDROID_HOME"] ?? environment["ANDROID_SDK_ROOT"] else { throw Failure("Android SDK not found: set sdk.dir in \(project.path)/local.properties") }
        let adb = URL(filePath: sdk).appending(path: "platform-tools/adb")
        guard FileManager.default.isExecutableFile(atPath: adb.path) else { throw Failure("\(adb.path) is missing") }
        return adb
    }

    private func chooseDevice(_ wanted: String?, adb: URL) throws -> String {
        // The first line is a title; then, "name <tab> state".
        let devices = try read(adb, ["devices"]).split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let parts = line.split(separator: "\t")
            return parts.count == 2 && parts[1] == "device" ? String(parts[0]) : nil
        }
        let list = devices.map { "  \($0)" }.joined(separator: "\n")
        if let wanted {
            guard devices.contains(wanted) else { throw Failure("\(wanted) is not ready. Ready devices:\n\(list.isEmpty ? "  none" : list)") }
            return wanted
        }
        guard let first = devices.first else { throw Failure("No Android device ready: plug one in, open an emulator, or only build with --build-only") }
        guard devices.count == 1 else { throw Failure("Several devices: choose one with --device\n\(list)") }
        return first
    }

    // MARK: - Run

    private func run(_ tool: URL, _ arguments: [String]) throws {
        let process = Process()
        process.executableURL = tool
        process.arguments = arguments
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        // Without colors or links: they keep Xcode from recognizing an error and opening the right file.
        var line = Data()
        func show() {
            let text = String(decoding: line, as: UTF8.self).replacingOccurrences(of: "\u{1B}(\\[[0-9;]*m|\\]8;;[^\u{1B}]*\u{1B}\\\\)", with: "", options: .regularExpression)
            FileHandle.standardOutput.write(Data(text.utf8))
            line.removeAll()
        }
        while case let data = pipe.fileHandleForReading.availableData, !data.isEmpty {
            for byte in data { line.append(byte); if byte == 0x0A { show() } }
        }
        show()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure("\(tool.lastPathComponent) failed (code \(process.terminationStatus))") }
    }

    private func read(_ tool: URL, _ arguments: [String]) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = tool
        process.arguments = arguments
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw Failure("\(tool.lastPathComponent) failed (code \(process.terminationStatus))") }
        return String(decoding: data, as: UTF8.self)
    }
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
