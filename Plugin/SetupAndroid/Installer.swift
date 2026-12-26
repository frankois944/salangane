import Foundation

/// Downloads and puts in place what `Checkup` found missing. What is already there is never replaced.
struct Installer {
    let package: URL, checkup: Checkup
    private let say: (String) -> Void

    private var places: Places { checkup.places }
    private var home: URL { places.home }
    /// Where Android Studio puts it, unless the developer chose.
    var sdk: URL { folders[.android] ?? places.androidSDK }
    /// The folders the developer chose, instead of the usual ones.
    var folders: [Checkup.Part: URL] = [:]

    /// What to install: everything that is missing, unless `choose` asked.
    var parts: Set<Checkup.Part>

    init(package: URL, checkup: Checkup, say: @escaping (String) -> Void = { print($0); fflush(nil) }) {
        (self.package, self.checkup, self.say, parts) = (package, checkup, say, checkup.installable)
    }

    private var needs: Dependencies { checkup.needs }
    /// Google's license covers the NDK too. Once accepted on this Mac, it is not asked again.
    var needsLicense: Bool { !checkup.isLicenseAccepted && !parts.isDisjoint(with: Self.licensed) }
    private static let licensed: Set<Checkup.Part> = [.ndk, .android]
    private var hasInstaller: Bool { FileManager.default.isExecutableFile(atPath: sdk.appending(path: "cmdline-tools/latest/bin/sdkmanager").path) }
    // The NDK goes in the Android SDK: it is asked after it.
    private var names: [(part: Checkup.Part, name: String)] {
        [(.swift, "Swift \(needs.swift.version)"), (.swiftSDK, "Swift SDK for Android"), (.java, "Java \(needs.javaVersion)"), (.android, "Android SDK"), (.ndk, "Android NDK \(needs.ndk.version)"), (.link, "links between the Swift SDK and the NDK")]
    }

    /// One question for each thing that is missing, and only what is agreed to stays.
    mutating func choose(_ ask: (_ question: String, _ canMove: Bool) -> Terminal.Answer) {
        let missing = parts
        parts = []
        for (part, name) in names where missing.contains(part) {
            // With a new NDK, the links are made anyway.
            if part == .link, missing.contains(.ndk) { continue }
            // Google's installer is written in Java.
            if part == .android, missing.contains(.java), !parts.contains(.java) { say("The Android SDK is skipped: its installer needs Java"); continue }
            if part == .link { if ask("Make the \(name)?", false) == .yes { parts.insert(part) }; continue }
            // macOS and Gradle only find Java in its usual folder, and an Android SDK that is already there stays where it is.
            switch ask("Install \(name) in \(folder(of: part).path)?", part != .java && !(part == .android && checkup.sdk != nil)) {
            case .yes: parts.insert(part)
            case .folder(let folder): parts.insert(part); folders[part] = folder
            case .no: break
            }
        }
        if needsLicense, ask("The NDK and the Android SDK are under Google's license: \(Accepted.license)\nDo you accept it?", false) != .yes {
            parts.subtract(Self.licensed)
            say("Without the license, the NDK and the Android SDK are skipped")
        }
    }

    /// What is about to be downloaded, said before starting.
    var plan: String {
        "To install:\n" + names.filter { parts.contains($0.part) }.map { "  \($0.name), in \(folder(of: $0.part).path)" }.joined(separator: "\n")
    }

    /// Where a part goes: the usual folder of its own installer, or the one the developer chose.
    private func folder(of part: Checkup.Part) -> URL {
        if let folder = folders[part] { return folder }
        return switch part {
        case .swift, .swiftSDK: places.toolchains
        case .ndk: sdk.appending(path: "ndk", directoryHint: .isDirectory)
        case .link: bundle
        // macOS looks for Java there, without any setting.
        case .java: home.appending(path: "Library/Java/JavaVirtualMachines", directoryHint: .isDirectory)
        case .android: sdk
        }
    }

