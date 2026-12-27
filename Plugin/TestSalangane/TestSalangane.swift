import Foundation
import PackagePlugin

/// `swift package --disable-sandbox test-salangane`: runs the tests of the plugin, in `Plugin/Tests`.
///
/// On an Android device, against our SwiftUI, and at the same time in an iPhone simulator, against Apple's.
/// Then the parts no test can hold in its hands: an app that tests its own page (`App.swift`), and real builds (`Build.swift`).
@main
struct TestSalangane: CommandPlugin {
    private static let usage = """
        swift package --disable-sandbox test-salangane [options]

          --android             only on Android: the engine, the app that tests itself and the builds
          --engine              only the engine on Android, without the app nor the builds: the quickest
          --app                 only the app that tests itself, on Android
          --build               only the builds: what the android command writes, builds and says
          --apple               only on Apple's side
          --pictures            only the screens of the example, compared between an iPhone and Android
          --record              keeps the pictures of today as the reference for Android
          --coverage            also says how many lines of our Swift, Kotlin and Gradle code the Android tests go through
          --device <name>       the Android device, as "adb devices" names it; otherwise the emulator of the tests, started if needed
          --simulator <name>    the iPhone simulator; otherwise an open one, or the last of the list
        """

    func performCommand(context: PluginContext, arguments: [String]) async throws {
        try Sandbox.check("test-salangane", arguments)
        var options = ArgumentExtractor(arguments)
        let wantsHelp = options.extractFlag(named: "help") > 0
        let onlyAndroid = options.extractFlag(named: "android") > 0, onlyApple = options.extractFlag(named: "apple") > 0
        let onlyEngine = options.extractFlag(named: "engine") > 0, onlyBuild = options.extractFlag(named: "build") > 0, onlyApp = options.extractFlag(named: "app") > 0
        let onlyPictures = options.extractFlag(named: "pictures") > 0, records = options.extractFlag(named: "record") > 0
        let coverage = options.extractFlag(named: "coverage") > 0
        let device = options.extractOption(named: "device").last, simulator = options.extractOption(named: "simulator").last
        if wantsHelp { return print(Self.usage) }
        guard options.remainingArguments.isEmpty else { throw Failure("Unknown option: \(options.remainingArguments.joined(separator: " "))\n\n\(Self.usage)") }
        guard [onlyAndroid, onlyApple, onlyEngine, onlyBuild, onlyPictures, onlyApp].count(where: { $0 }) <= 1, !((onlyApple || onlyBuild || onlyPictures || onlyApp) && coverage), !(records && (onlyAndroid || onlyApple || onlyEngine || onlyBuild || onlyApp)) else { throw Failure("These options do not go together\n\n\(Self.usage)") }

        let root = context.package.directoryURL, tests = root.appending(path: "Plugin/Tests")
        let began = Date.now
        defer { try? Times.write(to: tests.appending(path: ".build/times.txt"), since: began) }
        // Before building: no point in waiting to learn that there is no device.
        let android = onlyApple ? nil : try Android(tests: tests, settings: Settings(root), device: device, anyDevice: onlyEngine, coverage: coverage)
        // Two runs on the same device would spoil each other. Given back when this command ends, even stopped.
        let turn = try android.map { try Turn(device: $0.device) }
        defer { turn?.end() }
        let deviceUse = DispatchGroup()
        let app = android.map { AndroidApp(root: root, settings: $0.settings, device: $0.device, coverage: coverage) }
        let build = app.map { BuildScenarios(root: root, settings: $0.settings, device: $0.device, measured: coverage ? $0.measured : nil) { deviceUse.wait() } }, tool = ToolTests(root: root)
        let apple = onlyAndroid || onlyEngine || onlyBuild || onlyApp ? nil : try Apple(tests: tests, simulator: simulator)

        let pictures = apple.flatMap { apple in app.map { Pictures(root: root, settings: $0.settings, device: $0.device, simulator: apple.simulator, records: records) } }

        async let first = report("Android", onlyBuild || onlyPictures || onlyApp ? nil : android)
        async let second = report("Apple", onlyPictures ? nil : apple)
        // Only on the Mac, in a package of its own: nothing to share.
        async let fourth = report("android", onlyApple || onlyEngine || onlyPictures || onlyApp ? nil : tool)
        let testsApp = !(onlyApple || onlyEngine || onlyBuild || onlyPictures), testsBuilds = !(onlyApple || onlyEngine || onlyPictures || onlyApp)
        if testsApp { try app?.prepare() }
        // Two Gradles started together would both write the plugin, which every app shares.
        if testsApp, testsBuilds, let settings = android?.settings { try warm(root, settings) }
        // The app, then the pictures: they use the same device. The builds only need it at the end, and have their own folders.
        deviceUse.enter()
        async let third = report("App", testsApp ? app : nil)
        async let sixth = report("Builds", testsBuilds ? build : nil)
        let tested = await third, drawn = await report("Pictures", pictures)
        deviceUse.leave()
        let passed = await [first, second, tested, drawn, fourth, sixth]
        if coverage, !passed.contains(false), let android { print(try android.measure(sources: root.appending(path: "Plugin/Sources").path, root: root, app: onlyEngine ? nil : app, tool: tool)) }
        guard !passed.contains(false) else { throw Failure("Some tests failed") }
    }

