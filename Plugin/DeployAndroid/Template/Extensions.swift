import Foundation

extension Target {
    /// Un module Swift fait à partir de bibliothèques Kotlin ou Java : « groupe:nom:version », comme dans Gradle. Sans bibliothèque, à partir du Kotlin de l'app.
    ///
    /// SwiftPM n'a pas de place prévue pour cela : elles voyagent dans un réglage que seul `importKotlin` relit.
    static func kotlin(_ name: String, _ libraries: String...) -> Target {
        // Le Swift fabriqué reste caché dans `.build`. SwiftPM refuse un module sans dossier et se plaint d'un dossier vide : un fichier y attend `importKotlin`, qui l'efface.
        let folder = ".build/Generated/\(name)", path = "\(Context.packageDirectory)/\(folder)"
        if (try? FileManager.default.contentsOfDirectory(atPath: path))?.isEmpty ?? true {
            try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            try? "// Remplacé par importKotlin.\n".write(toFile: "\(path)/Attente.swift", atomically: true, encoding: .utf8)
        }
        return .target(name: name, dependencies: (libraries.isEmpty ? [] : ["KotlinImporter"]) + [.product(name: "SalanganeKotlin", package: "Salangane")],
                       path: folder, cSettings: (libraries.isEmpty ? ["app"] : libraries).map { .android("KOTLIN_IMPORT", $0) }, swiftSettings: [.swiftLanguageMode(.v5)])
    }
}

/// L'app elle-même : son identifiant dans le Play Store, le nom sous son icône, sa version et ses permissions (« INTERNET »).
struct AndroidSettings {
    var id: String, name: String, version: String, build: Int, permissions: [String] = []
}

extension Target {
    /// La cible de l'app : comme celle de SwiftPM, avec `androidSettings` en plus.
    ///
    /// `sources` dit quels dossiers de `path` vont sur Android ; les autres (`Apple`…) sont pour Xcode. Le Kotlin est dans `Android/Kotlin`.
    /// Salangane y ajoute ce qui passe devant Foundation sur Android (`UserDefaults`, `Bundle`…).
    static func target(name: String, dependencies: [Dependency] = [], path: String = "Sources", exclude: [String] = [], sources: [String] = ["Common", "Android"], androidSettings app: AndroidSettings) -> Target {
        .target(name: name, dependencies: dependencies, path: path, exclude: exclude, sources: sources, cSettings: [
            .android("ANDROID_ID", app.id), .android("ANDROID_NAME", app.name), .android("ANDROID_VERSION", app.version), .android("ANDROID_BUILD", "\(app.build)"),
        ] + app.permissions.map { .android("ANDROID_PERMISSION", $0) }, plugins: [.plugin(name: "SalanganeOverrides", package: "Salangane")])
    }
}

extension CSetting {
    /// Le seul endroit où SwiftPM laisse passer un texte libre. Réservé à un système qu'on ne vise jamais : le compilateur ne le voit pas.
    static func android(_ key: String, _ value: String) -> CSetting { .define(key, to: value, .when(platforms: [.openbsd])) }
}
