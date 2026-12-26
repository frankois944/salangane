import Foundation

/// `Plugin/dependencies.json`: the tools to download for the Android build. For a new version, that file is the only one to change.
struct Dependencies: Decodable {
    struct Archive: Decodable {
        let version: String, url: String, checksum: String
        /// "{version}" stands for the version, so that it is only written once.
        var address: String { url.replacing("{version}", with: version) }
    }
    var swift: Archive, swiftSDK: Archive, ndk: Archive, java: Archive, androidTools: Archive

    /// `salangane`: its folder, where the file is.
    init(salangane: URL) throws { self = try JSONDecoder().decode(Self.self, from: Data(contentsOf: salangane.appending(path: "Plugin/dependencies.json"))) }

    /// "21", as macOS names it.
    var javaVersion: String { String(java.version.prefix { $0 != "." }) }
    // The names their authors give them: Gradle looks for the same.
    var swiftFolder: String { "swift-\(swift.version)-RELEASE" }
    var ndkFolder: String { "android-ndk-\(ndk.version)" }
    var bundle: String { "swift-\(swiftSDK.version)-RELEASE_android.artifactbundle" }
}

/// Where the tools are: first where their own installers put them, then in the folders the developer chose. Only the version we need counts.
/// `Places.kt` does the same for Gradle, and `swift-java.sh` for itself: change them together.
struct Places {
    let needs: Dependencies, home: URL
    /// The folders the developer chose: `SWIFT_ANDROID_TOOLS`, then `swift.tools` in `local.properties`. Each can hold several, separated by ":".
    let chosen: [URL]
    /// The Android SDK.
    let sdk: URL?
    private let environment: [String: String]

    init(_ needs: Dependencies, chosen: [String], sdk: URL?, environment: [String: String], home: URL) {
        (self.needs, self.sdk, self.environment, self.home) = (needs, sdk, environment, home)
        self.chosen = ([Self.variable("SWIFT_ANDROID_TOOLS", environment)] + chosen).compactMap { $0 }.flatMap { $0.split(separator: ":") }.map { URL(filePath: String($0), directoryHint: .isDirectory) }
    }

    /// Empty, it is as if it was not there.
    static func variable(_ name: String, _ environment: [String: String]) -> String? { environment[name].flatMap { $0.isEmpty ? nil : $0 } }

    /// Swiftly's, where Xcode looks too. The Swift SDK goes there as well, next to the Swift it belongs to.
    var toolchains: URL { Self.variable("SWIFTLY_TOOLCHAINS_DIR", environment).map { URL(filePath: $0, directoryHint: .isDirectory) } ?? home.appending(path: "Library/Developer/Toolchains", directoryHint: .isDirectory) }
    /// The Android SDK, or where Android Studio would put it. Its `ndk` folder holds the NDKs, each under its full version.
    var androidSDK: URL { sdk ?? home.appending(path: "Library/Android/sdk", directoryHint: .isDirectory) }
    /// SwiftPM's, where `swift sdk install` puts a Swift SDK. Only looked at.
    private var bundles: URL { home.appending(path: "Library/org.swift.swiftpm/swift-sdks", directoryHint: .isDirectory) }

    var swift: URL? { ([toolchains] + chosen).flatMap { [$0.appending(path: "\(needs.swiftFolder).xctoolchain"), $0.appending(path: needs.swiftFolder)] }.first { Self.exists($0.appending(path: "usr/bin/swift")) } }
    var swiftSDK: URL? { ([toolchains, bundles] + chosen.flatMap { [$0, $0.appending(path: "sdk")] }).map { $0.appending(path: needs.bundle) }.first { Self.exists($0.appending(path: "swift-android/swift-sdk.json")) } }
    var ndk: URL? {
        let folder = sdk?.appending(path: "ndk"), versions = folder.flatMap { try? FileManager.default.contentsOfDirectory(atPath: $0.path) } ?? []
        return (Self.ndkVariables.compactMap { Self.variable($0, environment) }.map { URL(filePath: $0) } + versions.sorted().compactMap { folder?.appending(path: $0) } + chosen.map { $0.appending(path: needs.ndkFolder) }).first { refusal(ofNDK: $0) == nil }
    }

    /// The variables that point to an NDK we cannot use, and why.
    var refusedVariables: [(name: String, reason: String)] {
        Self.ndkVariables.compactMap { name in Self.variable(name, environment).flatMap { path in refusal(ofNDK: URL(filePath: path)).map { (name, "\(path) \($0)") } } }
    }
    private static let ndkVariables = ["ANDROID_NDK_HOME", "ANDROID_NDK_ROOT"]

    private func refusal(ofNDK folder: URL) -> String? {
        guard Self.exists(folder) else { return "does not exist" }
        guard let version = Self.property("Pkg.ReleaseName", ofNDK: folder) ?? Self.property("Pkg.Revision", ofNDK: folder) else { return "is not an NDK" }
        guard version == needs.ndk.version else { return "is the NDK \(version), not \(needs.ndk.version)" }
        return Self.exists(folder.appending(path: "toolchains/llvm/prebuilt/darwin-x86_64")) ? nil : "is incomplete"
    }

    /// "Pkg.ReleaseName = r30"
    static func property(_ key: String, ofNDK folder: URL) -> String? {
        let lines = ((try? String(contentsOf: folder.appending(path: "source.properties"), encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).map { $0.split(separator: "=", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) } }
        return lines.first { $0.first == key && $0.count == 2 }?[1]
    }

    /// Follows links: one that leads nowhere does not exist.
    static func exists(_ file: URL) -> Bool { FileManager.default.fileExists(atPath: file.path) }
}

/// What the rest of the build accepts. It follows Gradle and Xcode, not what is downloaded: a test compares it with them.
enum Accepted {
    /// Those of `SalanganeApp.kt`.
    static let api = 37, oldestAPI = 24
    /// The one the Android plugin of Gradle takes when a project names none.
    static let buildTools = "36.0.0"
    /// What Gradle 9.8.2 runs on: https://docs.gradle.org/9.8.2/userguide/compatibility.html
    static let java = 17...27
    /// The first Xcode that opens a project in JSON (`project.xcproj`).
    static let xcodeForJSON = 27
    static let license = "https://developer.android.com/studio/terms"
}