    private func report(_ side: String, _ tests: (any Side)?) async -> Bool {
        guard let tests else { return true }
        let start = Date.now
        // On a thread of its own: it waits for other programs.
        let (text, passed): (String, Bool) = await withCheckedContinuation { continuation in
            Thread.detachNewThread { do { continuation.resume(returning: try tests.run()) } catch { continuation.resume(returning: ("\(error)", false)) } }
        }
        print("\(side): \(passed ? "passed" : "FAILED"), in \(Int(Date.now.timeIntervalSince(start))) seconds\n\(text)\n")
        // Now, and not when everything is over.
        fflush(stdout)
        return passed
    }
}

protocol Side: Sendable { func run() throws -> (text: String, passed: Bool) }

/// Salangane's Gradle plugin, built once and for all.
private func warm(_ root: URL, _ settings: Settings) throws {
    let gradle = root.appending(path: "Plugin/Android/Gradle")
    let result = try start(gradle.appending(path: "gradlew"), ["-p", gradle.path, "-q", "-Dorg.gradle.jvmargs=-Xmx3g", "jar"], settings.environment)
    guard result.status == 0 else { throw Failure("The Gradle plugin does not build\n\(result.text.suffix(2000))") }
}

/// The right to use a device: a second run, from another copy of the repository for example, waits for its turn.
final class Turn {
    private let file: Int32

