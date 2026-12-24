import Foundation

/// The app's Gradle project, written from `Package.swift` into `.build/gradle`. Nobody has to edit it: it is rewritten every time.
struct AndroidProject {
    private let package: URL, salangane: URL, kotlin: URL
    private let library: String, id: String, name: String, version: String, build: String, permissions: [String]

    /// `description` is the answer of `swift package dump-package`: plugins themselves do not see the settings of a target.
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
        guard let product = manifest.products.first(where: { $0.type.library == ["dynamic"] }) else { throw Failure("Package.swift has no library of type .dynamic: it is the one Android opens") }
        let library = product.name, app = manifest.targets.first { product.targets.contains($0.name) }
        let defines = manifest.targets.flatMap(\.settings).compactMap(\.kind.define?._0)
        func values(_ key: String) -> [String] { defines.filter { $0.hasPrefix("ANDROID_\(key)=") }.map { String($0.dropFirst("ANDROID_\(key)=".count)) } }
        guard let id = values("ID").first else { throw Failure("Package.swift does not describe the Android app: add to the \"\(library)\" target\n\n    androidSettings: .init(id: \"com.example.app\", name: \"My app\", version: \"1.0\", build: 1)") }
        // Android rejects the others, with an error that does not say where it comes from.
        guard id.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+/) != nil else { throw Failure("\"\(id)\" is not an Android identifier: letters, digits and at least one dot, like com.example.app") }
        (self.package, self.salangane, self.library, self.id) = (package, salangane, library, id)
        let sources = package.appending(path: app?.path ?? "Sources/\(library)")
        kotlin = sources.appending(path: "Android/Kotlin")
        // Its former place: without this message, the app's Kotlin would be silently ignored.
        if FileManager.default.fileExists(atPath: sources.appending(path: "Kotlin").path), !FileManager.default.fileExists(atPath: kotlin.path) {
            throw Failure("The Kotlin of the app now goes in the Android folder: move \(sources.path)/Kotlin to \(sources.path)/Android")
        }
        (name, version, build, permissions) = (values("NAME").first ?? library, values("VERSION").first ?? "1.0", values("BUILD").first ?? "1", values("PERMISSION"))
    }

    /// Writes the project, and returns its folder.
    func write() throws -> URL {
        let project = package.appending(path: ".build/gradle", directoryHint: .isDirectory)
        func put(_ path: String, _ text: String?) throws {
            let file = project.appending(path: path)
            guard let text else { try? FileManager.default.removeItem(at: file); return }
            // Rewriting an identical file would make Gradle start again.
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
            salangane.package=\(package.path)

            """)
        // Specific to each machine, next to `Package.swift` and outside the repository.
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
                    android:label="@string/salangane_name"
                    android:theme="@style/Salangane">
                    <!-- Swift follows these changes itself: without configChanges, Android would recreate the page. -->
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
        // Android reads "\", "'", """ and a leading "@" in its own way in its strings.
        let label = escaped(name).replacing("\\", with: "\\\\").replacing("'", with: "\\'").replacing("&quot;", with: "\\&quot;")
        try put("app/src/main/res/values/salangane.xml", """
            <?xml version="1.0" encoding="utf-8"?>
            <resources>
                <string name="salangane_name">\(label.hasPrefix("@") || label.hasPrefix("?") ? "\\" + label : label)</string>
            </resources>

            """)
        // Two files: the theme that handles both light and dark only exists since Android 10.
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
        // The developer can write their own with their Kotlin, to configure the page.
        try put("app/src/main/kotlin/MainActivity.kt", hasOwnPage ? nil : """
            package \(id)

            import io.github.frankois944.salangane.SwiftUIPage

            class MainActivity : SwiftUIPage(\(quoted(library)))

            """)
        return project
    }

    private var hasOwnPage: Bool {
        let files = FileManager.default.enumerator(at: kotlin, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.contains { $0.lastPathComponent == "MainActivity.kt" }
    }

    /// A Kotlin string: "$" would make it read a variable.
    private func quoted(_ text: String) -> String { "\"" + text.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"").replacing("$", with: "\\$") + "\"" }
    private func escaped(_ text: String) -> String { text.replacing("&", with: "&amp;").replacing("<", with: "&lt;").replacing(">", with: "&gt;").replacing("\"", with: "&quot;") }
}
