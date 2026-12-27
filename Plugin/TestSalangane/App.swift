import Foundation

/// The app of `Tests/App`: built by `android` like any other, then it tests itself on the device.
struct AndroidApp: Side {
    let root: URL, settings: Settings, device: String, coverage: Bool
    /// The Swift of this app stays apart: the builds and the example would otherwise undo it, and wait for it.
    static func cache(_ name: String, in root: URL) -> URL { root.appending(path: "Plugin/Tests/.build/swift/\(name)") }
    private var cache: URL { Self.cache("app", in: root) }
    static let id = "io.github.frankois944.salangane.tests"
    private var app: URL { root.appending(path: "Plugin/Tests/App") }
    /// Created by `android`, and not kept: this app must build with the template of today.
    private var project: URL { app.appending(path: "AndroidApp") }
    /// What the device and Gradle wrote while they were running.
    var measured: URL { app.appending(path: ".build/measured", directoryHint: .isDirectory) }
    private var measures: [String] { ["-Psalangane.coverage=true", "--init-script", root.appending(path: "Plugin/Tests/coverage.gradle").path] }

    /// Before anything runs: the builds copy this folder, and share what is measured.
    func prepare() throws {
        try? FileManager.default.removeItem(at: measured)
        try Self.addResources(to: app, from: root)
    }

    func run() throws -> (text: String, passed: Bool) {
        try? FileManager.default.removeItem(at: project)
        let built = try deploy(app, ["--build-only", "--", "-Psalangane.cache=\(cache.path)"] + (coverage ? measures : []), settings)
        guard built.status == 0 else { return (built.text.split(separator: "\n").filter { $0.contains("error:") || $0.hasPrefix("e: ") || $0.hasPrefix("> ") && !$0.hasPrefix("> Task") }.prefix(20).joined(separator: "\n"), false) }
        try adb("install", "-r", "-d", app.appending(path: ".build/gradle/build/outputs/apk/debug/AndroidApp-debug.apk").path)
        let result = try start(settings.adb, ["-s", device, "shell", "am", "instrument", "-r", "-w", "-e", "coverage", "\(coverage)", "\(Self.id)/.AppTests"])
        // One line per test, then the sum.
        let lines = result.text.split(whereSeparator: \.isNewline).compactMap { line in line.range(of: "salangane=").map { String(line[$0.upperBound...]) } }
        guard let end = lines.last, end.hasPrefix("end ") else { return ((["The app stopped before the end"] + lines.suffix(3) + [String(result.text.suffix(600))]).joined(separator: "\n"), false) }
        // Now: the builds that follow remove the app from the device, and what it counted with it.
        if coverage { try bringBack() }
        let failed = lines.filter { $0.hasPrefix("FAILED") }
        return ((failed + ["App: \(end.dropFirst(4))"]).joined(separator: "\n"), failed.isEmpty)
    }

    /// The images and the fonts of the common tests, which compare them with Apple's: the repository does not hold them twice.
    static func addResources(to app: URL, from root: URL) throws {
        let tests = root.appending(path: "Plugin/Tests/Common"), fonts = ["Regular", "Bold", "Italic"].map { "Resources/SalanganeTest-\($0).ttf" }
        for file in (["Resources/Images.xcassets", "FontSamples.swift"] + fonts).map({ tests.appending(path: $0) }) + [root.appending(path: "Example/Sources/Common/DancingScript.ttf")] {
            let copy = app.appending(path: "Sources/Common/\(file.lastPathComponent)")
            try? FileManager.default.removeItem(at: copy)
            try FileManager.default.copyItem(at: file, to: copy)
        }
    }

    /// What the device counted.
    private func bringBack() throws {
        try FileManager.default.createDirectory(at: measured, withIntermediateDirectories: true)
        for name in ["swift.profraw", "kotlin.exec"] {
            let process = Process(), file = measured.appending(path: name)
            FileManager.default.createFile(atPath: file.path, contents: nil)
            (process.executableURL, process.arguments, process.standardOutput) = (settings.adb, ["-s", device, "exec-out", "run-as", Self.id, "cat", "files/\(name)"], try FileHandle(forWritingTo: file))
            try process.run()
            process.waitUntilExit()
        }
    }