    init(device: String) throws {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Library/Caches/Salangane")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // The programs it starts must not keep it.
        file = open(folder.appending(path: "tests-\(device.replacing("/", with: "-")).lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o644)
        guard file >= 0 else { throw Failure("The turn for \(device) cannot be taken: \(String(cString: strerror(errno)))") }
        if flock(file, LOCK_EX | LOCK_NB) == 0 { return }
        print("Other tests are using \(device): waiting for them to finish")
        fflush(stdout)
        while flock(file, LOCK_EX) != 0 { guard errno == EINTR else { throw Failure("The turn for \(device) cannot be taken: \(String(cString: strerror(errno)))") } }
    }

    func end() { close(file) }
}

/// Where the tools of this Mac are: the same settings as `android`, at the root or in the example.
struct Settings: Sendable {
    let swift: URL, swiftSDK: URL, ndk: URL, adb: URL, needs: Dependencies
    private let chosen: [URL]

    /// What `android` looks for in an app without a `local.properties`.
    var environment: [String: String] { ["SWIFT_ANDROID_TOOLS": chosen.map(\.path).joined(separator: ":"), "ANDROID_HOME": adb.deletingLastPathComponent().deletingLastPathComponent().path] }

    init(_ root: URL) throws {
        let files = ["local.properties", "Example/AndroidApp/local.properties"].compactMap { try? String(contentsOf: root.appending(path: $0), encoding: .utf8) }
        let lines = files.flatMap { $0.split(whereSeparator: \.isNewline) }, environment = ProcessInfo.processInfo.environment
        func written(_ name: String) -> String? { lines.first { $0.hasPrefix(name + "=") }.map { String($0.dropFirst(name.count + 1)) } }
        guard let sdk = written("sdk.dir") ?? environment["ANDROID_HOME"] ?? environment["ANDROID_SDK_ROOT"] else { throw Failure("Android SDK not found: set sdk.dir in Example/AndroidApp/local.properties") }
        needs = try Dependencies(salangane: root)
        adb = URL(filePath: sdk).appending(path: "platform-tools/adb")
        guard Places.exists(adb) else { throw Failure("\(adb.path) is missing") }
        let places = Places(needs, chosen: [written("swift.tools")].compactMap { $0 }, sdk: URL(filePath: sdk), environment: environment, home: FileManager.default.homeDirectoryForCurrentUser)
        guard let swift = places.swift, let swiftSDK = places.swiftSDK, let ndk = places.ndk else { throw Failure("The Swift tools are missing. In Example: swift package --disable-sandbox setup") }
        (self.swift, self.swiftSDK, self.ndk, chosen) = (swift, swiftSDK, ndk, places.chosen)
    }
}

/// Builds the tests as programs, and runs them in Android's shell: no app is needed.
struct Android: Side {
    let tests: URL, settings: Settings, device: String, coverage: Bool
    private static let folder = "/data/local/tmp/salangane-tests", suites = ["CommonTests", "EngineTests"]
    private var swift: URL { settings.swift.appending(path: "usr/bin") }
    private var ndk: URL { settings.ndk }
    /// Separate: the numbers written for the coverage are not in an ordinary build.
    private var scratch: URL { tests.appending(path: coverage ? ".build/coverage" : ".build/android") }
    private var products: URL { scratch.appending(path: "out/Products/Debug-android-aarch64") }
    private var profiles: URL { scratch.appending(path: "profiles") }

    init(tests: URL, settings: Settings, device wanted: String?, anyDevice: Bool, coverage: Bool) throws {
        (self.tests, self.settings, self.coverage) = (tests, settings, coverage)
        let devices = Devices(sdk: settings.adb.deletingLastPathComponent().deletingLastPathComponent())
        let choice = try TestDevice.choose(wanted, among: devices, any: anyDevice, log: tests.appending(path: ".build/emulator.log"))
        try devices.wait(for: choice)
        device = choice.device
        // Seen once it runs: the name of an emulator says nothing of its screen.
        if !anyDevice, let gap = try TestDevice.gap(device, settings.adb) { throw Failure("\(device) is not the device of the tests: \(gap). \(TestDevice.advice)") }
    }

    func run() throws -> (text: String, passed: Bool) {
        let environment = ["SALANGANE_TESTS": "android", "ANDROID_NDK_HOME": ndk.path, "ANDROID_NDK_ROOT": ndk.path], package = ["--package-path", tests.path, "--scratch-path", scratch.path]
        let resolved = try start(swift.appending(path: "swift"), ["package"] + package + ["resolve"], environment)
        guard resolved.status == 0 else { return (resolved.text, false) }
        // SwiftPM links swift-syntax, which our macros need, but does not know that it also holds Swift modules.
        let state = try JSONDecoder().decode(State.self, from: Data(contentsOf: scratch.appending(path: "workspace-state.json")))
        guard let syntax = state.object.artifacts.first(where: { $0.targetName == "SwiftSyntaxMac" })?.path else { throw Failure("SwiftPM did not download SwiftSyntaxMac") }
        let built = try LostNDK.retry { try start(swift.appending(path: "swift"), ["build", "--build-tests"] + package + ["--swift-sdks-path", settings.swiftSDK.deletingLastPathComponent().path, "--swift-sdk", "swift-\(settings.needs.swiftSDK.version)-RELEASE_android",
            "--triple", "aarch64-unknown-linux-android24", "-Xswiftc", "-enforce-exclusivity=unchecked", "-Xswiftc", "-I\(syntax)/include"] + (coverage ? ["--enable-code-coverage"] : []), environment) }
        guard built.status == 0 else { return (built.text.split(separator: "\n").filter { $0.contains("error:") }.joined(separator: "\n"), false) }

        // `Testing` only exists as a shared library: they all go to the device, once.
        let libraries = settings.swiftSDK.appending(path: "swift-android/swift-resources/usr/lib/swift-aarch64/android")
        let common = ndk.appending(path: "toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/lib/aarch64-linux-android/libc++_shared.so")
        let files = try [libraries, products].flatMap { try FileManager.default.contentsOfDirectory(at: $0, includingPropertiesForKeys: nil) }.filter { $0.pathExtension == "so" || $0.lastPathComponent.hasSuffix("-test-runner") }
        // Without `rm`, the results of the last time would be counted too.
        try adb("shell", "mkdir -p \(Self.folder) && rm -f \(Self.folder)/*.profraw")
        try adb(["push", "--sync"] + (files + [common, tests.appending(path: "Common/Resources/Localizable.xcstrings")]).map(\.path) + [Self.folder + "/"])

        var text: [String] = [], passed = true
        for suite in Self.suites {
            let result = try start(settings.adb, ["-s", device, "shell", "cd \(Self.folder) && LLVM_PROFILE_FILE=\(suite).profraw LD_LIBRARY_PATH=. ./\(suite)-test-runner --testing-library swift-testing"])
            let lines = result.text.split(separator: "\n").map(String.init), summary = lines.filter { $0.contains("Test run with") }
            text += lines.filter { $0.contains("recorded an issue") } + summary
            // A program that stops halfway says nothing of it: its last lines are the only trace.
            if summary.isEmpty { text += ["\(suite) stopped before the end (code \(result.status))"] + lines.suffix(5) }
            if result.status != 0 || summary.isEmpty { passed = false }
        }
        return (text.joined(separator: "\n"), passed)
    }

    /// The part of each file the tests went through, by lines.
    func measure(sources: String, root: URL, app: AndroidApp?, tool: ToolTests) throws -> String {
        try? FileManager.default.removeItem(at: profiles)
        try FileManager.default.createDirectory(at: profiles, withIntermediateDirectories: true)
        for suite in Self.suites { try adb("pull", "\(Self.folder)/\(suite).profraw", profiles.path) }
        // The app goes through the bridge, which the engine's tests replace.
        let whole = try app?.collect()
        let merged = profiles.appending(path: "all.profdata").path
        let merging = try start(swift.appending(path: "llvm-profdata"), ["merge", "-sparse"] + Self.suites.map { profiles.appending(path: "\($0).profraw").path } + (whole.map { [$0.profile.path] } ?? []) + ["-o", merged])
        guard merging.status == 0 else { throw Failure(merging.text) }
        let programs = try FileManager.default.contentsOfDirectory(at: products, includingPropertiesForKeys: nil).filter { $0.pathExtension == "so" && $0.lastPathComponent.contains("Tests") }.map(\.path) + (whole.map { [$0.library.path] } ?? [])
        guard let first = programs.first else { throw Failure("No test program in \(products.path)") }
        let result = try start(swift.appending(path: "llvm-cov"), ["export", "-summary-only", "-instr-profile", merged, first] + programs.dropFirst().flatMap { ["-object", $0] })
        guard result.status == 0, let start = result.text.firstIndex(of: "{") else { throw Failure(result.text) }
        let files = try JSONDecoder().decode(Coverage.self, from: Data(result.text[start...].utf8)).data.flatMap(\.files).filter { $0.filename.hasPrefix(sources + "/") }.sorted { $0.filename < $1.filename }
        func line(_ name: String, _ covered: Int, _ count: Int) -> String {
            let percent = count == 0 ? 100 : 100 * Double(covered) / Double(count)
            return String(format: "%6.1f %%  %5d / %5d  ", percent, covered, count) + name
        }
        func table(_ title: String, _ rows: [(name: String, covered: Int, count: Int)]) -> [String] {
            [title] + rows.map { line($0.name, $0.covered, $0.count) } + [line("total", rows.reduce(0) { $0 + $1.covered }, rows.reduce(0) { $0 + $1.count }), ""]
        }
        var text = table("Lines covered on Android, in Swift", files.map { (String($0.filename.dropFirst(sources.count + 1)), $0.summary.lines.covered, $0.summary.lines.count) })
        let list = profiles.deletingLastPathComponent().appending(path: "uncovered.txt"), missed = try uncovered(merged, programs, sources)
        try (missed.joined(separator: "\n") + "\n").write(to: list, atomically: true, encoding: .utf8)
        text += ["\(missed.count) lines of Swift are left, written in \(list.path)", ""]
        if let app { text += table("In Kotlin", try app.kotlin()) + table("In the android and setup commands", try tool.measure())
            // Only with everything: a part would show a lower coverage than the real one.
            var report = SonarReport(root: root)
            let copies = ["/SalanganeOverrides/Foundation.swift": "Plugin/Android/Overrides/Foundation.swift"]
            report.add(lcov: try lcov(swift.appending(path: "llvm-cov"), merged, programs), copies: copies)
            report.add(lcov: try tool.lines())
            for (name, sources) in app.reports { try report.add(jacoco: name, sources: sources) }
            let file = profiles.deletingLastPathComponent().appending(path: "sonar.xml")
            try report.text.write(to: file, atomically: true, encoding: .utf8)
            text += ["For sonar-scanner: \(file.path)", ""]
        }
        return text.joined(separator: "\n")
    }

    /// Each line no test went through: "SwiftUI/Boxes.swift:12: its code".
    private func uncovered(_ profile: String, _ programs: [String], _ sources: String) throws -> [String] {
        let shown = try start(swift.appending(path: "llvm-cov"), ["show", "-instr-profile", profile, programs[0]] + programs.dropFirst().flatMap { ["-object", $0] } + ["-show-expansions=false", "-show-instantiations=false", sources])
        guard shown.status == 0 else { throw Failure(shown.text) }
        var file = "", lines: [String] = []
        for line in shown.text.split(separator: "\n") {
            if line.hasPrefix(sources), line.hasSuffix(":") { file = String(line.dropFirst(sources.count + 1).dropLast()); continue }
            // "   12|      0|    its code"
            let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            if parts.count == 3, Int(parts[0]) != nil, parts[1] == "0" { lines.append("\(file):\(parts[0]): \(parts[2])") }
        }
        return lines
    }

    private func adb(_ arguments: String...) throws { try adb(arguments) }
    private func adb(_ arguments: [String]) throws {
        let result = try start(settings.adb, ["-s", device] + arguments)
        guard result.status == 0 else { throw Failure("adb \(arguments[0]) failed\n\(result.text.suffix(500))") }
    }

    private struct State: Decodable { struct Object: Decodable { let artifacts: [Artifact] }; struct Artifact: Decodable { let targetName: String, path: String }; let object: Object }
}

/// Each line and how many times it ran, in the lcov format.
func lcov(_ tool: URL, _ profile: String, _ programs: [String], forXcode: Bool = false) throws -> String {
    let result = try start(tool, ["export", "-format=lcov", "-instr-profile", profile, programs[0]] + programs.dropFirst().flatMap { ["-object", $0] }, forXcode: forXcode, errors: false)
    guard result.status == 0 else { throw Failure("llvm-cov cannot read \(profile)") }
    return result.text
}

/// What `llvm-cov` answers.
struct Coverage: Decodable {
    struct Part: Decodable { let files: [File] }
    struct File: Decodable { let filename: String, summary: Summary }
    struct Summary: Decodable { let lines: Count }
    struct Count: Decodable { let count: Int, covered: Int }
    let data: [Part]
}

/// The same `Common` tests, against the real SwiftUI.
struct Apple: Side {
    let tests: URL, simulator: String

    init(tests: URL, simulator wanted: String?) throws {
        self.tests = tests
        let list = try start(URL(filePath: "/usr/bin/xcrun"), ["simctl", "list", "devices", "available", "--json"], forXcode: true, errors: false)
        let phones = try JSONDecoder().decode(List.self, from: Data(list.text.utf8)).devices.filter { $0.key.contains(".iOS-") }.sorted { $0.key.compare($1.key, options: .numeric) == .orderedAscending }.flatMap(\.value)
            .filter { wanted == nil ? $0.name.hasPrefix("iPhone") : $0.name == wanted }
        guard let phone = phones.last(where: { $0.state == "Booted" }) ?? phones.last else { throw Failure(wanted.map { "No simulator named \($0)" } ?? "No iPhone simulator: add one in Xcode, or choose another with --simulator") }
        simulator = phone.udid
    }

    func run() throws -> (text: String, passed: Bool) {
        let result = try start(URL(filePath: "/usr/bin/xcodebuild"), ["test", "-scheme", "SalanganeTests-Package", "-destination", "platform=iOS Simulator,id=\(simulator)", "-derivedDataPath", ".build/apple"], in: tests, forXcode: true)
        let lines = result.text.split(separator: "\n").map(String.init)
        // With each failure, the words of the test: "↳ …". What Swift adds about each part of the condition has an arrow.
        var text = lines.filter { $0.hasPrefix("↳") && !$0.contains("→") && !$0.contains("Library Version") && !$0.contains("Target Platform") || ($0.contains("recorded an issue") || $0.contains(" error: ") || $0.contains("Test run with")) && !$0.hasPrefix(" ") }
        if text.isEmpty { text = Array(lines.suffix(8)) }
        return (text.joined(separator: "\n"), result.status == 0)
    }

    private struct List: Decodable { struct Device: Decodable { let name: String, udid: String, state: String }; let devices: [String: [Device]] }
}

/// What the program wrote, without colors.
@discardableResult
func start(_ tool: URL, _ arguments: [String], _ added: [String: String] = [:], in folder: URL? = nil, forXcode: Bool = false, errors: Bool = true) throws -> (text: String, status: Int32) {
    let process = Process(), pipe = Pipe()
    (process.executableURL, process.arguments, process.standardOutput) = (tool, arguments, pipe)
    if errors { process.standardError = pipe }
    if let folder { process.currentDirectoryURL = folder }
    var environment = ProcessInfo.processInfo.environment.merging(added) { $1 }
    // SwiftPM from swift.org points it at itself: Xcode's tools would no longer be found.
    if forXcode { environment["DEVELOPER_DIR"] = nil; environment["SDKROOT"] = nil }
    process.environment = environment
    let began = Date.now
    try process.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    Times.add(began, tool, arguments)
    return (String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\u{1B}\\[[0-9;]*m", with: "", options: .regularExpression), process.terminationStatus)
}

struct Failure: Error, CustomStringConvertible {
    let description: String
    init(_ description: String) { self.description = description }
}
