import Foundation
import Testing
@testable import Tool

private let repository = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../../../..").standardizedFileURL

/// A Mac with everything, in a folder deleted at the end: each test takes something away.
final class FakeMac {
    let folder = FileManager.default.temporaryDirectory.appending(path: "salangane-mac-\(UUID().uuidString)", directoryHint: .isDirectory)
    var answers = ["sysctl": "1\n", "xcodebuild": "Xcode 27.3\nBuild version 27C47\n", "java": "openjdk version \"21.0.9\" 2025-10-21\n", "javac": "javac 21.0.9\n"]
    var failing: Set<String> = []
    var environment: [String: String] = [:]
    var freeSpace: Int64? = 100_000_000_000
    var asked: [[String]] = []
    var needs: Dependencies

    static let bundle = "tools/sdk/swift-6.4.4-RELEASE_android.artifactbundle/swift-android"
    static let ndk = "tools/android-ndk-r30/toolchains/llvm/prebuilt/darwin-x86_64"

    static func release(_ name: String) -> String { "Pkg.Desc = Android NDK\nPkg.Revision = 1.2.3\nPkg.ReleaseName = \(name)\n" }
    /// Another NDK, somewhere else.
    func ndk(_ path: String, _ version: String = "r30") throws {
        try put("\(path)/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/include/a.h")
        try put("\(path)/source.properties", Self.release(version))
    }
    var home: URL { folder.appending(path: "home", directoryHint: .isDirectory) }

    init() throws {
        needs = try Dependencies(salangane: repository)
        for path in ["tools/swift-6.4.4-RELEASE/usr/bin/swift", "\(Self.ndk)/sysroot/usr/include/a.h", "\(Self.bundle)/swift-sdk.json", "sdk/platforms/android-37.0/android.jar", "sdk/build-tools/36.0.0/aapt2"] { try put(path) }
        try put("tools/android-ndk-r30/source.properties", Self.release("r30"))
        try put("sdk/licenses/android-sdk-license", "\nabc")
        try FileManager.default.createDirectory(at: folder.appending(path: "\(Self.bundle)/ndk-sysroot/usr"), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: folder.appending(path: "\(Self.bundle)/ndk-sysroot/usr/include"), withDestinationURL: folder.appending(path: "\(Self.ndk)/sysroot/usr/include"))
        try put("app/AndroidApp/local.properties", "# mine\nsdk.dir = \(folder.path)/sdk\nswift.tools=\(folder.path)/tools\n")
        try devices("abc\tdevice\n")
        try script("emulator/emulator", "cat \"$sdk/emulators\"")
        try put("sdk/emulators")
    }
    deinit { try? FileManager.default.removeItem(at: folder) }

    func put(_ path: String, _ text: String = "") throws {
        let file = folder.appending(path: path)
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try text.write(to: file, atomically: true, encoding: .utf8)
    }
    func remove(_ path: String) throws { try FileManager.default.removeItem(at: folder.appending(path: path)) }
    func devices(_ list: String, processors: String = "arm64-v8a,armeabi-v7a", api: String = "34") throws {
        try put("sdk/devices", "List of devices attached\n" + list)
        try script("platform-tools/adb", "case \"$*\" in\n devices) cat \"$sdk/devices\" ;;\n *abilist) echo '\(processors)' ;;\n *version.sdk) echo '\(api)' ;;\nesac")
    }
    private func script(_ path: String, _ text: String) throws {
        try put("sdk/\(path)", "#!/bin/sh\nsdk='\(folder.path)/sdk'\n\(text)\n")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: folder.appending(path: "sdk/\(path)").path)
    }

    func checkup() -> Checkup {
        Checkup(package: folder.appending(path: "app"), needs: needs, mac: .init(environment: environment, home: home, freeSpace: freeSpace) { command in
            self.asked.append(command)
            let name = URL(filePath: command[0] == "/usr/bin/env" ? command[1] : command[0]).lastPathComponent
            return (self.answers[name] ?? "", !self.failing.contains(name))
        })
    }
    func item(_ name: String) throws -> Checkup.Item { try #require(checkup().items.first { $0.name == name }, "\(name)") }
}

@Suite struct CheckupTests {
    @Test func everythingIsThere() throws {
        let checkup = try FakeMac().checkup()
        #expect(checkup.items.allSatisfy { $0.state == .ready && $0.fix.isEmpty }, "\(checkup.text)")
        #expect(checkup.items.count == 14 && checkup.isReady && checkup.text.hasSuffix("\n\nEverything needed to build is there."))
    }

