// swift-tools-version: 6.1
import Foundation
import PackageDescription

/// Toute l'app Android de l'exemple : `swift package --disable-sandbox deploy-android` en tire le projet Gradle, sans rien écrire d'autre.
/// `Sources/Exemple/Commun` est un lien vers le dossier partagé avec Apple.
let package = Package(
    name: "Ecrans",
    products: [.library(name: "Exemple", type: .dynamic, targets: ["Exemple"])],
    dependencies: [
        .package(name: "Salangane", path: "../../Swift"),
        // Le module et l'outil qui importe Kotlin (tâche Gradle `importKotlin`).
        .package(url: "https://github.com/swiftlang/swift-java", exact: "0.7.0"),
    ],
    targets: [
        .target(name: "Exemple", dependencies: ["KotlinImporte", "Firestore", .product(name: "Salangane", package: "Salangane"), .product(name: "SalanganeKotlin", package: "Salangane")], exclude: ["Commun/Localizable.xcstrings", "Kotlin"],
                cSettings: .android(id: "io.github.frankois944.salangane.exemple", name: "Exemple Salangane", version: "0.1", build: 1)),
        // Le Kotlin de l'app, dans `Sources/Exemple/Kotlin`.
        .kotlin("KotlinImporte"),
        // Une bibliothèque Android et toute son API, en une ligne.
        .kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"),
    ]
)

extension Target {
    /// Un module Swift fait à partir de bibliothèques Kotlin ou Java : « groupe:nom:version », comme dans Gradle. Sans bibliothèque, à partir du Kotlin de l'app.
    ///
    /// SwiftPM n'a pas de place prévue pour cela : elles voyagent dans un réglage du C, sans effet ici, que `importKotlin` relit.
    static func kotlin(_ name: String, _ libraries: String...) -> Target {
        // Le Swift fabriqué reste caché dans `.build`. SwiftPM refuse un module sans dossier, et le sien se remplit plus tard.
        let folder = ".build/Generated/\(name)"
        try? FileManager.default.createDirectory(atPath: "\(Context.packageDirectory)/\(folder)", withIntermediateDirectories: true)
        return .target(name: name, dependencies: (libraries.isEmpty ? [] : ["KotlinImporte"]) + [.product(name: "SwiftJavaStatic", package: "swift-java"), .product(name: "JavaUtil", package: "swift-java"), .product(name: "SalanganeKotlin", package: "Salangane")],
                       path: folder, cSettings: (libraries.isEmpty ? ["app"] : libraries).map { .define("KOTLIN_IMPORT", to: $0) }, swiftSettings: [.swiftLanguageMode(.v5)])
    }
}

extension [CSetting] {
    /// L'app elle-même : son identifiant dans le Play Store, le nom sous son icône, sa version et ses permissions (« INTERNET »).
    static func android(id: String, name: String, version: String, build: Int, permissions: [String] = []) -> [CSetting] {
        // Le compilateur lit ces réglages : une apostrophe dans le nom le gênerait, d'où le codage.
        [.define("ANDROID_ID", to: id), .define("ANDROID_NAME", to: name.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!), .define("ANDROID_VERSION", to: version), .define("ANDROID_BUILD", to: "\(build)")] + permissions.map { .define("ANDROID_PERMISSION", to: $0) }
    }
}
