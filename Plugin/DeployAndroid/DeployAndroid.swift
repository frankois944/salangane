import Foundation
import PackagePlugin

/// `swift package --disable-sandbox android`: builds the Android app, installs it and opens it.
///
/// The work is still done by Gradle, which also builds the Swift: this command only spares you from knowing it.
@main
struct DeployAndroid: CommandPlugin {
    private static let usage = """
        swift package --disable-sandbox android [options] [-- Gradle options]

          Run it in the folder of an app that depends on Salangane, next to its Package.swift.

          --build-only        builds without installing
          --release           builds the app for the store. Without a key in AndroidApp, it is signed with the debug key: only to try it
          --debug             installs a version Xcode can debug, without opening it: the Run button does (see the "Android" scheme)
          --device [name]     the device, as "adb devices" names it; without a name or without this option, the first of the list
          --emulator [name]   the emulator, as Android Studio names it, started if it is not open. It stays open.
                              Without a name: the first device that is ready; if there is none, the first emulator of the list

        From Xcode, with "Pass build settings in environment", the version, the build number and the name are those of the target,
        and its configuration chooses between --debug and --release.
        """

    func performCommand(context: PluginContext, arguments: [String]) async throws {
        try Sandbox.check("android", arguments)
        // What follows "--" is for Gradle, even if one of our options has the same name.
        let own = Array(arguments.prefix { $0 != "--" })
        var others = own
        let request = try Devices.request(from: &others)
        var options = ArgumentExtractor(others)
        let wantsHelp = options.extractFlag(named: "help") > 0
        let buildOnly = options.extractFlag(named: "build-only") > 0
        let wantsDebug = options.extractFlag(named: "debug") > 0, wantsRelease = options.extractFlag(named: "release") > 0
        if wantsHelp { return print(Self.usage) }
        guard options.remainingArguments.isEmpty else { throw Failure("Unknown option: \(options.remainingArguments.joined(separator: " "))\n\n\(Self.usage)") }

        let xcode = XcodeBuild(ProcessInfo.processInfo.environment)
        if let xcode, xcode.isCleaning { return print("Nothing to clean: what is built for Android is in .build") }
        let kind = try BuildKind(debug: wantsDebug, release: wantsRelease, buildOnly: buildOnly, xcode: xcode)
        let values = try xcode?.properties() ?? []
        forgetXcode()
        guard !buildOnly || request == nil else { throw Failure("--device and --emulator install the app: they do not go with --build-only") }

        let package = context.package.directoryURL
        try Sandbox.checkApp("android", context.package.dependencies.map(\.package.displayName))
        guard let salangane = context.package.dependencies.first(where: { $0.package.displayName == "Salangane" })?.package.directoryURL else { throw Failure("This package does not depend on Salangane") }
        try updateManifest(of: package, from: salangane)
        let project = try AndroidProject(package: package, salangane: salangane, description: describe(package, scratch: package))
        if try project.prepare() { print("AndroidApp was created: it is the Android project of the app, to keep in its repository") }

        // Before building: no point in waiting several minutes to learn that there is no device.
        let devices = buildOnly ? nil : try findDevices(project.folder)
        // An emulator starts while Gradle builds.
        let choice = try devices?.choose(request ?? .device(nil), log: package.appending(path: ".build/emulator.log"))

        // Gradle and Kotlin keep their notes next to the project, unless told otherwise.
        try run(salangane.appending(path: "Plugin/Android/Gradle/gradlew"), ["-p", project.folder.path, "--project-cache-dir", package.appending(path: ".build/gradle/cache").path, "-Pkotlin.project.persistent.dir=\(package.appending(path: ".build/gradle/kotlin").path)", ":assemble\(kind.variant.capitalized)"] + (kind == .debug ? ["-Psalangane.swift=debug"] : []) + values + arguments.dropFirst(own.count + 1))

        // Gradle writes the name of the app and of its file there.
        let output = project.output.appending(path: "outputs/apk/\(kind.variant)")
        let app = try JSONDecoder().decode(Output.self, from: Data(contentsOf: output.appending(path: "output-metadata.json")))
        guard let file = app.elements.first?.outputFile else { throw Failure("Gradle did not produce an app in \(output.path)") }
        let apk = output.appending(path: file)
        guard let devices, let choice else { return print("App built: \(apk.path)") }
        try devices.wait(for: choice)
        let adb = devices.adb, target = choice.device

        // `-d`: go back to an older version, when switching branches for example.
        try run(adb, ["-s", target, "install", "-r", "-d", apk.path])
        // `am start` does not find the launch page by itself: it wants one in the DEFAULT category, which it usually is not.
        let answer = try read(adb, ["-s", target, "shell", "cmd", "package", "resolve-activity", "--brief", "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", app.applicationId])
        guard let page = answer.split(whereSeparator: \.isNewline).last, page.contains("/") else { throw Failure("\(app.applicationId) is installed, but has no launch page") }
        if kind == .debug {
            try prepareDebugger(in: package.appending(path: ".build/debugger", directoryHint: .isDirectory), build: project.output.appending(path: "debugger.json"),
                                salangane: salangane, adb: adb, device: target, app: app.applicationId, page: String(page))
            return print("\(app.applicationId) is ready to be debugged on \(target)")
        }
        // In single quotes: Android's shell reads this name, and a "$" would be a variable there.
        try run(adb, ["-s", target, "shell", "am", "start", "-n", "'\(page)'"])
        print("\(app.applicationId) is open on \(target)")
    }

    /// What is started from here (SwiftPM, Gradle, `adb`) receives the environment of this command.
    private func forgetXcode() {
        let environment = ProcessInfo.processInfo.environment, cleaned = XcodeBuild.cleaned(environment)
        for name in environment.keys where cleaned[name] == nil { unsetenv(name) }
        if let path = cleaned["PATH"] { setenv("PATH", path, 1) }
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

    /// The same SDK as Gradle: `local.properties` comes before the environment.
    private func findDevices(_ project: URL) throws -> Devices {
        let properties = (try? String(contentsOf: project.appending(path: "local.properties"), encoding: .utf8)) ?? ""
        let written = properties.split(whereSeparator: \.isNewline).first { $0.hasPrefix("sdk.dir=") }.map { String($0.dropFirst("sdk.dir=".count)) }
        let environment = ProcessInfo.processInfo.environment
        guard let sdk = written ?? environment["ANDROID_HOME"] ?? environment["ANDROID_SDK_ROOT"] else { throw Failure("Android SDK not found: set sdk.dir in \(project.path)/local.properties. What this Mac needs: swift package --disable-sandbox setup") }
        let devices = Devices(sdk: URL(filePath: sdk))
        guard FileManager.default.isExecutableFile(atPath: devices.adb.path) else { throw Failure("\(devices.adb.path) is missing. What this Mac needs: swift package --disable-sandbox setup") }
        return devices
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
