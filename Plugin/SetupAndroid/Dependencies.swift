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
    // Their places in the folder of the tools: Gradle looks for the same.
    var swiftFolder: String { "swift-\(swift.version)-RELEASE" }
    var ndkFolder: String { "android-ndk-\(ndk.version)" }
    var bundle: String { "sdk/swift-\(swiftSDK.version)-RELEASE_android.artifactbundle" }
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
