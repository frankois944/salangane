import Foundation
import Testing
@testable import Tool

/// Small archives with the shape of the real ones, "downloaded" from a folder.
private final class Shop {
    let mac: FakeMac
    var said: [String] = []
    private var folder: URL { mac.folder.appending(path: "shop") }
    var home: URL { mac.folder.appending(path: "home") }

    init(_ mac: FakeMac) throws {
        self.mac = mac
        try mac.put("shop/swift/usr/bin/swift")
        try mac.put("shop/ndk/android-ndk-r30/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/include/a.h")
        let bundle = "shop/sdk/swift-6.4.4-RELEASE_android.artifactbundle/swift-android"
        try mac.put("\(bundle)/swift-sdk.json")
        try mac.put("\(bundle)/scripts/setup-android-sdk.sh", "#!/bin/sh\ncd \"$(dirname \"$0\")/..\"\nmkdir -p ndk-sysroot/usr\nln -sfn \"$ANDROID_NDK_HOME/toolchains/llvm/prebuilt/darwin-x86_64/sysroot/usr/include\" ndk-sysroot/usr/include\n")
        try mac.put("shop/java/jdk-21/Contents/Home/bin/java")
        // Notes how it is called, and what is answered to its first question.
        try mac.put("shop/android/cmdline-tools/bin/sdkmanager", """
            #!/bin/sh
            read answer
            sdk="${1#--sdk_root=}"; shift
            [ -e "$sdk/broken" ] && echo "no network" && exit 1
            echo "$answer $JAVA_HOME $*" > "$sdk/asked"
            mkdir -p "$sdk/platform-tools" "$sdk/platforms/android-37.0" "$sdk/build-tools/36.0.0" "$sdk/licenses"
            printf '#!/bin/sh\\n' > "$sdk/platform-tools/adb"; chmod +x "$sdk/platform-tools/adb"
            touch "$sdk/platforms/android-37.0/android.jar" "$sdk/build-tools/36.0.0/aapt2"; echo abc > "$sdk/licenses/android-sdk-license"
            """)
        for path in ["\(bundle)/scripts/setup-android-sdk.sh", "shop/android/cmdline-tools/bin/sdkmanager"] { try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: mac.folder.appending(path: path).path) }
        // The one the Mac already has comes with the same script.
        try FileManager.default.copyItem(at: mac.folder.appending(path: "\(bundle)/scripts"), to: mac.folder.appending(path: "\(FakeMac.bundle)/scripts"))
        let path = folder.path
        try run("/usr/bin/pkgbuild", "--quiet", "--root", "\(path)/swift", "--identifier", "a.b", "\(path)/part.pkg")
        try run("/usr/bin/productbuild", "--quiet", "--package", "\(path)/part.pkg", "\(path)/swift.pkg")
        try run("/usr/bin/ditto", "-ck", "\(path)/ndk", "\(path)/ndk.zip")
        try run("/usr/bin/ditto", "-ck", "\(path)/android", "\(path)/android.zip")
        try run("/usr/bin/tar", "-czf", "\(path)/sdk.tar.gz", "-C", "\(path)/sdk", ".")
        try run("/usr/bin/tar", "-czf", "\(path)/java.tar.gz", "-C", "\(path)/java", "jdk-21")
        (mac.needs.swift, mac.needs.swiftSDK, mac.needs.ndk, mac.needs.java, mac.needs.androidTools) = try (archive("swift.pkg", "6.4.4"), archive("sdk.tar.gz", "6.4.4"), archive("ndk.zip", "r30"), archive("java.tar.gz", "21.0.1"), archive("android.zip", sum: "1"))
    }

    @discardableResult private func run(_ command: String...) throws -> String {
        let answer = Checkup.Mac.start(command)
        guard answer.succeeded else { throw Failure(answer.text) }
        return answer.text
    }
    func archive(_ name: String, _ version: String = "", sum: String = "256") throws -> Dependencies.Archive {
        let file = folder.appending(path: name)
        return .init(version: version, url: file.absoluteString, checksum: String(try run("/usr/bin/shasum", "-a", sum, file.path).prefix { $0 != " " }))
    }
    func installer() -> Installer {
        Installer(package: mac.folder.appending(path: "app"), checkup: mac.checkup(), home: home) { self.said.append($0) }
    }
    func exists(_ path: String) -> Bool { FileManager.default.fileExists(atPath: mac.folder.appending(path: path).path) }
    func read(_ path: String) throws -> String { try String(contentsOf: mac.folder.appending(path: path), encoding: .utf8) }
}

private func message(_ body: () throws -> Void) -> String { do { try body(); return "" } catch { return "\(error)" } }

