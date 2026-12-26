import Foundation

/// What `deploy-android` builds, and what it says when it cannot: real builds, in a copy of `Tests/App` that is changed between two of them.
struct BuildScenarios {
    let root: URL, settings: Settings, device: String
    /// Gradle's own code is only followed when the coverage is asked for: each build then needs a Gradle of its own.
    let measured: URL?
    private var copy: URL { root.appending(path: "Plugin/Tests/.build/scenarios", directoryHint: .isDirectory) }
    private var generated: URL { copy.appending(path: ".build/Generated/KotlinImporter") }
    private var manifest: URL { copy.appending(path: "Package.swift") }

    func run() throws -> (text: String, passed: Bool) {
        var failures: [String] = [], count = 0
        func check(_ name: String, _ isRight: Bool, _ detail: @autoclosure () -> String = "") { count += 1; if !isRight { failures.append("FAILED \(name)\(detail().isEmpty ? "" : ": \(Self.useful(detail()))")") } }
        try prepare()

        // What is asked for in the wrong way is said before building anything.
        for (arguments, answer) in [(["--help"], "--build-only"), (["--nothing"], "Unknown option: --nothing"), (["--build-only", "--debug"], "--debug needs a device"), (["--device", "nobody"], "nobody is not ready")] {
            let result = try deploy(copy, arguments, settings)
            check(arguments.joined(separator: " "), result.text.contains(answer) && (result.status == 0) == (arguments == ["--help"]) && !result.text.contains("> Task"), result.text)
        }
        let locked = try deploy(copy, ["--build-only"], settings, sandbox: true)
        check("inside the sandbox", locked.status != 0 && locked.text.contains("swift package --disable-sandbox deploy-android"), locked.text)
        let lost = try deploy(copy, [], nil)
        check("without the Android SDK", lost.status != 0 && lost.text.contains("/nowhere/platform-tools/adb is missing"), lost.text)

        // A first build, and what is inside the app.
        let first = try build()
        check("first build", first.status == 0 && first.text.contains("App built: "), first.text)
        guard first.status == 0 else { return (failures.joined(separator: "\n"), false) }
        let content = try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk.path]).text.split(separator: "\n").map(String.init)
        check("libraries of the app", Set(content.filter { $0.hasPrefix("lib/") }) == ["lib/arm64-v8a/libTestApp.so", "lib/arm64-v8a/libc++_shared.so"], "\(content.filter { $0.hasPrefix("lib/") })")
        check("files of the app", Set(content.filter { $0.hasPrefix("assets/app/") }) == ["assets/app/Localizable.xcstrings", "assets/app/data.txt"], "\(content.filter { $0.hasPrefix("assets/") })")
        check("no source in the app", !content.contains { $0.hasSuffix(".swift") || $0.hasSuffix(".kt") })
        let journal = (try? String(contentsOf: copy.appending(path: ".build/Generated/KotlinImporter.txt"), encoding: .utf8)) ?? ""
        check("what is imported from Kotlin", try exists("Shapes.swift") && exists("Shapes+Listener.swift") && exists("Reports.swift") && !exists("MainActivity.swift") && !exists("Placeholder.swift") && journal.contains("Shapes$Side"))

        // Nothing changed, then one thing at a time.
        let second = try build()
        check("nothing changed", isUpToDate("buildSwift", second) && isUpToDate("importKotlin", second) && isUpToDate("copyResources", second), tasks(second))
        try write("Sources/Common/Added.swift", "func added() -> Int { 1 }\n")
        try write("Sources/Common/more.txt", "more")
        try replace("Package.swift", "\"Common/data.txt\"]", "\"Common/data.txt\", \"Common/more.txt\"]")
        let third = try build()
        check("Swift changed", third.status == 0 && !isUpToDate("buildSwift", third) && isUpToDate("importKotlin", third), third.status == 0 ? tasks(third) : third.text)
        check("a file added", try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk.path]).text.contains("assets/app/more.txt"))
        try write("Sources/Android/Kotlin/Added.kt", """
            package io.github.frankois944.salangane.tests
            class Added { fun value() = 7 }
            /** Its functions already are in what it inherits from: Swift would refuse them twice. */
            open class Parent<T : Any> { open fun take(value: T?): String = "parent" }
            class Child : Parent<Shapes>() { override fun take(value: Shapes?): String = "child"; fun Shapes(): Int = 1 }
            /** This one crashes swift-java 0.7.0: it must leave alone. */
            class Order : java.util.Comparator<String> { override fun compare(a: String, b: String) = a.compareTo(b) }
            """)
        try write("Sources/Android/AddedInKotlin.swift", "import KotlinImporter\nfunc addedInKotlin() -> Int32 { Added().value() }\nfunc child() -> String { Child().take(nil) }\n")
        let fourth = try build()
        check("Kotlin changed", try fourth.status == 0 && !isUpToDate("importKotlin", fourth) && exists("Added.swift") && exists("Child.swift"), fourth.text)

        // A mistake is shown where it is, in a form Xcode can open.
        try write("Sources/Common/Added.swift", "func added() -> Int { \"a\" }\n")
        let broken = try build()
        check("mistake in Swift", broken.status != 0 && broken.text.contains(copy.appending(path: "Sources/Common/Added.swift").path + ":1:23: error:") && !broken.text.contains("\u{1B}["), broken.text)
        try write("Sources/Common/Added.swift", "func added() -> Int { 1 }\n")
        try write("Sources/Android/Kotlin/Added.kt", "package io.github.frankois944.salangane.tests\nclass Added { fun value() = nothing }\n")
        let wrong = try build()
        check("mistake in Kotlin", wrong.status != 0 && wrong.text.contains("Added.kt:2:29"), wrong.text)
        try FileManager.default.removeItem(at: copy.appending(path: "Sources/Android/AddedInKotlin.swift"))
        try FileManager.default.removeItem(at: copy.appending(path: "Sources/Android/Kotlin/Added.kt"))
        // A library, by its name only. This one is small, and its `Task` is what Google's others answer with.
        try replace("Package.swift", ".kotlin(\"KotlinImporter\"),", ".kotlin(\"KotlinImporter\"), .kotlin(\"Waiting\", \"com.google.android.gms:play-services-tasks:18.4.1\"),")
        try replace("Package.swift", "dependencies: [\"KotlinImporter\",", "dependencies: [\"KotlinImporter\", \"Waiting\",")
        try write("Sources/Android/UsesLibrary.swift", "import SalanganeKotlin\nimport Waiting\nfunc wait(for task: JavaTask<JavaObject>) async throws -> JavaObject? { try await task.awaitResult() }\n")
        let library = try build(), imported = copy.appending(path: ".build/Generated/Waiting")
        check("a library", library.status == 0 && FileManager.default.fileExists(atPath: imported.appending(path: "AwaitResult.swift").path), library.text)
        let tools = try deploy(copy, ["--build-only"], nil)
        check("without the Swift tools", tools.status != 0 && tools.text.contains("SWIFT_ANDROID_TOOLS"), tools.text)

        // A new version of Salangane brings new extensions.
        let current = try String(contentsOf: manifest, encoding: .utf8)
        try replace("Package.swift", "// salangane:end", "extension String { static let extra = \"TestApp\" }\n// salangane:end")
        let updated = try deploy(copy, ["--device", "nobody"], settings)
        check("extensions put back", try updated.text.contains("its content was replaced") && String(contentsOf: manifest, encoding: .utf8) == current, updated.text)
        try replace("Package.swift", "// salangane:end", "extension String { static let extra = \"TestApp\" }\n// salangane:end")
        try replace("Package.swift", "name: \"SalanganeTestApp\"", "name: .extra")
        let before = try String(contentsOf: manifest, encoding: .utf8), refused = try deploy(copy, ["--device", "nobody"], settings)
        check("extensions that no longer fit", try refused.text.contains("cp .build/migration/Package.swift Package.swift") && String(contentsOf: manifest, encoding: .utf8) == before, refused.text)
        try current.write(to: manifest, atomically: true, encoding: .utf8)

        // On the device: installed and open, then ready for Xcode.
        let open = try deploy(copy, ["--device", device] + gradle, settings)
        check("installed and open", open.status == 0 && open.text.contains("\(AndroidApp.id) is open on \(device)"), open.text)
        var isRunning = false
        for _ in 0..<20 where !isRunning { isRunning = try !start(settings.adb, ["-s", device, "shell", "pidof", AndroidApp.id]).text.isEmpty; if !isRunning { Thread.sleep(forTimeInterval: 0.25) } }
        check("the app runs", isRunning)
        let debug = try deploy(copy, ["--debug", "--device", device] + gradle, settings)
        let folder = copy.appending(path: ".build/debugger"), said = (try? JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "debugger.json")))) as? [String: String] ?? [:]
        check("ready to be debugged", debug.status == 0 && said["app"] == AndroidApp.id && said["device"] == device && said["page"]?.hasSuffix(".MainActivity") == true && said["server"].map(FileManager.default.fileExists) == true, "\(said) \(debug.text)")
        check("LLDB's file", ((try? String(contentsOf: folder.appending(path: "lldbinit"), encoding: .utf8)) ?? "").contains("salangane_lldb.py"))
        return ((failures + ["Build: \(count - failures.count) passed, \(failures.count) failed"]).joined(separator: "\n"), failures.isEmpty)
    }

    /// The errors of a build, or the end of what was said.
    private static func useful(_ text: String) -> String {
        let errors = text.split(separator: "\n").filter { $0.contains("error:") || $0.hasPrefix("e: ") }
        return errors.isEmpty ? String(text.suffix(700)) : errors.prefix(8).joined(separator: "\n")
    }

    private var apk: URL { copy.appending(path: ".build/gradle/app/build/outputs/apk/debug/app-debug.apk") }
    private var gradle: [String] {
        guard let measured, let agent = Self.agent else { return ["--", "--console=plain"] }
        // The code Gradle runs is not exactly the one that was compiled: JaCoCo keeps what it saw.
        return ["--", "--console=plain", "--no-daemon", "-Dorg.gradle.jvmargs=-Xmx3g -javaagent:\(agent)=destfile=\(measured.path)/gradle.exec,append=true,includes=io.github.frankois944.salangane.gradle.*,classdumpdir=\(measured.path)/classes"]
    }
    /// Already there: the coverage of the app needed it.
    private static var agent: String? {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".gradle/caches/modules-2/files-2.1/org.jacoco/org.jacoco.agent/0.8.15")
        return (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL])?.first { $0.lastPathComponent.hasSuffix("-runtime.jar") }?.path
    }

    private func build() throws -> (text: String, status: Int32) { try deploy(copy, ["--build-only"] + gradle, settings) }
    private func tasks(_ result: (text: String, status: Int32)) -> String { result.text.split(separator: "\n").filter { $0.contains(":buildSwift") || $0.contains(":importKotlin") || $0.contains(":copyResources") }.joined(separator: ", ") }
    private func isUpToDate(_ task: String, _ result: (text: String, status: Int32)) -> Bool { result.text.contains("> Task :app:\(task) UP-TO-DATE") }
    private func exists(_ name: String) throws -> Bool { FileManager.default.fileExists(atPath: generated.appending(path: name).path) }
    private func write(_ path: String, _ text: String) throws { try text.write(to: copy.appending(path: path), atomically: true, encoding: .utf8) }
    private func replace(_ path: String, _ old: String, _ new: String) throws {
        let text = try String(contentsOf: copy.appending(path: path), encoding: .utf8)
        guard text.contains(old) else { throw Failure("\(path) no longer contains \(old)") }
        try write(path, text.replacingOccurrences(of: old, with: new))
    }

    /// The same app, somewhere it can be changed. What was built last time goes away: the first build must be a real one.
    private func prepare() throws {
        let app = root.appending(path: "Plugin/Tests/App")
        try? FileManager.default.removeItem(at: copy)
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        for name in ["Package.swift", "Sources"] { try FileManager.default.copyItem(at: app.appending(path: name), to: copy.appending(path: name)) }
        try replace("Package.swift", "path: \"../../..\"", "path: \"../../../..\"")
    }
}

