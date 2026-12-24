import Foundation

/// Le projet Gradle de l'app, écrit d'après `Package.swift` dans `.build/gradle`. Personne n'a à le modifier : il est refait à chaque fois.
struct AndroidProject {
    private let package: URL, salangane: URL, kotlin: URL
    private let library: String, id: String, name: String, version: String, build: String, permissions: [String]

    /// `description` est la réponse de `swift package dump-package` : les plugins, eux, ne voient pas les réglages d'une cible.
    init(package: URL, salangane: URL, description: String) throws {
        struct Manifest: Decodable {
            struct Product: Decodable { struct Kind: Decodable { let library: [String]? }; let name: String, targets: [String], type: Kind }
            struct Target: Decodable {
                struct Setting: Decodable { struct Kind: Decodable { struct Define: Decodable { let _0: String }; let define: Define? }; let kind: Kind }
                let name: String, path: String?, settings: [Setting]
            }
            let products: [Product], targets: [Target]
        }
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(description.utf8))
        guard let product = manifest.products.first(where: { $0.type.library == ["dynamic"] }) else { throw Failure("Package.swift n'a pas de bibliothèque de type .dynamic : c'est elle qu'Android ouvre") }
        let library = product.name, app = manifest.targets.first { product.targets.contains($0.name) }
        let defines = manifest.targets.flatMap(\.settings).compactMap(\.kind.define?._0)
        func values(_ key: String) -> [String] { defines.filter { $0.hasPrefix("ANDROID_\(key)=") }.map { String($0.dropFirst("ANDROID_\(key)=".count)) } }
        guard let id = values("ID").first else { throw Failure("Package.swift ne décrit pas l'app Android : ajouter à la cible « \(library) »\n\n    androidSettings: .init(id: \"com.exemple.app\", name: \"Mon app\", version: \"1.0\", build: 1)") }
        // Android refuse les autres, avec une erreur qui ne dit pas d'où elle vient.
        guard id.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+/) != nil else { throw Failure("« \(id) » n'est pas un identifiant Android : des lettres, des chiffres et au moins un point, comme com.exemple.app") }
        (self.package, self.salangane, self.library, self.id) = (package, salangane, library, id)
        let sources = package.appending(path: app?.path ?? "Sources/\(library)")
        kotlin = sources.appending(path: "Android/Kotlin")
        // Son ancienne place : sans ce message, le Kotlin de l'app serait oublié sans un mot.
        if FileManager.default.fileExists(atPath: sources.appending(path: "Kotlin").path), !FileManager.default.fileExists(atPath: kotlin.path) {
            throw Failure("Le Kotlin de l'app va maintenant dans le dossier Android : déplacer \(sources.path)/Kotlin dans \(sources.path)/Android")
        }
        (name, version, build, permissions) = (values("NAME").first ?? library, values("VERSION").first ?? "1.0", values("BUILD").first ?? "1", values("PERMISSION"))
    }

    /// Écrit le projet, et rend son dossier.
    func write() throws -> URL {
        let project = package.appending(path: ".build/gradle", directoryHint: .isDirectory)
        func put(_ path: String, _ text: String?) throws {
            let file = project.appending(path: path)
            guard let text else { try? FileManager.default.removeItem(at: file); return }
            // Un fichier réécrit à l'identique ferait recommencer Gradle.
            if (try? String(contentsOf: file, encoding: .utf8)) == text { return }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        }
        try put("settings.gradle.kts", """
            pluginManagement {
                includeBuild(\(quoted(salangane.appending(path: "Plugin/Android/Gradle").path)))
                repositories { google(); mavenCentral(); gradlePluginPortal() }
            }
            plugins { id("io.github.frankois944.salangane.settings") }
            rootProject.name = \(quoted(library))
            include(":app")

            """)
        try put("gradle.properties", """
            org.gradle.jvmargs=-Xmx3g
            org.gradle.configuration-cache=true
            android.useAndroidX=true
            salangane.paquet=\(package.path)

            """)
        // Propre à chaque machine, à côté de `Package.swift` et hors du dépôt.
        try put("local.properties", try? String(contentsOf: package.appending(path: "local.properties"), encoding: .utf8))
        try put("app/build.gradle.kts", """
            plugins { id("io.github.frankois944.salangane") }

            android {
                namespace = \(quoted(id))
                defaultConfig {
                    applicationId = \(quoted(id))
                    versionCode = \(build)
                    versionName = \(quoted(version))
                }
            }

            """)
        try put("app/src/main/AndroidManifest.xml", """
            <?xml version="1.0" encoding="utf-8"?>
            <manifest xmlns:android="http://schemas.android.com/apk/res/android">
            \(permissions.map { "    <uses-permission android:name=\"\(escaped($0.contains(".") ? $0 : "android.permission.\($0)"))\" />\n" }.joined())    <application
                    android:allowBackup="false"
                    android:label="@string/salangane_nom"
                    android:theme="@style/Salangane">
                    <!-- Swift suit lui-même ces changements : sans configChanges, Android referait la page. -->
                    <activity
                        android:name=".MainActivity"
                        android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout|density|fontScale|keyboard|keyboardHidden|uiMode"
                        android:exported="true"
                        android:launchMode="singleTask"
                        android:windowSoftInputMode="adjustNothing">
                        <intent-filter>
                            <action android:name="android.intent.action.MAIN" />
                            <category android:name="android.intent.category.LAUNCHER" />
                        </intent-filter>
                    </activity>
                </application>
            </manifest>

            """)
        // Android lit « \ », « ' », « " » et un « @ » de tête à sa façon dans ses textes.
        let label = escaped(name).replacing("\\", with: "\\\\").replacing("'", with: "\\'").replacing("&quot;", with: "\\&quot;")
        try put("app/src/main/res/values/salangane.xml", """
            <?xml version="1.0" encoding="utf-8"?>
            <resources>
                <string name="salangane_nom">\(label.hasPrefix("@") || label.hasPrefix("?") ? "\\" + label : label)</string>
            </resources>

            """)
        // Deux fichiers : le thème qui fait le clair et le sombre n'existe que depuis Android 10.
        for (folder, theme) in [("values", "Theme.DeviceDefault.Light"), ("values-night", "Theme.DeviceDefault")] {
            try put("app/src/main/res/\(folder)/theme.xml", """
                <?xml version="1.0" encoding="utf-8"?>
                <resources>
                    <style name="Salangane" parent="@android:style/\(theme)">
                        <item name="android:windowActionBar">false</item>
                        <item name="android:windowNoTitle">true</item>
                    </style>
                </resources>

                """)
        }
        // Le développeur peut écrire la sienne avec son Kotlin, pour régler la page.
        try put("app/src/main/kotlin/MainActivity.kt", hasOwnPage ? nil : """
            package \(id)

            import io.github.frankois944.salangane.PageSwiftUI

            class MainActivity : PageSwiftUI(\(quoted(library)))

            """)
        return project
    }

    private var hasOwnPage: Bool {
        let files = FileManager.default.enumerator(at: kotlin, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.contains { $0.lastPathComponent == "MainActivity.kt" }
    }

    /// Un texte de Kotlin : « $ » y ferait lire une variable.
    private func quoted(_ text: String) -> String { "\"" + text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"").replacing("$", with: "\\$") + "\"" }
    private func escaped(_ text: String) -> String { text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;") }
}
