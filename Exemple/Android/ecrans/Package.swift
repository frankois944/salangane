// swift-tools-version: 6.1
import Foundation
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
        .target(name: "Exemple", dependencies: ["KotlinImporte", "Firestore", .product(name: "Salangane", package: "Salangane"), .product(name: "SalanganeKotlin", package: "Salangane")], exclude: ["Commun/Localizable.xcstrings"]),
        // Du Swift fabriqué par `importKotlin` à partir des classes de `swift-java.config`.
        .target(name: "KotlinImporte", dependencies: [.product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java")],
                exclude: ["swift-java.config"], swiftSettings: [.swiftLanguageMode(.v5)]),
        // Une bibliothèque Android et toute son API, en une ligne.
        .kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"),
    ]
)

extension Target {
    /// Un module Swift fait à partir de bibliothèques Kotlin ou Java : « groupe:nom:version », comme dans Gradle, qui les ajoute à l'app.
    ///
    /// SwiftPM n'a pas de place prévue pour cela : elles voyagent dans un réglage du C, sans effet ici, que `importKotlin` relit.
    static func kotlin(_ name: String, _ libraries: String...) -> Target {
        // SwiftPM refuse un module sans dossier, et le sien se remplit plus tard. Possible seulement avec `--disable-sandbox`.
        try? FileManager.default.createDirectory(atPath: "\(Context.packageDirectory)/Sources/\(name)", withIntermediateDirectories: true)
        return .target(name: name, dependencies: ["KotlinImporte", .product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java"), .product(name: "SalanganeKotlin", package: "Salangane")],
                cSettings: libraries.map { .define("KOTLIN_IMPORT", to: $0) }, swiftSettings: [.swiftLanguageMode(.v5)])
    }
}
