import Foundation

/// Looks at everything the Android build needs on this Mac, and only looks.
struct Checkup {
    enum State { case ready, advice, missing }
    /// What `Installer` can put in place.
    enum Part { case swift, ndk, swiftSDK, link, java, android }
    struct Item { let name: String, state: State, detail: String; var fix = "", part: Part? }

    /// What is asked of the Mac itself, which the tests replace.
    struct Mac {
        var environment = ProcessInfo.processInfo.environment
        /// In bytes. macOS makes room by itself: this counts what it can free.
        var freeSpace = (try? FileManager.default.homeDirectoryForCurrentUser.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]))?.volumeAvailableCapacityForImportantUsage
        var ask: ([String]) -> (text: String, succeeded: Bool) = { Self.start($0) }

        static func start(_ command: [String], adding: [String: String] = [:], input: String = "") -> (text: String, succeeded: Bool) {
            let process = Process(), pipe = Pipe(), keyboard = Pipe()
            (process.executableURL, process.arguments) = (URL(filePath: command[0]), Array(command.dropFirst()))
            // Java gives its version there.
            (process.standardOutput, process.standardError) = (pipe, pipe)
            // SwiftPM from swift.org points it at itself: Xcode would no longer be found.
            process.environment = ProcessInfo.processInfo.environment.filter { !["DEVELOPER_DIR", "SDKROOT"].contains($0.key) }.merging(adding) { $1 }
            // Written before it starts: a program that reads nothing would otherwise stop us.
            process.standardInput = keyboard
            keyboard.fileHandleForWriting.write(Data(input.utf8))
            try? keyboard.fileHandleForWriting.close()
            guard (try? process.run()) != nil else { return ("", false) }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return (String(decoding: data, as: UTF8.self), process.terminationStatus == 0)
        }
    }

    let items: [Item], needs: Dependencies
    /// Their folders, even those that do not exist yet.
    let tools: URL?, sdk: URL?
    let isLicenseAccepted: Bool, freeSpace: Int64?
    /// A Java Gradle accepts, already on this Mac, but that is not the one it would take.
    let otherJava: String?
    var installable: Set<Part> { Set(items.compactMap(\.part)) }
    var isReady: Bool { !items.contains { $0.state == .missing } }

    init(package: URL, needs: Dependencies, mac: Mac = Mac()) {
        // As for `deploy-android`: the older file, next to Package.swift, comes first.
        let files = ["local.properties", "AndroidApp/local.properties"].map { Self.properties(package.appending(path: $0)) }
        func written(_ key: String) -> String? { files.lazy.compactMap { $0[key] }.first { !$0.isEmpty } }
        func variable(_ key: String) -> String? { mac.environment[key].flatMap { $0.isEmpty ? nil : $0 } }
        // The same order as Gradle's, for which SWIFT_ANDROID_TOOLS wins even when it is empty.
        let tools = (mac.environment["SWIFT_ANDROID_TOOLS"] == nil ? written("swift.tools") : variable("SWIFT_ANDROID_TOOLS")).map { URL(filePath: $0) }
        let sdk = (written("sdk.dir") ?? variable("ANDROID_HOME") ?? variable("ANDROID_SDK_ROOT")).map { URL(filePath: $0) }
        let swift = Self.swiftTools(tools, needs)
        let (java, other) = Self.java(mac, needs), accepted = sdk.map(Self.isLicenseAccepted) ?? false
        self.needs = needs
        (self.tools, self.sdk, otherJava, isLicenseAccepted, freeSpace) = (tools, sdk, other, accepted, mac.freeSpace)
        items = [Self.processor(mac), Self.xcode(package, mac)] + swift + [java] + Self.androidSDK(sdk, accepted) + [Self.disk(mac)]
    }

    /// The whole list, then what to do for each thing that is missing.
    var text: String {
        let signs: [State: String] = [.ready: "✓", .advice: "!", .missing: "✗"]
        let list = items.map { "\(signs[$0.state]!) \($0.name): \($0.detail)" }
        let fixes = items.filter { !$0.fix.isEmpty }.map { "\(signs[$0.state]!) \($0.name)\n" + $0.fix.split(separator: "\n", omittingEmptySubsequences: false).map { $0.isEmpty ? "" : "    \($0)" }.joined(separator: "\n") }
        let missing = items.count { $0.state == .missing }
        return (list + [""] + fixes.flatMap { [$0, ""] } + [missing == 0 ? "Everything needed to build is there." : "Missing: \(missing)." + (installable.isEmpty ? "" : " To download and install it:\n\n    swift package --disable-sandbox setup-android --install")]).joined(separator: "\n")
    }

    // MARK: - The Mac

    private static func processor(_ mac: Mac) -> Item {
        // Not `uname`, which says Intel to a program that Rosetta translates.
        let isApple = mac.ask(["/usr/sbin/sysctl", "-n", "hw.optional.arm64"]).text.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
        return Item(name: "Mac", state: isApple ? .ready : .missing, detail: isApple ? "Apple silicon" : "Intel", fix: isApple ? "" : "Salangane's prebuilt tools only exist for Apple silicon.")
    }

    private static func xcode(_ package: URL, _ mac: Mac) -> Item {
        let answer = mac.ask(["/usr/bin/xcodebuild", "-version"]), version = answer.text.firstMatch(of: /Xcode ([0-9]+)[0-9.]*/)
        guard answer.succeeded, let version, let major = Int(version.1) else {
            // It says why: only the command line tools, or a license that is not accepted.
            let reason = answer.text.split(whereSeparator: \.isNewline).first.map(String.init) ?? "not found"
            return Item(name: "Xcode", state: .missing, detail: reason, fix: "Install Xcode from the App Store, open it once, then choose it:\nsudo xcode-select -s /Applications/Xcode.app")
        }
        let folders = (try? FileManager.default.contentsOfDirectory(at: package, includingPropertiesForKeys: nil)) ?? []
        let isJSON = folders.contains { $0.pathExtension == "xcodeproj" && exists($0.appending(path: "project.xcproj")) }
        guard !isJSON || major >= Accepted.xcodeForJSON else { return Item(name: "Xcode", state: .missing, detail: "\(version.0) is too old", fix: "The Xcode project of this app needs Xcode \(Accepted.xcodeForJSON) or later.") }
        return Item(name: "Xcode", state: .ready, detail: String(version.0))
    }

    private static func java(_ mac: Mac, _ needs: Dependencies) -> (Item, other: String?) {
        // Like Gradle's `gradlew`: JAVA_HOME comes first, even when it is wrong.
        let home = mac.environment["JAVA_HOME"].flatMap { $0.isEmpty ? nil : $0 }
        func command(_ name: String) -> [String] { home.map { ["\($0)/bin/\(name)"] } ?? ["/usr/bin/env", name] }
        func missing(_ detail: String) -> (Item, String?) {
            // `-F`: without it, any other version is an answer.
            let found = mac.ask(["/usr/libexec/java_home", "-F", "-v", needs.javaVersion]), other = found.text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard found.succeeded, !other.isEmpty else { return (Item(name: "Java", state: .missing, detail: detail, fix: "Install a JDK \(needs.javaVersion), this one for example:\n\(needs.java.address)", part: .java), nil) }
            return (Item(name: "Java", state: .missing, detail: detail, fix: "This Mac has a JDK \(needs.javaVersion). Choose it, in ~/.zprofile to keep it:\nexport JAVA_HOME=$(/usr/libexec/java_home -v \(needs.javaVersion))"), other)
        }
        let answer = mac.ask(command("java") + ["-version"])
        guard answer.succeeded, let version = answer.text.firstMatch(of: /version "([0-9]+)[^"]*"/), let major = Int(version.1) else {
            return missing(home.map { "JAVA_HOME has no Java that works: \($0)" } ?? "not found")
        }
        guard Accepted.java.contains(major) else { return missing("\(major), but Gradle needs \(Accepted.java.lowerBound) to \(Accepted.java.upperBound)") }
        guard mac.ask(command("javac") + ["-version"]).succeeded else { return missing("\(major), without its compiler: a JDK is needed") }
        return (Item(name: "Java", state: .ready, detail: "\(major)" + (home.map { ", in \($0)" } ?? "")), nil)
    }

    private static func disk(_ mac: Mac) -> Item {
        guard let bytes = mac.freeSpace else { return Item(name: "Disk", state: .advice, detail: "the free space could not be read") }
        // An estimate, for the build alone: it also downloads Android's libraries and keeps what it compiled.
        let free = Double(bytes) / 1e9, needed = 5.0
        let detail = String(format: "%.0f GB free, about %.0f GB needed", locale: Locale(identifier: "en_US_POSIX"), free, needed)
        return free >= needed ? Item(name: "Disk", state: .ready, detail: detail) : Item(name: "Disk", state: .advice, detail: detail, fix: "Free some space first: a full disk stops the build in the middle.")
    }

    // MARK: - Swift for Android

    private static func swiftTools(_ tools: URL?, _ needs: Dependencies) -> [Item] {
        let release = needs.swiftFolder, bundle = needs.bundle
        let folder = tools?.path ?? "~/Library/Developer/SwiftAndroid"
        var items: [Item] = []
        if let tools {
            items.append(exists(tools) ? Item(name: "Swift tools", state: .ready, detail: tools.path) : Item(name: "Swift tools", state: .missing, detail: "\(tools.path) does not exist", fix: "Create this folder, or correct swift.tools in AndroidApp/local.properties (or SWIFT_ANDROID_TOOLS)."))
        } else {
            items.append(Item(name: "Swift tools", state: .missing, detail: "their folder is not known", fix: "Create a folder for the three tools below, \(folder) for example, and write its full path in AndroidApp/local.properties:\nswift.tools=\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Developer/SwiftAndroid"))
        }
        func check(_ part: Part, _ name: String, _ path: String, _ archive: Dependencies.Archive, _ fix: String) -> Bool {
            let isThere = tools.map { exists($0.appending(path: path)) } ?? false
            items.append(Item(name: name, state: isThere ? .ready : .missing, detail: isThere ? "found" : "\(path) is missing", fix: isThere ? "" : "Download:\n\(archive.address)\n\(fix)", part: isThere ? nil : part))
            return isThere
        }
        _ = check(.swift, "Swift \(needs.swift.version) of swift.org", "\(release)/usr/bin/swift", needs.swift, """
            Xcode's Swift does not build for Android. Do not install this one: open it with "pkgutil --expand-full", and put what its Payload folder holds in \(folder)/\(release)
            """)
        let hasNDK = check(.ndk, "Android NDK \(needs.ndk.version)", "\(needs.ndkFolder)/toolchains/llvm/prebuilt/darwin-x86_64", needs.ndk, """
            Unzip it in \(folder)
            """)
        let hasSDK = check(.swiftSDK, "Swift SDK for Android", "\(bundle)/swift-android/swift-sdk.json", needs.swiftSDK, """
            Extract it in \(folder)/sdk
            """)
        // Links to the NDK: they exist but lead nowhere once it has moved. Without the SDK, there is nothing to link yet.
        if hasSDK, let tools {
            let linked = exists(tools.appending(path: "\(bundle)/swift-android/ndk-sysroot/usr/include"))
            items.append(Item(name: "Swift SDK linked to the NDK", state: linked ? .ready : .missing, detail: linked ? "found" : "its links are missing or lead nowhere",
                              fix: linked ? "" : (hasNDK ? "" : "Once the NDK is there:\n") + "ANDROID_NDK_HOME=\"\(folder)/\(needs.ndkFolder)\" \"\(folder)/\(bundle)/swift-android/scripts/setup-android-sdk.sh\"", part: linked ? nil : .link))
        }
        return items
    }

    // MARK: - Android

    private static func androidSDK(_ sdk: URL?, _ accepted: Bool) -> [Item] {
        guard let sdk, exists(sdk) else {
            return [Item(name: "Android SDK", state: .missing, detail: sdk.map { "\($0.path) does not exist" } ?? "its folder is not known", fix: "Install Android Studio, whose first start installs it: https://developer.android.com/studio\nThen write its full path in AndroidApp/local.properties:\nsdk.dir=\(FileManager.default.homeDirectoryForCurrentUser.path)/Library/Android/sdk", part: .android)]
        }
        let manager = "In Android Studio: Settings, Languages & Frameworks, Android SDK"
        // Once its license is accepted, Gradle downloads these two by itself.
        func part(_ name: String, _ paths: [String]) -> Item {
            if paths.contains(where: { exists(sdk.appending(path: $0)) }) { return Item(name: name, state: .ready, detail: "found") }
            return accepted ? Item(name: name, state: .advice, detail: "missing: Gradle will download it", part: .android) : Item(name: name, state: .missing, detail: "missing", fix: "\(manager). Installing it also asks to accept the license.", part: .android)
        }
        let parts = [part("Android platform \(Accepted.api)", ["platforms/android-\(Accepted.api).0/android.jar", "platforms/android-\(Accepted.api)/android.jar"]), part("Android build tools \(Accepted.buildTools)", ["build-tools/\(Accepted.buildTools)/aapt2"])]
        let license = accepted ? Item(name: "Android SDK license", state: .ready, detail: "accepted")
            : Item(name: "Android SDK license", state: parts.allSatisfy { $0.state == .ready } ? .advice : .missing, detail: "not accepted", fix: "\(manager). It asks to accept the license when it installs something.")
        let devices = Devices(sdk: sdk), hasADB = FileManager.default.isExecutableFile(atPath: devices.adb.path)
        let adb = Item(name: "adb", state: hasADB ? .ready : .missing, detail: hasADB ? "found" : "\(devices.adb.path) is missing", fix: hasADB ? "" : "\(manager), SDK Tools, Android SDK Platform-Tools.", part: hasADB ? nil : .android)
        return [Item(name: "Android SDK", state: .ready, detail: sdk.path)] + parts + [license, adb] + (hasADB ? [device(devices)] : [])
    }

    /// The developer accepts it once, and Google's tools write it there.
    private static func isLicenseAccepted(_ sdk: URL) -> Bool { ((try? String(contentsOf: sdk.appending(path: "licenses/android-sdk-license"), encoding: .utf8)) ?? "").contains { !$0.isWhitespace } }

    /// Never "missing": without any, `deploy-android --build-only` still builds.
    private static func device(_ devices: Devices) -> Item {
        let known = (try? devices.connected()) ?? []
        var refused: [String] = []
        for device in known {
            guard device.isReady else { refused.append(device.state == "unauthorized" ? "\(device.name) waits for you to allow USB debugging, on its screen" : "\(device.name) is \(device.state)"); continue }
            let processors = devices.property("ro.product.cpu.abilist", of: device.name), api = Int(devices.property("ro.build.version.sdk", of: device.name)) ?? 0
            if !processors.split(separator: ",").contains("arm64-v8a") { refused.append("\(device.name) has no 64-bit ARM processor"); continue }
            if api < Accepted.oldestAPI { refused.append("\(device.name) is too old: Android API \(api), not \(Accepted.oldestAPI)"); continue }
            return Item(name: "Device", state: .ready, detail: "\(device.name) is ready")
        }
        // On Apple silicon, only ARM emulators run: no need to look at their processor.
        if let emulator = (try? devices.installed())?.first { return Item(name: "Device", state: .ready, detail: (refused + ["the emulator \(emulator) can be started with deploy-android --emulator"]).joined(separator: "; ")) }
        return Item(name: "Device", state: .advice, detail: refused.isEmpty ? "none" : refused.joined(separator: "; "), fix: "Plug in a phone with USB debugging, or create an arm64 emulator in Android Studio.\nWithout one, the app can still be built with deploy-android --build-only.")
    }

    // MARK: - Files

    /// Follows links: one that leads nowhere does not exist.
    private static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }

    /// As Java reads them: spaces around the name do not count, and "\" protects the next character.
    private static func properties(_ file: URL) -> [String: String] {
        let lines = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return Dictionary(lines.filter { !$0.hasPrefix("#") && !$0.hasPrefix("!") }.compactMap { line in
            let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
            return parts.count == 2 ? (parts[0], parts[1].replacing(/\\(.)/) { $0.1 }) : nil
        }, uniquingKeysWith: { $1 })
    }
}