    func run() throws {
        if parts.contains(.swift) { try install("Swift \(needs.swift.version)", needs.swift, at: folder(of: .swift).appending(path: "\(needs.swiftFolder).xctoolchain")) }
        var ndk = places.ndk
        // In the Android SDK, under its full version, as Google's tools do: only the NDK itself says it.
        if parts.contains(.ndk) { ndk = try install("Android NDK \(needs.ndk.version)", needs.ndk, at: folder(of: .ndk).appending(path: needs.ndkFolder)) { folders[.ndk] == nil ? Places.property("Pkg.Revision", ofNDK: $0) : nil } }
        if parts.contains(.swiftSDK) { try install("Swift SDK for Android", needs.swiftSDK, at: bundle) }
        // One of the two may have been refused.
        if !parts.isDisjoint(with: [.ndk, .swiftSDK, .link]), let ndk, Places.exists(bundle) {
            // Comes with the Swift SDK: it only makes links.
            try call([bundle.appending(path: "swift-android/scripts/setup-android-sdk.sh").path], adding: ["ANDROID_NDK_HOME": ndk.path])
            say("The Swift SDK is linked to the NDK")
        }
        var java = checkup.otherJava
        if parts.contains(.java) {
            let folder = folder(of: .java).appending(path: "temurin-\(needs.javaVersion).jdk", directoryHint: .isDirectory)
            try install("Java \(needs.javaVersion)", needs.java, at: folder)
            java = folder.appending(path: "Contents/Home").path
        }
        if parts.contains(.android) { try installAndroid(java) }
        try writeLocalProperties()
    }

    /// The one already there, or where the new one goes.
    private var bundle: URL { places.swiftSDK ?? (folders[.swiftSDK] ?? places.toolchains).appending(path: needs.bundle) }

    private func installAndroid(_ java: String?) throws {
        if !hasInstaller { try install("Android command line tools", needs.androidTools, at: sdk.appending(path: "cmdline-tools/latest")) }
        say("Installing the Android SDK")
        // It asks to accept the license, which the developer already did here.
        try call([sdk.appending(path: "cmdline-tools/latest/bin/sdkmanager").path, "--sdk_root=\(sdk.path)", "platform-tools", "platforms;android-\(Accepted.api).0", "build-tools;\(Accepted.buildTools)"],
                 adding: java.map { ["JAVA_HOME": $0] } ?? [:], input: String(repeating: "y\n", count: 50))
    }

    // MARK: - One file

