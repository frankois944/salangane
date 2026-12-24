// swift-tools-version: 6.1
import CompilerPluginSupport
import PackageDescription

/// SwiftUI pour Android : les modules d'Apple dont un écran a besoin, refaits sous le même nom, et le passage vers Kotlin.
///
/// Ne se compile que pour Android (tâche Gradle `buildSwift`) : sur les appareils d'Apple, les écrans prennent le vrai SwiftUI.
/// À la racine du dépôt : une app qui en dépend trouve aussi `Plugin/Android`, dont la commande a besoin.
/// Aucune option « unsafe » ici, sinon SwiftPM refuserait ce paquet comme dépendance : elles sont dans cette tâche.
let old: [SwiftSetting] = [.swiftLanguageMode(.v5)]

let package = Package(
    name: "Salangane",
    // Pour les macros, qui tournent sur le Mac. Sans cela, SwiftPM vise un vieux macOS et l'édition des liens échoue (Swift 6.4.4).
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "Salangane", targets: ["SwiftUI", "PontAndroid", "Charts", "UIKit", "CoreGraphics"]),
        // Appeler du Kotlin et du Java, et leur répondre. Apporte `swift-java`, que l'app n'a pas à déclarer. Une app sans Kotlin s'en passe.
        .library(name: "SalanganeKotlin", targets: ["SalanganeKotlin"]),
        // À part : avec un module `os`, d'autres bibliothèques (`swift-java`) se croient chez Apple et ne compilent plus.
        .library(name: "SalanganeOS", targets: ["os"]),
        // Ce qui passe devant Foundation, ajouté au module de l'app. `androidSettings` le demande tout seul.
        .plugin(name: "SalanganeOverrides", targets: ["SalanganeOverrides"]),
        // La commande `deploy-android`, offerte à tout paquet qui dépend de celui-ci.
        .plugin(name: "DeployAndroid", targets: ["DeployAndroid"]),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
        // La même que `swift-java`, qui l'apporte déjà.
        .package(url: "https://github.com/swiftlang/swift-syntax", from: "603.0.0"),
    ],
    targets: [
        .target(name: "CJNI", path: "Plugin/Sources/CJNI", linkerSettings: [.linkedLibrary("android"), .linkedLibrary("log")]),
        .target(name: "os", path: "Plugin/Sources/os"),
        // `@Entry` et `#Preview`. Se compile pour l'ordinateur, pas pour Android.
        .macro(name: "EntryMacros", dependencies: [.product(name: "SwiftSyntaxMacros", package: "swift-syntax"), .product(name: "SwiftCompilerPlugin", package: "swift-syntax")], path: "Plugin/Sources/EntryMacros"),
        .target(name: "CoreGraphics", path: "Plugin/Sources/CoreGraphics", swiftSettings: old),
        .target(name: "SwiftUI", dependencies: ["CoreGraphics", "EntryMacros"], path: "Plugin/Sources/SwiftUI", swiftSettings: old),
        .target(name: "UIKit", dependencies: ["SwiftUI"], path: "Plugin/Sources/UIKit", swiftSettings: old),
        .target(name: "Charts", dependencies: ["SwiftUI"], path: "Plugin/Sources/Charts", swiftSettings: old),
        .target(name: "PontAndroid", dependencies: ["CJNI", "CoreGraphics", "SwiftUI"], path: "Plugin/Sources/PontAndroid", swiftSettings: [.swiftLanguageMode(.v6)]),
        .target(name: "SalanganeKotlin", dependencies: [.product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java")], path: "Plugin/Sources/SalanganeKotlin", swiftSettings: [.swiftLanguageMode(.v6)]),
        .plugin(name: "SalanganeOverrides", capability: .buildTool(), path: "Plugin/AddOverrides"),
        // Aucune permission demandée : Gradle a besoin de plus que ce que SwiftPM sait accorder, d'où `--disable-sandbox`.
        .plugin(name: "DeployAndroid", capability: .command(intent: .custom(verb: "deploy-android", description: "Compile l'app Android avec Gradle, l'installe et l'ouvre")), path: "Plugin/DeployAndroid",
                // Le modèle est du code pour le `Package.swift` des apps, pas pour le plugin.
                exclude: ["Template"]),
    ]
)
