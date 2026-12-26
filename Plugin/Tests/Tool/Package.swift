// swift-tools-version: 6.1
import PackageDescription

/// The parts of `android` and `setup` that need no Gradle, tested on the Mac. A package of its own: SwiftPM cannot test a plugin, so its files come here as links.
let package = Package(
    name: "SalanganeTool",
    platforms: [.macOS(.v15)],
    targets: [
        .target(name: "Tool"),
        .testTarget(name: "ToolTests", dependencies: ["Tool"]),
    ]
)