    /// The Swift that was counted: a profile, and the library that explains it.
    func collect() throws -> (profile: URL, library: URL) {
        let folders = try FileManager.default.contentsOfDirectory(atPath: cache.path).filter { $0.hasPrefix("build-swift-") && $0.hasSuffix("-coverage") }
        let library = folders.map { cache.appending(path: "\($0)/out/Products/Release-android-aarch64/libTestApp.so") }.first { FileManager.default.fileExists(atPath: $0.path) }
        guard let library else { throw Failure("The library with the coverage is missing") }
        return (measured.appending(path: "swift.profraw"), library)
    }

    /// The lines of the Kotlin and of the Gradle tasks, by file.
    func kotlin() throws -> [(name: String, covered: Int, count: Int)] {
        let result = try start(root.appending(path: "Plugin/Android/Gradle/gradlew"), ["-p", project.path, "--project-cache-dir", app.appending(path: ".build/gradle/cache").path, "-q", ":coverageReport", "-Psalangane.measured=\(measured.path)"] + measures, settings.environment)
        guard result.status == 0 else { throw Failure("The coverage of the Kotlin is not readable\n\(result.text.suffix(800))") }
        return try ["kotlin", "gradle"].flatMap { name -> [(name: String, covered: Int, count: Int)] in
            let file = measured.appending(path: "\(name).xml")
            guard FileManager.default.fileExists(atPath: file.path) else { return [] }
            // Without its first lines, which point to a description of the format that is not there.
            let document = try XMLDocument(contentsOf: file, options: [.nodeLoadExternalEntitiesNever])
            return try document.nodes(forXPath: "//sourcefile").compactMap { node in
                guard let element = node as? XMLElement, let file = element.attribute(forName: "name")?.stringValue, let lines = try element.nodes(forXPath: "counter[@type='LINE']").first as? XMLElement,
                      let covered = lines.attribute(forName: "covered")?.stringValue.flatMap(Int.init), let missed = lines.attribute(forName: "missed")?.stringValue.flatMap(Int.init) else { return nil }
                return ("\(name == "kotlin" ? "Android/Kotlin" : "Android/Gradle")/\(file)", covered, covered + missed)
            }
        }
    }

    /// Where `kotlin()` left the details, and the folder of the code each one speaks about.
    var reports: [(file: URL, sources: String)] {
        [("kotlin", "Kotlin"), ("gradle", "Gradle")].map { (measured.appending(path: "\($0).xml"), "Plugin/Android/\($1)/src/main/kotlin") }.filter { FileManager.default.fileExists(atPath: $0.0.path) }
    }

    private func adb(_ arguments: String...) throws {
        let result = try start(settings.adb, ["-s", device] + arguments)
        guard result.status == 0 else { throw Failure("adb \(arguments[0]) failed\n\(result.text.suffix(500))") }
    }
}

/// Runs `android` in a package, as a developer would.
/// Without the cache of manifests: an app whose `.build` was removed is not read again, and the folder its manifest creates for Kotlin stays missing.
/// `CI`: nobody answers the questions of `setup`.
func deploy(_ package: URL, _ arguments: [String], _ settings: Settings?, sandbox: Bool = false, command: String = "android", adding: [String: String] = [:]) throws -> (text: String, status: Int32) {
    try start(URL(filePath: "/usr/bin/env"), ["swift", "package", "--package-path", package.path] + (sandbox ? [] : ["--disable-sandbox"]) + ["--manifest-cache", "none", command] + arguments, (settings?.environment ?? ["SWIFT_ANDROID_TOOLS": "/nowhere", "SWIFTLY_TOOLCHAINS_DIR": "/nowhere", "ANDROID_HOME": "/nowhere"]).merging(["CI": "1"].merging(adding) { $1 }) { $1 }, forXcode: true)
}
