// swift-tools-version: 6.1
import PackageDescription

/// SwiftUI pour Android : les modules d'Apple dont un écran a besoin, refaits sous le même nom, et le passage vers Kotlin.
///
/// Ne se compile que pour Android (`construire.sh`) : sur les appareils d'Apple, les écrans prennent le vrai SwiftUI.
/// Aucune option « unsafe » ici, sinon SwiftPM refuserait ce paquet comme dépendance : elles sont dans `construire.sh`.
let old: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Salangane",
    products: [
        .library(name: "Salangane", targets: ["SwiftUI", "PontAndroid", "Charts", "UIKit", "CoreGraphics"]),
        // Appeler du Kotlin et du Java, et leur répondre. Une app sans Kotlin s'en passe.
        .library(name: "SalanganeKotlin", targets: ["SalanganeKotlin"]),
        // À part : avec un module `os`, d'autres bibliothèques (`swift-java`) se croient chez Apple et ne compilent plus.
        .library(name: "SalanganeOS", targets: ["os"]),
    ],
    dependencies: [.package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0")],
    targets: [
        .target(name: "CJNI", linkerSettings: [.linkedLibrary("android"), .linkedLibrary("log")]),
        .target(name: "os"),
        .target(name: "CoreGraphics", swiftSettings: old),
        .target(name: "SwiftUI", dependencies: ["CoreGraphics"], swiftSettings: old),
        .target(name: "UIKit", dependencies: ["SwiftUI"], swiftSettings: old),
        .target(name: "Charts", dependencies: ["SwiftUI"], swiftSettings: old),
        .target(name: "PontAndroid", dependencies: ["CJNI", "CoreGraphics", "SwiftUI"], swiftSettings: [.swiftLanguageMode(.v6)]),
        .target(name: "SalanganeKotlin", dependencies: [.product(name: "SwiftJavaStatic", package: "swift-java")], swiftSettings: [.swiftLanguageMode(.v6)]),
    ]
)