    /// Opened on the side, then moved in one go: stopped halfway, nothing looks installed.
    /// `rename`: the name of the folder, when only what is inside says it.
    @discardableResult
    private func install(_ name: String, _ archive: Dependencies.Archive, at planned: URL, rename: (URL) -> String? = { _ in nil }) throws -> URL {
        let files = FileManager.default, parent = planned.deletingLastPathComponent()
        func checkIsFree(_ folder: URL) throws { if files.fileExists(atPath: folder.path) { throw Failure("\(folder.path) is already there, but incomplete: move it away, then run this command again") } }
        try checkIsFree(planned)
        let file = try download(name, archive)
        say("Opening \(name)")
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let trial = parent.appending(path: ".salangane-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? files.removeItem(at: trial) }
        // `pkgutil` wants to create the folder itself.
        if file.pathExtension != "pkg" { try files.createDirectory(at: trial, withIntermediateDirectories: false) }
        switch file.pathExtension {
        case "pkg": try call(["/usr/sbin/pkgutil", "--expand-full", file.path, trial.path])
        case "zip": try call(["/usr/bin/ditto", "-xk", file.path, trial.path])
        default: try call(["/usr/bin/tar", "-xf", file.path, "-C", trial.path])
        }
        let content = try files.contentsOfDirectory(at: trial, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
        // A package holds others, each with its files in "Payload". The other archives hold a single folder.
        let found = file.pathExtension == "pkg" ? content.map { $0.appending(path: "Payload") }.first { files.fileExists(atPath: $0.path) } : content.first
        guard let found else { throw Failure("\(file.lastPathComponent) does not hold what was expected") }
        let destination = rename(found).map { parent.appending(path: $0) } ?? planned
        try checkIsFree(destination)
        try files.moveItem(at: found, to: destination)
        try files.removeItem(at: file)
        try? files.removeItem(at: trial)
        // Only when it is empty: another file may be waiting there.
        if try files.contentsOfDirectory(atPath: downloads.path).isEmpty { try files.removeItem(at: downloads) }
        say("Installed \(name)")
        return destination
    }

    /// macOS may empty it: a download that stopped is only worth a while.
    private var downloads: URL { home.appending(path: "Library/Caches/Salangane/downloads", directoryHint: .isDirectory) }

    /// Goes on where the last try stopped, and only returns a file whose checksum is right.
    private func download(_ name: String, _ archive: Dependencies.Archive) throws -> URL {
        guard let address = URL(string: archive.address) else { throw Failure("\(archive.address) is not an address") }
        let files = FileManager.default, file = downloads.appending(path: address.lastPathComponent)
        try files.createDirectory(at: downloads, withIntermediateDirectories: true)
        // The usual SHA-256, or the shorter SHA-1: Google publishes nothing else.
        func isRight() -> Bool { Checkup.Mac.start(["/usr/bin/shasum", "-a", archive.checksum.count == 40 ? "1" : "256", file.path]).text.hasPrefix(archive.checksum + " ") }
        if files.fileExists(atPath: file.path), isRight() { return file }

        say("Downloading \(name)")
        let process = Process(), errors = Pipe()
        (process.executableURL, process.standardError) = (URL(filePath: "/usr/bin/curl"), errors)
        // Without "--retry": `curl` would then say that all is well after an error.
        process.arguments = ["--fail", "--location", "--silent", "--show-error", "--continue-at", "-", "--output", file.path, archive.address]
        try process.run()
        var shown: Int64 = 0
        while process.isRunning {
            Thread.sleep(forTimeInterval: 0.2)
            // A sign of life, for the long ones.
            let size = ((try? files.attributesOfItem(atPath: file.path))?[.size] as? Int64) ?? 0
            if size / 200_000_000 > shown { shown = size / 200_000_000; say("  \(shown * 200) MB") }
        }
        let reason = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else { throw Failure("\(name) could not be downloaded. Run this command again to go on from there.\n\(reason)") }
        guard isRight() else {
            try files.removeItem(at: file)
            throw Failure("\(file.lastPathComponent) is not the expected file: its checksum is wrong. It was deleted, and not opened.")
        }
        return file
    }

    // MARK: - The rest

    /// Says where the Android SDK is, and the folders the developer chose: the rest is found without it. The other lines stay.
    private func writeLocalProperties() throws {
        var added: [(key: String, value: String)] = []
        if checkup.sdk == nil, !parts.isDisjoint(with: [.android, .ndk]) { added.append(("sdk.dir", sdk.path)) }
        let known = Set(places.chosen.map(\.standardizedFileURL.path))
        var chosen = [Checkup.Part.swift, .swiftSDK, .ndk].filter(parts.contains).compactMap { folders[$0]?.path }.filter { !known.contains($0) }
        let file = package.appending(path: "AndroidApp/local.properties")
        if !chosen.isEmpty {
            if let before = Checkup.properties(file)["swift.tools"], !before.isEmpty { chosen.insert(before, at: 0) }
            added.append(("swift.tools", chosen.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }.joined(separator: ":")))
        }
        if added.isEmpty { return }
        // Without a value, the key is there for nothing.
        let kept = ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).map(String.init).filter { line in !added.contains { line.prefix { $0 != "=" }.trimmingCharacters(in: .whitespaces) == $0.key } }
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try ((kept + added.map { "\($0.key)=\($0.value.replacing("\\", with: "\\\\"))" }).joined(separator: "\n") + "\n").write(to: file, atomically: true, encoding: .utf8)
        say("AndroidApp/local.properties says where they are")
    }

    @discardableResult
    private func call(_ command: [String], adding: [String: String] = [:], input: String = "") throws -> String {
        let answer = Checkup.Mac.start(command, adding: adding, input: input)
        guard answer.succeeded else { throw Failure("\(URL(filePath: command[0]).lastPathComponent) failed:\n\(answer.text.split(whereSeparator: \.isNewline).suffix(8).joined(separator: "\n"))") }
        return answer.text
    }
}
