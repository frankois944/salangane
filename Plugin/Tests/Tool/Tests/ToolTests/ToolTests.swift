import Foundation
import Testing
@testable import Tool

/// A package in a folder of its own, deleted at the end.
private final class Trial {
    let folder = FileManager.default.temporaryDirectory.appending(path: "salangane-tool-\(UUID().uuidString)", directoryHint: .isDirectory)
    init() throws { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: folder) }

    func put(_ path: String, _ text: String = "") throws {
        let file = folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
    func read(_ path: String) throws -> String { try String(contentsOf: folder.appending(path: ".build/gradle").appending(path: path), encoding: .utf8) }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: ".build/gradle").appending(path: path).path) }

    /// What `swift package dump-package` answers, reduced to what is read.
    func project(kind: String = "dynamic", path: String? = nil, _ defines: [String]) throws -> AndroidProject {
        let settings = defines.map { ["kind": ["define": ["_0": $0]]] } + [["kind": [:]]]
        var target: [String: Any] = ["name": "App", "settings": settings]
        target["path"] = path
        let manifest: [String: Any] = ["products": [["name": "Tool", "targets": ["Other"], "type": ["executable": NSNull()]], ["name": "Lib", "targets": ["App"], "type": ["library": [kind]]]],
                                       "targets": [["name": "Other", "settings": []], target]]
        return try AndroidProject(package: folder, salangane: URL(filePath: "/a \"$b\""), description: String(decoding: JSONSerialization.data(withJSONObject: manifest), as: UTF8.self))
    }
}

private func message(_ body: () throws -> Void) -> String { do { try body(); return "" } catch { return "\(error)" } }

@Suite struct ProjectTests {
    @Test func whatIsMissingIsSaid() throws {
        let trial = try Trial()
        #expect(message { _ = try trial.project(kind: "static", ["ANDROID_ID=a.b"]) }.contains("no library of type .dynamic"))
        #expect(message { _ = try trial.project([]) }.contains("androidSettings: .init("))
        for id in ["app", "a..b", "1a.b", "a.1b", "a.b-c", "a.é", "a.b.", ""] { #expect(message { _ = try trial.project(["ANDROID_ID=\(id)"]) }.contains("not an Android identifier"), "\(id)") }
        for id in ["a.b", "com.example.my_app2"] { #expect(message { _ = try trial.project(["ANDROID_ID=\(id)"]) } == "", "\(id)") }
    }

    @Test func theFormerFolderOfTheKotlinIsRefused() throws {
        let trial = try Trial()
        try trial.put("Sources/App/Kotlin/A.kt")
        // The folder of the library is the one read when the target has no path.
        #expect(message { _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]) }.contains("move \(trial.folder.appending(path: "Sources/App").path)/Kotlin"))
        try trial.put("Sources/App/Android/Kotlin/A.kt")
        #expect(message { _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]) } == "")
    }

    @Test func defaultValues() throws {
        let trial = try Trial()
        let folder = try trial.project(["ANDROID_ID=a.b"]).write()
        #expect(folder.path == trial.folder.appending(path: ".build/gradle").path)
        #expect(try trial.read("app/src/main/res/values/salangane.xml").contains(">Lib<"))
        let build = try trial.read("app/build.gradle.kts")
        #expect(build.contains("versionCode = 1\n") && build.contains("versionName = \"1.0\"") && build.contains("applicationId = \"a.b\"") && build.contains("namespace = \"a.b\""))
        #expect(try !trial.read("app/src/main/AndroidManifest.xml").contains("uses-permission"))
        #expect(try trial.read("app/src/main/kotlin/MainActivity.kt").contains("package a.b\n") && trial.read("app/src/main/kotlin/MainActivity.kt").contains("SwiftUIPage(\"Lib\")"))
        #expect(!trial.exists("local.properties"))
        #expect(try trial.read("gradle.properties").contains("salangane.package=\(trial.folder.path)\n") || trial.read("gradle.properties").contains("salangane.package=\(trial.folder.path)"))
        for theme in ["values", "values-night"] { #expect(trial.exists("app/src/main/res/\(theme)/theme.xml")) }
    }

    @Test func namesThatNeedCare() throws {
        let trial = try Trial()
        func label(_ name: String) throws -> String {
            _ = try trial.project(["ANDROID_ID=a.b", "ANDROID_NAME=\(name)"]).write()
            let text = try trial.read("app/src/main/res/values/salangane.xml")
            // Android would refuse a file that is not XML.
            _ = try XMLDocument(xmlString: text)
            return String(text.split(separator: "salangane_name\">")[1].split(separator: "</string>")[0])
        }
        #expect(try label("L'app") == "L\\'app")
        #expect(try label("A & <b>") == "A &amp; &lt;b&gt;")
        #expect(try label("\"a\"") == "\\&quot;a\\&quot;")
        #expect(try label("@home") == "\\@home")
        #expect(try label("?") == "\\?")
        #expect(try label("a\\b") == "a\\\\b")
        // An "=" belongs to the value.
        #expect(try label("a=b") == "a=b")
        // Kotlin would read a variable.
        #expect(try trial.read("settings.gradle.kts").contains("includeBuild(\"/a \\\"\\$b\\\"/Plugin/Android/Gradle\")"))
    }

    @Test func versionsAndPermissions() throws {
        let trial = try Trial()
        _ = try trial.project(["ANDROID_ID=a.b", "ANDROID_VERSION=2 $x", "ANDROID_BUILD=12", "ANDROID_PERMISSION=INTERNET", "ANDROID_PERMISSION=com.other.PERMISSION", "KOTLIN_IMPORT=app"]).write()
        let build = try trial.read("app/build.gradle.kts"), manifest = try trial.read("app/src/main/AndroidManifest.xml")
        #expect(build.contains("versionCode = 12") && build.contains("versionName = \"2 \\$x\""))
        let names = try XMLDocument(xmlString: manifest).nodes(forXPath: "//uses-permission/@android:name").compactMap(\.stringValue)
        #expect(names == ["android.permission.INTERNET", "com.other.PERMISSION"])
    }

    @Test func theAppsOwnPage() throws {
        let trial = try Trial()
        _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]).write()
        #expect(trial.exists("app/src/main/kotlin/MainActivity.kt"))
        try trial.put("Sources/App/Android/Kotlin/pages/MainActivity.kt")
        _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]).write()
        #expect(!trial.exists("app/src/main/kotlin/MainActivity.kt"))
    }

    /// Gradle starts again for a file that is newer, even if it says the same thing.
    @Test func anIdenticalFileIsNotRewritten() throws {
        let trial = try Trial()
        func date(_ path: String) throws -> Date? { try FileManager.default.attributesOfItem(atPath: trial.folder.appending(path: ".build/gradle/\(path)").path)[.modificationDate] as? Date }
        try trial.put("local.properties", "sdk.dir=/sdk\n")
        _ = try trial.project(["ANDROID_ID=a.b"]).write()
        #expect(try trial.read("local.properties") == "sdk.dir=/sdk\n")
        let before = try ["settings.gradle.kts", "app/build.gradle.kts", "local.properties"].map(date)
        Thread.sleep(forTimeInterval: 0.05)
        _ = try trial.project(["ANDROID_ID=a.b"]).write()
        #expect(try ["settings.gradle.kts", "app/build.gradle.kts", "local.properties"].map(date) == before)
        _ = try trial.project(["ANDROID_ID=a.c"]).write()
        #expect(try date("app/build.gradle.kts") != before[1] && date("settings.gradle.kts") == before[0])
        // Deleted by the developer: it must not stay there.
        try FileManager.default.removeItem(at: trial.folder.appending(path: "local.properties"))
        _ = try trial.project(["ANDROID_ID=a.c"]).write()
        #expect(!trial.exists("local.properties"))
    }
}

