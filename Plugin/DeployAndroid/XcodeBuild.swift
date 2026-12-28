import Foundation

/// What Xcode says about the build, when it runs `android` itself: a target with "Pass build settings in environment".
///
/// Its values win over those of `Package.swift`: the Xcode project is the reference. From a terminal, there are none, and `Package.swift` applies.
struct XcodeBuild {
    private let settings: [String: String]

    /// Nothing outside Xcode: `CONFIGURATION` alone could come from anywhere.
    init?(_ environment: [String: String]) {
        settings = environment.filter { !$0.value.isEmpty }
        guard settings["XCODE_VERSION_ACTUAL"] != nil, settings["CONFIGURATION"] != nil else { return nil }
    }

    /// An app can have configurations of its own: their names are read as Xcode does for Swift packages.
    var isDebug: Bool { ["debug", "development"].contains { settings["CONFIGURATION", default: ""].lowercased().contains($0) } }

    /// "Clean Build Folder" runs the target too.
    var isCleaning: Bool { settings["ACTION"] == "clean" }

    /// For Salangane's Gradle plugin (`SalanganeApp.kt`), under the names it reads: that Xcode builds, then its values. What Xcode does not say is left out.
    func properties() throws -> [String] {
        // Apple accepts "1.2.3" there, Android only a number, up to Google Play's limit.
        if let build = settings["CURRENT_PROJECT_VERSION"], !(1...2_100_000_000).contains(Int(build) ?? 0) {
            throw Failure("CURRENT_PROJECT_VERSION is \"\(build)\" in Xcode: Android wants a whole number, from 1 to 2100000000. The Android target can have its own")
        }
        if let id = settings["PRODUCT_BUNDLE_IDENTIFIER"], !AndroidProject.isIdentifier(id) {
            throw Failure("PRODUCT_BUNDLE_IDENTIFIER is \"\(id)\" in Xcode, which is not an Android identifier: letters, digits and at least one dot, like com.example.app. Without it on the Android target, the one of Package.swift is used")
        }
        return ["-Psalangane.xcode=true"] + [("version", "MARKETING_VERSION"), ("build", "CURRENT_PROJECT_VERSION"), ("name", "INFOPLIST_KEY_CFBundleDisplayName"), ("id", "PRODUCT_BUNDLE_IDENTIFIER")]
            .compactMap { name, setting in settings[setting].map { "-Psalangane.\(name)=\($0)" } }
    }

    /// Without what Xcode chose for Apple's platforms, which SwiftPM and the compilers would follow. The rest does no harm, and what the developer set stays.
    static func cleaned(_ environment: [String: String]) -> [String: String] {
        guard XcodeBuild(environment) != nil else { return environment }
        var cleaned = environment.filter { !["SDKROOT", "TOOLCHAINS", "DEVELOPER_DIR"].contains($0.key) && !$0.key.hasSuffix("_DEPLOYMENT_TARGET") }
        // Xcode puts its own tools first.
        if let developer = environment["DEVELOPER_DIR"], let path = environment["PATH"] {
            let xcode = URL(filePath: developer).deletingLastPathComponent().path + "/"
            cleaned["PATH"] = path.split(separator: ":").filter { !$0.hasPrefix(xcode) }.joined(separator: ":")
        }
        return cleaned
    }
}

/// What `android` builds.
enum BuildKind {
    /// The debug app, installed and opened.
    case normal
    /// The debug app, made ready for the debugger of Xcode, which opens it.
    case debug
    case release

    /// An option wins over the configuration of Xcode.
    init(debug: Bool, release: Bool, buildOnly: Bool, xcode: XcodeBuild?) throws {
        guard !(debug && release) else { throw Failure("Choose only one of --debug and --release") }
        guard !(buildOnly && debug) else { throw Failure("--debug needs a device: it does not go with --build-only") }
        if debug { self = .debug } else if release { self = .release } else if let xcode { self = !xcode.isDebug ? .release : buildOnly ? .normal : .debug } else { self = .normal }
    }

    /// Gradle's name for it.
    var variant: String { self == .release ? "release" : "debug" }
}
