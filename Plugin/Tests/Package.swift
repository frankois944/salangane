// swift-tools-version: 6.1
import PackageDescription

/// The tests of the plugin, started by `swift package --disable-sandbox test-salangane`, from the root of the repository.
///
/// `Common` runs twice: against Apple's SwiftUI in the iPhone simulator, then against ours on Android. An expected value that is wrong fails on Apple's side.
/// `Engine` looks inside our own modules: only on Android. They cannot be built for a Mac, where Foundation needs the real `CoreGraphics`.
let forAndroid = Context.environment["SALANGANE_TESTS"] == "android"
let ours: [Target.Dependency] = forAndroid ? [.product(name: "Salangane", package: "Salangane")] : []

/// Tests need the shared Swift libraries, the only ones that come with `Testing`; the app has the static ones, where ICU is already included.
let libraries: [LinkerSetting] = forAndroid ? [.linkedLibrary("_FoundationICU")] : []

let package = Package(
    name: "SalanganeTests",
    defaultLocalization: "en",
    platforms: [.iOS(.v17), .macOS(.v15)],
    dependencies: forAndroid ? [.package(name: "Salangane", path: "../..")] : [],
    targets: [
        .testTarget(
            name: "CommonTests",
            dependencies: ours,
            path: "Common",
            exclude: forAndroid ? ["Resources"] : [],
            resources: forAndroid ? [] : [.process("Resources")],
            swiftSettings: [.swiftLanguageMode(.v5)],
            linkerSettings: libraries
        )
    ]
        + (forAndroid
            ? [
                .testTarget(
                    name: "EngineTests",
                    dependencies: ours,
                    path: "Engine",
                    swiftSettings: [.swiftLanguageMode(.v5)],
                    linkerSettings: libraries
                )
            ] : [])
)