    /// A Mac that was never used for Android: the whole list, and nothing that stops halfway.
    @Test func nothingIsThere() throws {
        let mac = try FakeMac()
        try mac.remove("app/AndroidApp")
        mac.failing = ["xcodebuild", "java"]
        mac.answers = [:]
        let checkup = mac.checkup()
        #expect(!checkup.isReady && checkup.items.filter { $0.state == .missing }.map(\.name) == ["Mac", "Xcode", "Swift 6.4.4 of swift.org", "Android NDK r30", "Swift SDK for Android", "Java", "Android SDK"])
        #expect(checkup.items.filter { $0.state == .missing }.allSatisfy { !$0.fix.isEmpty })
        #expect(checkup.text.contains("✗ Android NDK r30: not found") && checkup.text.contains("\(mac.home.path)/Library/Developer/Toolchains") && checkup.text.hasSuffix("Missing: 7. To download and install it:\n\n    swift package --disable-sandbox setup --install"))
        #expect(checkup.installable == [.swift, .ndk, .swiftSDK, .java, .android])
    }

    @Test func whereTheToolsAre() throws {
        let mac = try FakeMac(), path = mac.folder.path
        // As in Gradle: the folders of the environment come first, then those of the file, which wins for the Android SDK.
        mac.environment = ["SWIFT_ANDROID_TOOLS": "/other", "ANDROID_HOME": "/other"]
        #expect(try mac.checkup().places.chosen.map(\.path) == ["/other", "\(path)/tools"] && mac.item("Swift 6.4.4 of swift.org").state == .ready && mac.item("Android SDK").detail == "\(path)/sdk")
        mac.environment = ["SWIFT_ANDROID_TOOLS": "", "ANDROID_HOME": ""]
        #expect(mac.checkup().places.chosen.map(\.path) == ["\(path)/tools"] && mac.checkup().sdk?.path == "\(path)/sdk")
        // The older file comes first.
        try mac.put("app/local.properties", "sdk.dir=/older\\ one\n")
        mac.environment = [:]
        #expect(try mac.item("Android SDK").detail == "/older one does not exist" && mac.checkup().places.chosen.map(\.path) == ["\(path)/tools"])
        try mac.remove("app/local.properties")
        try mac.remove("app/AndroidApp")
        for name in ["ANDROID_HOME", "ANDROID_SDK_ROOT"] { mac.environment = [name: "\(path)/sdk"]; #expect(try mac.item("Android SDK").state == .ready) }
    }

    /// Swiftly's folder, then SwiftPM's for the Swift SDK: they come before the folders chosen by the developer.
    @Test func theUsualPlaces() throws {
        let mac = try FakeMac(), swift = "Swift 6.4.4 of swift.org", sdk = "Swift SDK for Android", path = mac.folder.path
        #expect(try mac.item(swift).detail == "\(path)/tools/swift-6.4.4-RELEASE")
        // Another version does not count.
        try mac.put("home/Library/Developer/Toolchains/swift-6.3.0-RELEASE.xctoolchain/usr/bin/swift")
        #expect(try mac.item(swift).detail == "\(path)/tools/swift-6.4.4-RELEASE")
        try mac.put("home/Library/Developer/Toolchains/swift-6.4.4-RELEASE.xctoolchain/usr/bin/swift")
        #expect(try mac.item(swift).detail == "\(path)/home/Library/Developer/Toolchains/swift-6.4.4-RELEASE.xctoolchain")
        // Like Swiftly: with its variable, the usual folder is no longer looked at.
        mac.environment["SWIFTLY_TOOLCHAINS_DIR"] = "\(path)/mine"
        #expect(try mac.item(swift).detail == "\(path)/tools/swift-6.4.4-RELEASE")
        try mac.put("mine/swift-6.4.4-RELEASE.xctoolchain/usr/bin/swift")
        #expect(try mac.item(swift).detail == "\(path)/mine/swift-6.4.4-RELEASE.xctoolchain")
        try mac.put("home/Library/org.swift.swiftpm/swift-sdks/swift-6.4.4-RELEASE_android.artifactbundle/swift-android/swift-sdk.json")
        #expect(try mac.item(sdk).detail == "\(path)/home/Library/org.swift.swiftpm/swift-sdks/swift-6.4.4-RELEASE_android.artifactbundle")
        try mac.put("mine/swift-6.4.4-RELEASE_android.artifactbundle/swift-android/swift-sdk.json")
        #expect(try mac.item(sdk).detail == "\(path)/mine/swift-6.4.4-RELEASE_android.artifactbundle")
    }

    /// Several folders, each with one tool, as they were chosen.
    @Test func severalFolders() throws {
        let mac = try FakeMac(), path = mac.folder.path
        try mac.remove("tools")
        try mac.put("a b/swift-6.4.4-RELEASE.xctoolchain/usr/bin/swift")
        try mac.put("c/swift-6.4.4-RELEASE_android.artifactbundle/swift-android/swift-sdk.json")
        try mac.ndk("d/android-ndk-r30")
        try mac.put("app/AndroidApp/local.properties", "swift.tools=\(path)/a b:\(path)/c::\(path)/d\n")
        let places = mac.checkup().places
        #expect(places.swift?.path == "\(path)/a b/swift-6.4.4-RELEASE.xctoolchain" && places.swiftSDK?.path == "\(path)/c/\(mac.needs.bundle)" && places.ndk?.path == "\(path)/d/android-ndk-r30")
    }

    /// The variables, then the Android SDK, then the folders chosen by the developer; only the right version.
    @Test func whichNDK() throws {
        let mac = try FakeMac(), name = "Android NDK r30", path = mac.folder.path
        #expect(try mac.item(name).detail == "\(path)/tools/android-ndk-r30")
        try mac.ndk("sdk/ndk/27.0.1", "r27d")
        #expect(try mac.item(name).detail == "\(path)/tools/android-ndk-r30")
        try mac.ndk("sdk/ndk/30.0.1")
        #expect(try mac.item(name).detail == "\(path)/sdk/ndk/30.0.1")
        try mac.ndk("root")
        try mac.ndk("home-ndk")
        mac.environment["ANDROID_NDK_ROOT"] = "\(path)/root"
        #expect(try mac.item(name).detail == "\(path)/root")
        mac.environment["ANDROID_NDK_HOME"] = "\(path)/home-ndk"
        #expect(try mac.item(name).detail == "\(path)/home-ndk" && !mac.checkup().items.contains { $0.state == .advice })
        // One we cannot use is said, and the next one is taken.
        try mac.put("text/a")
        try mac.put("half/source.properties", FakeMac.release("r30"))
        try mac.put("old/source.properties", "Pkg.Revision = 21.4.7\n")
        for (folder, reason) in [("nowhere", "does not exist"), ("sdk/ndk/27.0.1", "is the NDK r27d, not r30"), ("old", "is the NDK 21.4.7, not r30"), ("text", "is not an NDK"), ("half", "is incomplete")] {
            mac.environment["ANDROID_NDK_HOME"] = "\(path)/\(folder)"
            let item = try mac.item("ANDROID_NDK_HOME")
            #expect(try item.state == .advice && item.detail == "\(path)/\(folder) \(reason): not used" && mac.item(name).detail == "\(path)/root")
        }
        mac.environment["ANDROID_NDK_HOME"] = ""
        #expect(!mac.checkup().items.contains { $0.name == "ANDROID_NDK_HOME" })
    }

    @Test(arguments: [("tools/swift-6.4.4-RELEASE", "Swift 6.4.4 of swift.org"), ("tools/sdk", "Swift SDK for Android"), ("tools/android-ndk-r30", "Android NDK r30")])
    func aSwiftToolIsMissing(_ path: String, _ name: String) throws {
        let mac = try FakeMac()
        try mac.remove(path)
        let item = try mac.item(name)
        #expect(item.state == .missing && item.fix.contains("https://"))
    }

    /// The links stay when the NDK goes: only following them shows it.
    @Test func theSwiftSDKNeedsTheNDK() throws {
        let mac = try FakeMac(), name = "Swift SDK linked to the NDK"
        try mac.remove("\(FakeMac.bundle)/ndk-sysroot")
        #expect(try mac.item(name).state == .missing && mac.item(name).fix.hasPrefix("ANDROID_NDK_HOME="))
        // They work, but lead to another NDK than the one Gradle takes.
        let other = try FakeMac()
        try other.ndk("sdk/ndk/30.0.1")
        #expect(try other.item(name).part == .link && other.item(name).fix.contains("/sdk/ndk/30.0.1\""))
        let moved = try FakeMac()
        try moved.remove("tools/android-ndk-r30")
        #expect(try moved.item(name).state == .missing && moved.item(name).fix.hasPrefix("Once the NDK is there"))
        try moved.remove("tools/sdk")
        #expect(!moved.checkup().items.contains { $0.name == name })
    }

    @Test func java() throws {
        let mac = try FakeMac()
        #expect(try mac.item("Java").detail == "21" && mac.asked.contains(["/usr/bin/env", "java", "-version"]))
        mac.environment["JAVA_HOME"] = "/jdk"
        #expect(try mac.item("Java").detail == "21, in /jdk" && mac.asked.contains(["/jdk/bin/javac", "-version"]))
        for (version, isRight) in [("1.8.0_402", false), ("16.0.2", false), ("17.0.14", true), ("27", true), ("28", false)] {
            mac.answers["java"] = "openjdk version \"\(version)\""
            #expect(try (mac.item("Java").state == .ready) == isRight, "\(version)")
        }
        mac.answers["java"] = "openjdk version \"21\""
        mac.failing = ["javac"]
        #expect(try mac.item("Java").detail.contains("a JDK is needed"))
        mac.failing = ["java"]
        #expect(try mac.item("Java").detail.contains("JAVA_HOME has no Java that works: /jdk"))
        // Another one is there: choosing it is enough, nothing to install.
        #expect(try mac.item("Java").part == .java && mac.checkup().otherJava == nil)
        mac.answers["java_home"] = "/jdk21\n"
        #expect(try mac.item("Java").part == nil && mac.item("Java").fix.contains("export JAVA_HOME=") && mac.checkup().otherJava == "/jdk21")
        mac.environment["JAVA_HOME"] = ""
        #expect(try mac.item("Java").detail == "not found")
    }

    @Test func xcode() throws {
        let mac = try FakeMac()
        mac.answers["xcodebuild"] = "Xcode 26.4\n"
        #expect(try mac.item("Xcode").state == .ready)
        // Only the JSON project needs a recent one.
        try mac.put("app/App.xcodeproj/project.xcproj")
        #expect(try mac.item("Xcode").state == .missing && mac.item("Xcode").fix.contains("Xcode 27 or later"))
        mac.answers["xcodebuild"] = "xcode-select: error: only the command line tools\nmore"
        mac.failing = ["xcodebuild"]
        #expect(try mac.item("Xcode").detail == "xcode-select: error: only the command line tools")
    }

    /// Gradle downloads them, but only once the license is accepted.
    @Test func partsOfTheAndroidSDK() throws {
        let mac = try FakeMac()
        try mac.remove("sdk/platforms")
        #expect(try mac.item("Android platform 37").state == .advice && mac.checkup().isReady)
        try mac.put("sdk/licenses/android-sdk-license", "\n")
        #expect(try mac.item("Android platform 37").state == .missing && mac.item("Android SDK license").state == .missing)
        try mac.put("sdk/platforms/android-37/android.jar")
        #expect(try mac.item("Android platform 37").state == .ready && mac.item("Android SDK license").state == .advice)
        try mac.remove("sdk/platform-tools")
        #expect(try mac.item("adb").state == .missing && !mac.checkup().items.contains { $0.name == "Device" })
    }

    @Test func devices() throws {
        let mac = try FakeMac()
        try mac.devices("abc\tunauthorized\ndef\toffline\n")
        #expect(try mac.item("Device").state == .advice && mac.item("Device").detail == "abc waits for you to allow USB debugging, on its screen; def is offline")
        try mac.put("sdk/emulators", "Phone\n")
        #expect(try mac.item("Device").state == .ready && mac.item("Device").detail.hasSuffix("the emulator Phone can be started with swift package --disable-sandbox android --emulator"))
        try mac.put("sdk/emulators")
        try mac.devices("abc\tdevice\n", processors: "x86_64")
        #expect(try mac.item("Device").detail == "abc has no 64-bit ARM processor")
        try mac.devices("abc\tdevice\n", api: "23")
        #expect(try mac.item("Device").detail == "abc is too old: Android API 23, not 24")
        try mac.devices("")
        #expect(try mac.item("Device").detail == "none" && mac.checkup().isReady)
    }

    @Test func disk() throws {
        let mac = try FakeMac()
        mac.freeSpace = 2_000_000_000
        #expect(try mac.item("Disk").state == .advice && mac.item("Disk").detail == "2 GB free, about 5 GB needed" && mac.checkup().isReady)
        mac.freeSpace = nil
        #expect(try mac.item("Disk").state == .advice)
    }

    @Test func asksRealPrograms() {
        let answer = Checkup.Mac.start(["/bin/sh", "-c", "echo a; echo b >&2; echo \"$DEVELOPER_DIR\"; exit 3"])
        #expect(answer.text == "a\nb\n\n" && !answer.succeeded)
        #expect(Checkup.Mac.start(["/bin/sh", "-c", "read a; echo $a$B"], adding: ["B": "2"], input: "1\n").text == "12\n")
        #expect(Checkup.Mac.start(["/usr/bin/true"]).succeeded && !Checkup.Mac.start(["/nowhere"]).succeeded)
        #expect((Checkup.Mac().freeSpace ?? 0) > 0)
    }

    /// The file is written by hand: a slip in it shows here, before a developer downloads anything.
    @Test func theFileOfDependencies() throws {
        let needs = try Dependencies(salangane: repository)
        #expect(needs.swift.version == needs.swiftSDK.version && needs.swift.address.hasSuffix("/\(needs.swiftFolder)-osx.pkg") && needs.swiftSDK.address.hasSuffix("/\(needs.bundle).tar.gz") && needs.ndk.address.hasSuffix("/\(needs.ndkFolder)-darwin.zip"))
        #expect(Accepted.java.contains(Int(needs.javaVersion) ?? 0))
        for archive in [needs.swift, needs.swiftSDK, needs.ndk, needs.java, needs.androidTools] {
            #expect(archive.url.contains("{version}") && !archive.address.contains("{") && archive.address.hasPrefix("https://") && URL(string: archive.address) != nil && archive.checksum.wholeMatch(of: /([0-9a-f]{40}|[0-9a-f]{64})/) != nil, "\(archive)")
        }
        #expect(throws: (any Error).self) { try Dependencies(salangane: URL(filePath: "/nowhere")) }
    }

    /// The rest of the build says some of it too, where this file cannot be read.
    @Test func theSameAsGradle() throws {
        func read(_ path: String) throws -> String { try String(contentsOf: repository.appending(path: "Plugin/Android/\(path)"), encoding: .utf8) }
        for file in ["Gradle/src/main/kotlin/io/github/frankois944/salangane/gradle/SalanganeApp.kt", "Kotlin/build.gradle.kts"] { #expect(try read(file).contains("compileSdk = \(Accepted.api)\n") && read(file).contains("minSdk = \(Accepted.oldestAPI)\n"), "\(file)") }
        // What these two accept is written nowhere in our code: look at their documentation again, then change `Accepted`, then this.
        #expect(try read("Gradle/gradle/wrapper/gradle-wrapper.properties").contains("gradle-9.8.2-bin.zip") && read("Gradle/build.gradle.kts").contains("com.android.tools.build:gradle:9.3.0"))
    }
}

@Suite struct SandboxTests {
    @Test func saysWhatToRun() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "salangane-sandbox-\(UUID().uuidString)", directoryHint: .isDirectory)
        // It does not exist: nothing can be written there, as in the sandbox.
        let error = #expect(throws: Failure.self) { try Sandbox.check("android", ["--device", "it's mine", "--", "-Pa=b"], folder: folder) }
        #expect(error?.description.contains("\n    swift package --disable-sandbox android --device 'it'\\''s mine' -- -Pa=b\n") == true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Sandbox.check("android", [], folder: folder)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).isEmpty)
    }

    @Test func saysWhereToGo() throws {
        try Sandbox.checkApp("android", ["Other", "Salangane"])
        let error = #expect(throws: Failure.self) { try Sandbox.checkApp("android", []) }
        #expect(error?.description.contains("run android there") == true)
    }

    /// Before anything else, in every command: a new one that forgets it fails here.
    @Test func everyCommandChecksFirst() throws {
        let manifest = try String(contentsOf: repository.appending(path: "Package.swift"), encoding: .utf8)
        // The folder does not follow the name of the command.
        let commands = manifest.matches(of: /verb: "([a-z-]+)"[^"]*"[^"]*"[^"]*"Plugin\/([A-Za-z]+)"/).map { (String($0.1), String($0.2)) }
        #expect(commands.count >= 3 && commands.count == manifest.matches(of: /verb:/).count)
        for (command, name) in commands {
            let source = try String(contentsOf: repository.appending(path: "Plugin/\(name)/\(name).swift"), encoding: .utf8)
            #expect(source.contains("async throws {\n        try Sandbox.check(\"\(command)\", arguments)\n"), "\(command)")
        }
    }
}