@Suite struct InstallerTests {
    /// A Mac that was never used for Android: after it, nothing is missing.
    @Test func everything() throws {
        let mac = try FakeMac(), shop = try Shop(mac)
        try mac.remove("tools")
        try mac.remove("sdk")
        try mac.put("app/AndroidApp/local.properties", "# mine\nmy.key=1\nsdk.dir=\n")
        mac.failing = ["java"]
        let installer = shop.installer()
        #expect(installer.needsLicense)
        for text in ["Swift 6.4.4\n", "Android NDK r30\n", "Swift SDK for Android\n", "Java 21\n", "Android SDK\n", "\(shop.home.path)/Library/Developer/SwiftAndroid", "\(shop.home.path)/Library/Java/JavaVirtualMachines", "\(shop.home.path)/Library/Android/sdk"] { #expect(installer.plan.contains(text), "\(text)") }
        try installer.run()
        #expect(try shop.read("app/AndroidApp/local.properties") == "# mine\nmy.key=1\nswift.tools=\(shop.home.path)/Library/Developer/SwiftAndroid\nsdk.dir=\(shop.home.path)/Library/Android/sdk\n")
        let java = "home/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home"
        #expect(try shop.exists("\(java)/bin/java") && shop.read("home/Library/Android/sdk/asked") == "y \(mac.folder.path)/\(java) platform-tools platforms;android-37.0 build-tools;36.0.0\n")
        mac.failing = []
        let result = mac.checkup()
        #expect(result.isReady && result.installable.isEmpty, "\(result.text)")
        // Neither the archives nor what was opened on the side stay.
        #expect(try Set(FileManager.default.contentsOfDirectory(atPath: installer.tools.path)) == ["swift-6.4.4-RELEASE", "android-ndk-r30", "sdk"])
        #expect(try FileManager.default.contentsOfDirectory(atPath: installer.sdk.appending(path: "cmdline-tools").path) == ["latest"])
    }

    @Test func onlyWhatIsMissing() throws {
        let mac = try FakeMac(), shop = try Shop(mac)
        try mac.put("tools/swift-6.4.4-RELEASE/usr/bin/swift", "mine")
        try mac.remove("tools/android-ndk-r30")
        let installer = shop.installer(), before = try shop.read("app/AndroidApp/local.properties")
        // Already accepted on this Mac.
        #expect(!installer.needsLicense && !installer.plan.contains("Swift 6.4.4") && installer.plan.contains("links between"))
        try installer.run()
        #expect(try mac.checkup().isReady && shop.read("tools/swift-6.4.4-RELEASE/usr/bin/swift") == "mine" && shop.read("app/AndroidApp/local.properties") == before)
        #expect(!shop.said.contains { $0.contains("Swift 6.4.4") })
        // Only the links.
        try mac.remove("\(FakeMac.bundle)/ndk-sysroot")
        shop.said = []
        #expect(shop.installer().plan.hasPrefix("To install:\n  links between the Swift SDK and the NDK\nIn "))
        try shop.installer().run()
        #expect(mac.checkup().isReady && shop.said == ["The Swift SDK is linked to the NDK"])
    }

    /// Each thing has its own question.
    @Test func oneByOne() throws {
        let mac = try FakeMac(), shop = try Shop(mac)
        try mac.remove("tools")
        try mac.remove("sdk")
        mac.failing = ["java"]
        func choose(_ refused: String...) -> (parts: Set<Checkup.Part>, asked: [String]) {
            var installer = shop.installer(), asked: [String] = []
            installer.choose { question in asked.append(question); return !refused.contains { question.contains($0) } }
            return (installer.parts, asked)
        }
        let all = choose()
        #expect(all.parts == [.swift, .ndk, .swiftSDK, .java, .android] && all.asked.count == 6)
        #expect(all.asked[0] == "Install Swift 6.4.4?" && all.asked[5].contains("https://developer.android.com/studio/terms\nDo you accept it?"))
        #expect(choose("Swift 6.4.4", "Swift SDK").parts == [.ndk, .java, .android])
        // Refused, it only takes away what it covers.
        #expect(choose("license").parts == [.swift, .swiftSDK, .java] && shop.said.last?.contains("Without the license") == true)
        // Nothing left that needs it: not asked.
        let without = choose("NDK r30", "Java")
        #expect(without.parts == [.swift, .swiftSDK] && without.asked.count == 4 && shop.said.last?.contains("needs Java") == true)
        #expect(choose("Install").parts.isEmpty)
        // Without the NDK, there is nothing to link the SDK to yet.
        var installer = shop.installer()
        installer.parts = [.swiftSDK]
        try installer.run()
        #expect(shop.exists("tools/sdk") && !shop.exists("\(FakeMac.bundle)/ndk-sysroot"))
    }

    @Test func onlyTheLinks() throws {
        let mac = try FakeMac(), shop = try Shop(mac)
        try mac.remove("\(FakeMac.bundle)/ndk-sysroot")
        for agrees in [true, false] {
            var installer = shop.installer(), asked: [String] = []
            installer.choose { asked.append($0); return agrees }
            #expect(asked == ["Install links between the Swift SDK and the NDK?"] && installer.parts == (agrees ? [.link] : []))
        }
    }

    @Test func partsOfTheAndroidSDK() throws {
        let mac = try FakeMac(), shop = try Shop(mac)
        try mac.remove("sdk/build-tools")
        try shop.installer().run()
        #expect(try mac.checkup().installable.isEmpty && shop.read("sdk/asked").hasPrefix("y"))
        // Its installer is there now: not downloaded again, and what it says when it fails is shown.
        try mac.remove("sdk/build-tools")
        try mac.put("sdk/broken")
        shop.said = []
        #expect(message { try shop.installer().run() } == "sdkmanager failed:\nno network" && shop.said == ["Installing the Android SDK"])
    }

    @Test func aDownloadThatStopped() throws {
        let mac = try FakeMac(), shop = try Shop(mac), whole = try Data(contentsOf: #require(URL(string: mac.needs.ndk.address)))
        try mac.remove("tools/android-ndk-r30")
        try mac.put("tools/downloads/other")
        let file = mac.folder.appending(path: "tools/downloads/ndk.zip")
        try whole.prefix(whole.count / 2).write(to: file)
        try shop.installer().run()
        // Someone else's file stays.
        #expect(mac.checkup().isReady && !shop.exists("tools/downloads/ndk.zip") && shop.exists("tools/downloads/other"))
        // Already complete: nothing to download.
        try mac.remove("tools/android-ndk-r30")
        try whole.write(to: file)
        shop.said = []
        try shop.installer().run()
        #expect(mac.checkup().isReady && !shop.said.contains { $0.hasPrefix("Downloading") })
    }

    @Test func aWrongFileIsNeverOpened() throws {
        let mac = try FakeMac(), shop = try Shop(mac), right = mac.needs.ndk
        try mac.remove("tools/android-ndk-r30")
        mac.needs.ndk = .init(version: "r30", url: right.address, checksum: String(repeating: "0", count: 64))
        #expect(message { try shop.installer().run() }.contains("ndk.zip is not the expected file"))
        #expect(!shop.exists("tools/downloads/ndk.zip") && !shop.exists("tools/android-ndk-r30") && !shop.said.contains { $0.hasPrefix("Opening") })
        mac.needs.ndk = .init(version: "r30", url: "file:///nowhere/ndk.zip", checksum: "")
        #expect(message { try shop.installer().run() }.contains("Android NDK r30 could not be downloaded. Run this command again"))
        mac.needs.ndk = .init(version: "r30", url: "", checksum: "")
        #expect(message { try shop.installer().run() }.contains("is not an address"))
        // The right checksum, but nothing inside.
        try FileManager.default.createDirectory(at: mac.folder.appending(path: "shop/empty"), withIntermediateDirectories: true)
        _ = Checkup.Mac.start(["/usr/bin/tar", "-czf", mac.folder.appending(path: "shop/empty.tar.gz").path, "-C", mac.folder.appending(path: "shop/empty").path, "."])
        mac.needs.ndk = try shop.archive("empty.tar.gz", "r30")
        #expect(message { try shop.installer().run() }.contains("does not hold what was expected"))
        #expect(try !FileManager.default.contentsOfDirectory(atPath: mac.folder.appending(path: "tools").path).contains { $0.hasPrefix(".salangane") })
    }

    @Test func whatPreventsItIsSaid() throws {
        let mac = try FakeMac(), shop = try Shop(mac)
        try mac.remove("\(FakeMac.ndk)")
        #expect(message { try shop.installer().run() }.contains("android-ndk-r30 is already there, but incomplete"))
        #expect(!shop.exists("tools/downloads"))
    }
}

@Suite struct TerminalTests {
    /// What is typed before the question waits for it.
    private func answer(_ typed: String) throws -> (agrees: Bool, shown: String) {
        var keyboard: Int32 = 0, screen: Int32 = 0, name = [CChar](repeating: 0, count: 200)
        try #require(openpty(&keyboard, &screen, &name, nil, nil) == 0)
        defer { close(keyboard); close(screen) }
        write(keyboard, typed, typed.utf8.count)
        let terminal = try #require(Terminal(String(decoding: name.prefix { $0 != 0 }.map(UInt8.init), as: UTF8.self), environment: [:]))
        let agrees = terminal.agrees("Install?")
        terminal.close()
        var bytes = [UInt8](repeating: 0, count: 1000)
        let count = read(keyboard, &bytes, bytes.count)
        return (agrees, String(decoding: bytes.prefix(max(0, count)), as: UTF8.self))
    }

    @Test(arguments: [("yes\n", true), ("Y\n", true), ("no\n", false), ("n\n", false), ("maybe\nyes\n", true), ("\nno\n", false), ("\u{4}", false)]) func answers(_ typed: String, _ expected: Bool) throws {
        let result = try answer(typed)
        #expect(result.agrees == expected && result.shown.contains("Install? [yes/no] "), "\(result)")
    }
    @Test func withoutATerminal() { #expect(Terminal("/nowhere", environment: [:]) == nil && Terminal("/dev/null", environment: ["CI": "true"]) == nil && Terminal("/dev/null", environment: ["CI": ""]) != nil) }
}
