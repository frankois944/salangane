// swift-tools-version: 6.1
import CompilerPluginSupport
import PackageDescription

/// SwiftUI for Android: the Apple modules a screen needs, rebuilt under the same names, and the bridge to Kotlin.
///
/// Only builds for Android (Gradle task `buildSwift`): on Apple devices, screens use the real SwiftUI.
/// At the root of the repository: an app that depends on it also finds `Plugin/Android`, which its command needs.
/// No "unsafe" flag here, or SwiftPM would reject this package as a dependency: they are in that task.
let old: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Salangane",
    // For the macros, which run on the Mac. Without it, SwiftPM targets an old macOS and linking fails (Swift 6.4.4).
    platforms: [.macOS(.v15)],
    products: [
        .library(
            name: "Salangane",
            targets: ["SwiftUI", "SalanganeTexts", "AndroidBridge", "Charts", "UIKit", "CoreGraphics"]
        ),
        // Translated texts alone, for a module without screens. It also needs the `SalanganeOverrides` plugin; its code then only imports Foundation.
        .library(name: "SalanganeTexts", targets: ["SalanganeTexts"]),
        // Call Kotlin and Java, and answer them. Brings `swift-java`, already built, which the app does not have to declare. An app without Kotlin can skip it.
        .library(name: "SalanganeKotlin", targets: ["SalanganeKotlin"]),
        // Separate: with an `os` module, other libraries (`swift-java`) believe they are on an Apple platform and no longer build.
        .library(name: "SalanganeOS", targets: ["os"]),
        // What takes precedence over Foundation, added to the app's module. `androidSettings` asks for it by itself.
        .plugin(name: "SalanganeOverrides", targets: ["SalanganeOverrides"]),
        // The `deploy-android` command, available to every package that depends on this one.
        .plugin(name: "DeployAndroid", targets: ["DeployAndroid"]),
        // The `setup-android` command, which says what `deploy-android` still needs on this Mac.
        .plugin(name: "SetupAndroid", targets: ["SetupAndroid"]),
    ],
    targets: [
        .target(
            name: "CJNI",
            path: "Plugin/Sources/CJNI",
            linkerSettings: [.linkedLibrary("android"), .linkedLibrary("log")]
        ),
        .target(name: "os", path: "Plugin/Sources/os"),
        // `@Entry` and `#Preview`. Builds for the computer, not for Android.
        .macro(name: "EntryMacros", dependencies: ["SwiftSyntaxMac"], path: "Plugin/Sources/EntryMacros"),
        .target(name: "CoreGraphics", path: "Plugin/Sources/CoreGraphics", swiftSettings: old),
        .target(
            name: "SalanganeTexts",
            dependencies: ["CoreGraphics"],
            path: "Plugin/Sources/SalanganeTexts",
            swiftSettings: old
        ),
        .target(
            name: "SwiftUI",
            dependencies: ["CoreGraphics", "SalanganeTexts", "EntryMacros"],
            path: "Plugin/Sources/SwiftUI",
            swiftSettings: old
        ),
        .target(name: "UIKit", dependencies: ["SwiftUI"], path: "Plugin/Sources/UIKit", swiftSettings: old),
        .target(name: "Charts", dependencies: ["SwiftUI"], path: "Plugin/Sources/Charts", swiftSettings: old),
        .target(
            name: "AndroidBridge",
            dependencies: ["CJNI", "CoreGraphics", "SwiftUI"],
            path: "Plugin/Sources/AndroidBridge",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "SalanganeKotlin",
            dependencies: ["SwiftJavaAndroid"],
            path: "Plugin/Sources/SalanganeKotlin",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Built and published by `swift-java.sh`: building them from source took minutes. swift-java's library for Android and its tool for the Mac,
        // then swift-syntax for our macros, at the version swift-java uses.
        .binaryTarget(
            name: "SwiftJavaAndroid",
            url:
                "https://github.com/frankois944/salangane/releases/download/swift-java-0.7.0-swift-6.4.4/SwiftJavaAndroid.artifactbundle.zip",
            checksum: "b7c446e6f93ec2f24a82f13d3557a9cb57316a12ff84f28fc9c4a7e3afc46f5d"
        ),
        .binaryTarget(
            name: "SwiftJavaTool",
            url:
                "https://github.com/frankois944/salangane/releases/download/swift-java-0.7.0-swift-6.4.4/SwiftJavaTool.artifactbundle.zip",
            checksum: "252a926c23cdd5360bcbe48d60918ed91dcf2d4993cd82e17c7a1e5562776418"
        ),
        .binaryTarget(
            name: "SwiftSyntaxMac",
            url:
                "https://github.com/frankois944/salangane/releases/download/swift-java-0.7.0-swift-6.4.4/SwiftSyntaxMac.artifactbundle.zip",
            checksum: "8697b031960ac0fdc5f1a79784f4af7aa861dd50759b1c3f1ce89b80f39fa5a5"
        ),
        .plugin(name: "SalanganeOverrides", capability: .buildTool(), path: "Plugin/AddOverrides"),
        // No permission requested: Gradle needs more than SwiftPM can grant, hence `--disable-sandbox`.
        .plugin(
            name: "DeployAndroid",
            capability: .command(
                intent: .custom(
                    verb: "deploy-android",
                    description: "Builds the Android app with Gradle, installs it and opens it"
                )
            ),
            path: "Plugin/DeployAndroid",
            // The template is code for the `Package.swift` of apps, and the debugger's is for Xcode: not for the plugin.
            exclude: ["Template", "Debugger"]
        ),
        .plugin(
            name: "SetupAndroid",
            capability: .command(
                intent: .custom(
                    verb: "setup-android",
                    description: "Says what this Mac still needs to build for Android"
                )
            ),
            path: "Plugin/SetupAndroid"
        ),
        // For whoever maintains Salangane: not a product, so apps do not see it.
        .plugin(
            name: "TestSalangane",
            capability: .command(
                intent: .custom(
                    verb: "test-salangane",
                    description: "Runs the tests of Salangane, on Android and in the iPhone simulator"
                )
            ),
            path: "Plugin/TestSalangane"
        ),
    ]
)