@Suite struct ManifestBlockTests {
    private let top = "let package = 1\n\n", bottom = "\n// after\n"
    private func updated(_ manifest: String, _ extensions: String) throws -> ManifestBlock? { try ManifestBlock(updating: manifest, with: extensions) }

    @Test func updatesOnlyItsBlock() throws {
        let first = try #require(try updated(top + "// salangane:start\n// salangane:end" + bottom, "\nextension A {}\n"))
        #expect(first.text.hasPrefix(top + "// salangane:start ") && first.text.hasSuffix("\nextension A {}\n// salangane:end" + bottom))
        #expect(try updated(first.text, "extension A {}") == nil)
        let second = try #require(try updated(first.text, "extension B {}"))
        #expect(second.text.contains("extension B {}") && !second.text.contains("extension A {}") && !second.wasEdited)
    }
    @Test func seesAnEditedBlock() throws {
        let first = try #require(try updated("// salangane:start\n// salangane:end", "extension A {}"))
        let edited = first.text.replacing("extension A {}", with: "extension A { }")
        #expect(try #require(try updated(edited, "extension A {}")).wasEdited)
    }
    @Test func touchesNothingWhenInDoubt() {
        for manifest in ["", "// salangane:start", "// salangane:end\n// salangane:start", "// salangane:start\n// salangane:start\n// salangane:end", "// salangane:start\n// salangane:end\n// salangane:end", " // salangane:start\n// salangane:end"] {
            #expect(message { _ = try updated(manifest, "a") }.contains("must contain"), "\(manifest)")
        }
    }
    /// The template is what every app receives: the test app and the example must have it.
    @Test func theAppsOfTheRepositoryAreUpToDate() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../..").standardizedFileURL
        let template = try String(contentsOf: root.appending(path: "Plugin/DeployAndroid/Template/Extensions.swift"), encoding: .utf8)
        for app in ["Example", "Plugin/Tests/App"] { #expect(try updated(String(contentsOf: root.appending(path: "\(app)/Package.swift"), encoding: .utf8), template) == nil, "\(app)") }
    }
}
