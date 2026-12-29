import Foundation
import Testing
@testable import Tool

/// This repository, which holds the template.
private let repository = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../..").standardizedFileURL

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
    func read(_ path: String) throws -> String { try String(contentsOf: folder.appending(path: "AndroidApp").appending(path: path), encoding: .utf8) }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: folder.appending(path: "AndroidApp").appending(path: path).path) }

    /// What `swift package dump-package` answers, reduced to what is read.
    func project(kind: String = "dynamic", library: String = "Lib", path: String? = nil, salangane: URL = repository, _ defines: [String]) throws -> AndroidProject {
        let settings = defines.map { ["kind": ["define": ["_0": $0]]] } + [["kind": [:]]]
        var target: [String: Any] = ["name": "App", "settings": settings]
        target["path"] = path
        let manifest: [String: Any] = ["products": [["name": "Tool", "targets": ["Other"], "type": ["executable": NSNull()]], ["name": library, "targets": ["App"], "type": ["library": [kind]]]],
                                       "targets": [["name": "Other", "settings": []], target]]
        return try AndroidProject(package: folder, salangane: salangane, description: String(decoding: JSONSerialization.data(withJSONObject: manifest), as: UTF8.self))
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

    /// Its Kotlin would be silently ignored.
    @Test(arguments: ["Kotlin", "Android/Kotlin"]) func aFormerFolderOfTheKotlinIsRefused(_ former: String) throws {
        let trial = try Trial()
        // Without any Kotlin, it is only a name.
        try trial.put("Sources/App/\(former)/notes.txt")
        #expect(message { _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]) } == "")
        try trial.put("Sources/App/\(former)/deep/A.kt")
        let said = message { _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]) }
        #expect(said.contains("/Sources/App/\(former) to ") && said.contains("/AndroidApp/src/main/kotlin/bridge") && said.contains("kotlin:"), "\(said)")
        // Even when there is some in the new one: the rest is still forgotten.
        try trial.put("AndroidApp/src/main/kotlin/bridge/B.kt")
        #expect(message { _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b"]) } != "")
        // The app can choose to keep it there.
        #expect(message { _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b", "ANDROID_KOTLIN=Sources/App/\(former)"]) } == "")
    }

    @Test func aFolderOfTheKotlinThatDoesNotExistIsRefused() throws {
        let trial = try Trial(), chosen = ["ANDROID_ID=a.b", "ANDROID_KOTLIN=Shared/Code"]
        #expect(message { _ = try trial.project(chosen) }.contains("/Shared/Code does not exist"))
        try trial.put("Shared/Code/A.kt")
        #expect(message { _ = try trial.project(chosen) } == "")
        // The usual one can be missing: an app does not have to write Kotlin.
        #expect(message { _ = try trial.project(["ANDROID_ID=a.b", "ANDROID_KOTLIN=AndroidApp/src/main/kotlin/bridge"]) } == "")
    }

    @Test func createsTheProjectOnce() throws {
        let trial = try Trial(), project = try trial.project(["ANDROID_ID=a.b"])
        #expect(project.folder.path == trial.folder.appending(path: "AndroidApp").path && project.output.path == trial.folder.appending(path: ".build/gradle/build").path)
        #expect(try project.prepare())
        // Every file of the template, as it is: a file forgotten in the list would be missing from every new app.
        let template = repository.appending(path: "Plugin/DeployAndroid/Template/AndroidApp")
        let names = try FileManager.default.subpathsOfDirectory(atPath: template.path).filter { !$0.hasSuffix(".DS_Store") && !["src", "src/main", "src/main/kotlin"].contains($0) }
        #expect(names.count == 6)
        for name in names { #expect(try trial.exists(name) && trial.read(name) == String(contentsOf: template.appending(path: name), encoding: .utf8).replacing("SALANGANE_ID", with: "a.b").replacing("SALANGANE_LIBRARY", with: "Lib"), "\(name)") }
        #expect(try trial.read("src/main/AndroidManifest.xml").contains("\"a.b.MainActivity\""))
        let page = try trial.read("src/main/kotlin/MainActivity.kt")
        #expect(page.contains("package a.b\n") && page.contains("SwiftUIPage(\"Lib\")"))
        // Android Studio and IntelliJ start Gradle with it.
        #expect(FileManager.default.isExecutableFile(atPath: project.folder.appending(path: "gradlew").path) && trial.exists("gradle/wrapper/gradle-wrapper.jar") && trial.exists("gradle/wrapper/gradle-wrapper.properties"))
        // From then on, it belongs to the app: neither changed nor completed.
        try trial.put("AndroidApp/build.gradle.kts", "// mine")
        try FileManager.default.removeItem(at: trial.folder.appending(path: "AndroidApp/.gitignore"))
        #expect(try !project.prepare())
        #expect(try trial.read("build.gradle.kts") == "// mine" && !trial.exists(".gitignore"))
    }

    /// Two pages with the same name would not build.
    @Test(arguments: ["pages/MainActivity.kt", "MainActivity.java"], ["AndroidApp/src/main/kotlin/bridge", "Sources/App/Android/Kotlin"]) func theAppsOwnPage(_ path: String, _ folder: String) throws {
        let trial = try Trial()
        try trial.put("\(folder)/\(path)")
        _ = try trial.project(path: "Sources/App", ["ANDROID_ID=a.b", "ANDROID_KOTLIN=\(folder)"]).prepare()
        #expect(!trial.exists("src/main/kotlin/MainActivity.kt") && trial.exists("src/main/AndroidManifest.xml"))
    }

    /// SwiftPM makes what it downloads read-only: an app that depends on Salangane by its address could not change its own project.
    @Test func theProjectCanBeChanged() throws {
        let trial = try Trial(), files = FileManager.default, salangane = trial.folder.appending(path: "salangane"), gradle = "Plugin/Android/Gradle"
        for name in ["Plugin/DeployAndroid/Template/AndroidApp", "\(gradle)/gradlew", "\(gradle)/gradle/wrapper"] {
            let copy = salangane.appending(path: name)
            try files.createDirectory(at: copy.deletingLastPathComponent(), withIntermediateDirectories: true)
            try files.copyItem(at: repository.appending(path: name), to: copy)
        }
        for path in try files.subpathsOfDirectory(atPath: salangane.path) {
            let file = salangane.appending(path: path).path
            var isFolder: ObjCBool = false
            if files.fileExists(atPath: file, isDirectory: &isFolder), !isFolder.boolValue { try files.setAttributes([.posixPermissions: files.isExecutableFile(atPath: file) ? 0o555 : 0o444], ofItemAtPath: file) }
        }
        #expect(try trial.project(salangane: salangane, ["ANDROID_ID=a.b"]).prepare())
        let project = trial.folder.appending(path: "AndroidApp")
        for path in try files.subpathsOfDirectory(atPath: project.path) { #expect(files.isWritableFile(atPath: project.appending(path: path).path), "\(path)") }
        #expect(files.isExecutableFile(atPath: project.appending(path: "gradlew").path))
    }

    @Test func aLibraryNameThatNeedsCare() throws {
        let trial = try Trial()
        _ = try trial.project(library: "A$b\"", ["ANDROID_ID=a.b"]).prepare()
        #expect(try trial.read("src/main/kotlin/MainActivity.kt").contains("SwiftUIPage(\"A\\$b\\\"\")"))
    }

    @Test func aProjectWrittenByHandIsKept() throws {
        let trial = try Trial()
        try trial.put("AndroidApp/settings.gradle", "// mine")
        #expect(try !trial.project(["ANDROID_ID=a.b"]).prepare())
        #expect(!trial.exists("settings.gradle.kts") && trial.exists("local.properties"))
    }

    /// Stopped in the middle, or a file added before the first build.
    @Test func anUnfinishedProjectIsCompleted() throws {
        let trial = try Trial()
        try trial.put("AndroidApp/build.gradle.kts", "// mine")
        #expect(try trial.project(["ANDROID_ID=a.b"]).prepare())
        #expect(try trial.read("build.gradle.kts") == "// mine" && trial.exists("settings.gradle.kts"))
    }

    @Test func theProjectThatUsedToBeGeneratedGoesAway() throws {
        let trial = try Trial(), project = try trial.project(["ANDROID_ID=a.b"])
        func isThere(_ path: String) -> Bool { FileManager.default.fileExists(atPath: trial.folder.appending(path: path).path) }
        try trial.put(".build/gradle/settings.gradle.kts")
        try trial.put(".build/gradle/app/build.gradle.kts")
        _ = try project.prepare()
        #expect(!isThere(".build/gradle"))
        // What is built now stays.
        try trial.put(".build/gradle/build/debugger.json")
        _ = try project.prepare()
        #expect(isThere(".build/gradle/build/debugger.json"))
    }

    @Test func whereThingsAreOnThisMachine() throws {
        let trial = try Trial(), project = try trial.project(["ANDROID_ID=a.b"]), here = "salangane.dir=\(repository.path)\n"
        func date() throws -> Date? { try FileManager.default.attributesOfItem(atPath: trial.folder.appending(path: "AndroidApp/local.properties").path)[.modificationDate] as? Date }
        try trial.put("local.properties", "sdk.dir=/sdk\nswift.tools=/tools\n")
        _ = try project.prepare()
        #expect(try trial.read("local.properties") == "sdk.dir=/sdk\nswift.tools=/tools\n" + here)
        // Gradle starts again for a file that is newer, even if it says the same thing.
        let before = try date()
        Thread.sleep(forTimeInterval: 0.05)
        _ = try project.prepare()
        #expect(try date() == before)
        // What someone added there stays; what comes from the package follows it.
        try trial.put("AndroidApp/local.properties", "# mine\nmy.key = 1\nsdk.dir = /old\nswift.tools=/old\nsalangane.dir=/old\n")
        try trial.put("local.properties", "sdk.dir=/new\n")
        _ = try project.prepare()
        #expect(try trial.read("local.properties") == "# mine\nmy.key = 1\nswift.tools=/old\nsdk.dir=/new\n" + here)
        // An app without that older file keeps everything in the project.
        try FileManager.default.removeItem(at: trial.folder.appending(path: "local.properties"))
        try trial.put("AndroidApp/local.properties", "sdk.dir=/mine\nswift.tools=/mine\n")
        _ = try project.prepare()
        #expect(try trial.read("local.properties") == "sdk.dir=/mine\nswift.tools=/mine\n" + here)
    }

    /// Java reads "\" in its own way in this file.
    @Test func aFolderWithABackslash() throws {
        let trial = try Trial()
        try trial.put("AndroidApp/settings.gradle.kts")
        _ = try trial.project(salangane: URL(filePath: "/a\\b $c"), ["ANDROID_ID=a.b"]).prepare()
        #expect(try trial.read("local.properties") == "salangane.dir=/a\\\\b $c\n")
    }
}

/// An Android SDK made of two small scripts: `adb` answers what is written in files, and `emulator` notes how it was started.
private final class FakeSDK {
    let folder = FileManager.default.temporaryDirectory.appending(path: "salangane-sdk-\(UUID().uuidString)", directoryHint: .isDirectory)
    var devices: Devices { Devices(sdk: folder, emulators: folder.appending(path: "avd"), patience: 2) }
    var log: URL { folder.appending(path: "logs/emulator.log") }
    init(devices: String = "", emulators: String = "", start: String = "sleep 5", booted: Bool = true) throws {
        try put("devices", "List of devices attached\n" + devices)
        try put("emulators", emulators)
        if booted { try put("booted", "1\n") }
        try script("platform-tools/adb", """
            case "$*" in
              devices) cat "$sdk/devices" ;;
              *"getprop sys.boot_completed") cat "$sdk/booted" ;;
              "-s emulator-5554 emu avd name") printf 'Phone\\r\\nOK\\r\\n' ;;
              *) exit 1 ;;
            esac
            """)
        try script("emulator/emulator", """
            if [ "$1" = -list-avds ]; then cat "$sdk/emulators"; exit; fi
            echo "$*" > "$sdk/started"
            \(start)
            """)
    }
    deinit { try? FileManager.default.removeItem(at: folder) }
    func put(_ path: String, _ text: String) throws {
        let file = folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
    private func script(_ path: String, _ text: String) throws {
        try put(path, "#!/bin/sh\nsdk='\(folder.path)'\n\(text)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.appending(path: path).path)
    }
    /// It runs on its own: what it notes arrives a little later.
    func started() -> String? {
        for _ in 0..<40 { if let text = try? String(contentsOf: folder.appending(path: "started"), encoding: .utf8), !text.isEmpty { return text.trimmingCharacters(in: .newlines) }; Thread.sleep(forTimeInterval: 0.05) }
        return nil
    }
}

@Suite struct DeviceTests {
    @Test func whatIsAskedFor() throws {
        func read(_ text: String) throws -> (Devices.Request?, [String]) { var arguments = text.split(separator: " ").map(String.init); let request = try Devices.request(from: &arguments); return (request, arguments) }
        for (text, request, others) in [("", nil, []), ("--debug", nil, ["--debug"]), ("--device", .device(nil), []), ("--device abc", .device("abc"), []), ("--emulator --debug", .emulator(nil), ["--debug"]),
                                        ("--debug --emulator Phone x", .emulator("Phone"), ["--debug", "x"]), ("--emulator=Phone x", .emulator("Phone"), ["x"])] as [(String, Devices.Request?, [String])] {
            let result = try read(text)
            #expect(result.0 == request && result.1 == others, "\(text)")
        }
        for text in ["--device --emulator", "--device a --device b"] { #expect(message { _ = try read(text) }.contains("Choose one device"), "\(text)") }
    }

    @Test func theFirstDeviceThatIsReady() throws {
        let sdk = try FakeSDK(devices: "emulator-5554\toffline\nabc\tdevice\ndef\tdevice\n", emulators: "Phone\n")
        for request in [Devices.Request.device(nil), .emulator(nil)] { let choice = try sdk.devices.choose(request, log: sdk.log); #expect(choice.device == "abc" && choice.start == nil); try sdk.devices.wait(for: choice) }
        #expect(try sdk.devices.choose(.device("def"), log: sdk.log).device == "def")
        #expect(message { _ = try sdk.devices.choose(.device("ghi"), log: sdk.log) }.contains("ghi is not ready. Ready devices:\n  abc\n  def"))
    }

    @Test func nothingStartsUnlessAsked() throws {
        let sdk = try FakeSDK(emulators: "Phone\n")
        #expect(message { _ = try sdk.devices.choose(.device(nil), log: sdk.log) }.contains("--emulator"))
        #expect(message { _ = try sdk.devices.choose(.device("Phone"), log: sdk.log) }.contains("Phone is not ready. Ready devices:\n  none"))
        #expect(!FileManager.default.fileExists(atPath: sdk.folder.appending(path: "started").path))
    }

    @Test func startsTheFirstOne() throws {
        let sdk = try FakeSDK(emulators: "INFO | a message\nPhone\nTablet\n"), choice = try sdk.devices.choose(.emulator(nil), log: sdk.log)
        #expect(choice.device == "emulator-5554" && choice.start != nil)
        #expect(sdk.started() == "-avd Phone -port 5554")
        try sdk.devices.wait(for: choice)
    }

    @Test func startsTheOneThatIsNamed() throws {
        // Another one is open: it keeps its port, and is left alone.
        let sdk = try FakeSDK(devices: "emulator-5554\tdevice\n", emulators: "Phone\nTablet\n")
        let open = try sdk.devices.choose(.emulator("Phone"), log: sdk.log)
        #expect(open.device == "emulator-5554" && open.start == nil)
        #expect(try sdk.devices.choose(.emulator("Tablet"), log: sdk.log).device == "emulator-5556")
        #expect(sdk.started() == "-avd Tablet -port 5556")
        #expect(message { _ = try sdk.devices.choose(.emulator("Watch"), log: sdk.log) }.contains("Watch is not an emulator of this Mac. Emulators:\n  Phone\n  Tablet"))
    }

    @Test func oneThatIsStartingIsWaitedFor() throws {
        let sdk = try FakeSDK(devices: "emulator-5560\toffline\n", emulators: "Phone\n", booted: false), choice = try sdk.devices.choose(.emulator(nil), log: sdk.log)
        #expect(choice.device == "emulator-5560" && choice.start == nil)
        #expect(message { try sdk.devices.wait(for: choice) }.contains("emulator-5560 did not finish starting in 2 seconds"))
    }

    @Test func whatPreventsItIsSaid() throws {
        #expect(message { let sdk = try FakeSDK(); _ = try sdk.devices.choose(.emulator(nil), log: sdk.log) }.contains("has no Android emulator"))
        let broken = try FakeSDK(emulators: "Phone\n", start: "echo no space left; exit 1", booted: false), choice = try broken.devices.choose(.emulator(nil), log: broken.log)
        #expect(message { try broken.devices.wait(for: choice) }.contains("stopped before it was ready:\nno space left"))
        let full = try FakeSDK(devices: stride(from: 5554, through: 5682, by: 2).map { "emulator-\($0)\tdevice\n" }.joined(), emulators: "Tablet\n")
        #expect(message { _ = try full.devices.choose(.emulator("Tablet"), log: full.log) }.contains("Too many emulators"))
        let bare = try FakeSDK()
        try FileManager.default.removeItem(at: bare.folder.appending(path: "emulator"))
        #expect(message { _ = try bare.devices.choose(.emulator(nil), log: bare.log) }.contains("emulator/emulator is missing"))
        try FileManager.default.removeItem(at: bare.folder.appending(path: "devices"))
        #expect(message { _ = try bare.devices.choose(.device(nil), log: bare.log) }.contains("adb failed"))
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
    /// A new app: the command puts the block itself, at the end.
    @Test func addsAMissingBlock() throws {
        for end in ["", "\n", "\n\n\n"] {
            let added = try #require(try updated("let package = 1" + end, "\nextension A {}\n"))
            #expect(added.wasAdded && !added.wasEdited)
            #expect(added.text.hasPrefix("let package = 1\n\n// salangane:start ") && added.text.hasSuffix("\nextension A {}\n// salangane:end\n"), "\(added.text)")
            #expect(try updated(added.text, "extension A {}") == nil)
            #expect(try !#require(try updated(added.text, "extension B {}")).wasAdded)
        }
    }
    @Test func touchesNothingWhenInDoubt() {
        for manifest in ["// salangane:start", "// salangane:end\n// salangane:start", "// salangane:start\n// salangane:start\n// salangane:end", "// salangane:start\n// salangane:end\n// salangane:end", " // salangane:start\n// salangane:end"] {
            #expect(message { _ = try updated(manifest, "a") }.contains("must contain"), "\(manifest)")
        }
    }
    /// The template is what every app receives: the test app and the example must have it.
    @Test func theAppsOfTheRepositoryAreUpToDate() throws {
        let template = try String(contentsOf: repository.appending(path: "Plugin/DeployAndroid/Template/Extensions.swift"), encoding: .utf8)
        for app in ["Example", "Plugin/Tests/App"] { #expect(try updated(String(contentsOf: repository.appending(path: "\(app)/Package.swift"), encoding: .utf8), template) == nil, "\(app)") }
    }

    /// What `.kotlin(…)` gives to Gradle, read by SwiftPM as in a real app.
    @Test func whatIsImportedFromAndroid() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "salangane-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let template = try String(contentsOf: repository.appending(path: "Plugin/DeployAndroid/Template/Extensions.swift"), encoding: .utf8)
        let manifest = """
            // swift-tools-version: 6.1
            import PackageDescription
            let nfc = "android.nfc"
            let package = Package(name: "Some", dependencies: [.package(name: "Salangane", path: "\(repository.path)")], targets: [
                .kotlin("App"),
                .kotlin("Texts", "a:b:1", "android.nfc"),
                .kotlin("Variable", nfc),
                .kotlin("Mixed", .bluetooth, .nfc, "\\(nfc).tech"),
                .kotlin("Shared", .audio, .video, .wifi),
                .kotlin("Using", "android.nfc.tech", uses: ["Texts", "Mixed"]),
            ])
            extension AndroidAPI { static let nfc = names(["android.nfc", "android.os.Handler"]) }

            """
        try (manifest + template).write(to: folder.appending(path: "Package.swift"), atomically: true, encoding: .utf8)
        let process = Process(), output = Pipe()
        process.executableURL = URL(filePath: "/usr/bin/xcrun")
        process.arguments = ["swift", "package", "--disable-sandbox", "--package-path", folder.path, "dump-package"]
        process.standardOutput = output
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        let content = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        var found: [String: [String]] = [:]
        for target in try #require(content["targets"] as? [[String: Any]]) {
            let settings = try #require(target["settings"] as? [[String: Any]])
            found[try #require(target["name"] as? String)] = settings.compactMap { (($0["kind"] as? [String: Any])?["define"] as? [String: Any])?["_0"] as? String }
                .map { $0.replacing("KOTLIN_IMPORT=", with: "") }
        }
        let using = try #require((content["targets"] as? [[String: Any]])?.first { $0["name"] as? String == "Using" })
        #expect((using["dependencies"] as? [[String: Any]])?.compactMap { ($0["byName"] as? [Any])?.first as? String } == ["KotlinImporter", "Texts", "Mixed"])
        #expect(found["App"] == ["app"])
        #expect(found["Texts"] == ["a:b:1", "android.nfc"])
        #expect(found["Variable"] == ["android.nfc"])
        #expect(found["Mixed"] == ["android.bluetooth", "android.bluetooth.le", "android.os.Handler", "android.os.Looper", "android.os.ParcelUuid", "java.util.UUID", "android.nfc", "android.nfc.tech"])
        let shared = try #require(found["Shared"])
        #expect(shared.count == Set(shared).count)
        #expect(Set(shared).isSuperset(of: ["android.net.wifi", "android.media.AudioTrack", "android.media.MediaCodec", "android.media.MediaPlayer"]))
    }
}