/// The files `deploy-android` writes, checked on the Mac.
struct ToolTests {
    let root: URL
    func run() throws -> (text: String, passed: Bool) {
        let package = root.appending(path: "Plugin/Tests/Tool")
        let result = try start(URL(filePath: "/usr/bin/env"), ["swift", "test", "--package-path", package.path, "--enable-code-coverage"], forXcode: true)
        let lines = result.text.split(separator: "\n").map(String.init).filter { $0.contains("recorded an issue") || $0.contains("error:") || $0.contains("Test run with") }
        return (lines.joined(separator: "\n"), result.status == 0)
    }
    func measure() throws -> [(name: String, covered: Int, count: Int)] {
        let files = try JSONDecoder().decode(Coverage.self, from: Data(contentsOf: summary())).data.flatMap(\.files)
        return files.filter { $0.filename.contains("AndroidProject.swift") || $0.filename.contains("ManifestBlock.swift") }.map { ("DeployAndroid/" + URL(filePath: $0.filename).lastPathComponent, $0.summary.lines.covered, $0.summary.lines.count) }
    }
    func lines() throws -> String {
        let folder = try summary().deletingLastPathComponent(), program = folder.deletingLastPathComponent().appending(path: "ToolTests.xctest/Contents/MacOS/ToolTests")
        let tool = try start(URL(filePath: "/usr/bin/xcrun"), ["-f", "llvm-cov"], forXcode: true, errors: false).text.trimmingCharacters(in: .whitespacesAndNewlines)
        return try lcov(URL(filePath: tool), folder.appending(path: "default.profdata").path, [program.path], forXcode: true)
    }
    private func summary() throws -> URL {
        let package = root.appending(path: "Plugin/Tests/Tool")
        return URL(filePath: try start(URL(filePath: "/usr/bin/env"), ["swift", "test", "--package-path", package.path, "--show-codecov-path"], forXcode: true, errors: false).text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
