// swift-tools-version: 6.1
import PackageDescription

/// Les écrans de l'exemple, pour Android. `Sources/Exemple/Commun` est un lien vers le dossier partagé avec Apple.
let package = Package(
    name: "Ecrans",
    products: [.library(name: "Exemple", type: .dynamic, targets: ["Exemple"])],
    dependencies: [
        .package(name: "Salangane", path: "../../../Swift"),
        // Le module et l'outil qui importe Kotlin (tâche Gradle `importKotlin`).
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
    ],
    targets: [
        .target(name: "Exemple", dependencies: ["KotlinImporte", .product(name: "Salangane", package: "Salangane"), .product(name: "SalanganeKotlin", package: "Salangane")], exclude: ["Commun/Localizable.xcstrings"]),
        // Du Swift fabriqué par `importKotlin` à partir des classes de `swift-java.config`.
        .target(name: "KotlinImporte", dependencies: [.product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java")],
                exclude: ["swift-java.config"], swiftSettings: [.swiftLanguageMode(.v5)]),
    ]
)
