import Foundation

/// The app's Android project, in `AndroidApp`, next to `Package.swift`. It belongs to the app: created from a template when it is missing, and never changed afterwards.
///
/// Only its `local.properties` is completed every time: it says where things are on this machine, and stays outside the repository.
struct AndroidProject {
    private let package: URL, salangane: URL, kotlin: URL, library: String, id: String
    /// The Gradle project.
    var folder: URL { package.appending(path: "AndroidApp", directoryHint: .isDirectory) }
    /// Where Gradle puts what it builds: Salangane's Gradle plugin says the same.
    var output: URL { package.appending(path: ".build/gradle/build", directoryHint: .isDirectory) }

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
        func value(_ key: String) -> String? { defines.first { $0.hasPrefix("\(key)=") }.map { String($0.dropFirst(key.count + 1)) } }
        guard let id = value("ANDROID_ID") else { throw Failure("Package.swift does not describe the Android app: add to the \"\(library)\" target\n\n    androidSettings: .init(id: \"com.example.app\", name: \"My app\", version: \"1.0\", build: 1)") }
        // Android rejects the others, with an error that does not say where it comes from.
        guard Self.isIdentifier(id) else { throw Failure("\"\(id)\" is not an Android identifier: letters, digits and at least one dot, like com.example.app") }
        (self.package, self.salangane, self.library, self.id) = (package, salangane, library, id)
        let sources = package.appending(path: app?.path ?? "Sources/\(library)")
        let chosen = value("ANDROID_KOTLIN") ?? Self.usualKotlin
        kotlin = package.appending(path: chosen).standardizedFileURL
        // A mistake in the name, or a former place of the Kotlin: without these messages, it would be silently ignored.
        if chosen != Self.usualKotlin, !FileManager.default.fileExists(atPath: kotlin.path) {
            throw Failure("\(kotlin.path) does not exist: it is the folder of the Kotlin in Package.swift (kotlin:, in androidSettings)")
        }
        for former in ["Kotlin", "Android/Kotlin"].map({ sources.appending(path: $0).standardizedFileURL }) where former.path != kotlin.path && Self.holdsKotlin(former) {
            throw Failure("The Kotlin of the app now goes in the Android project: move what is in \(former.path) to \(kotlin.path), or give its folder to androidSettings in Package.swift, with kotlin:")
        }
    }

    /// The same as in `Extensions.swift`. Gradle builds it by itself, as it is in the project.
    private static let usualKotlin = "AndroidApp/src/main/kotlin/bridge"

    private static func holdsKotlin(_ folder: URL) -> Bool {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.contains { ["kt", "java"].contains($0.pathExtension) }
    }

    static func isIdentifier(_ text: String) -> Bool { text.wholeMatch(of: /[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+/) != nil }

    /// Creates what is missing, and says whether the project is new.
    func prepare() throws -> Bool {
        let files = FileManager.default
        // The project that used to be generated there: someone could believe it still counts.
        let former = package.appending(path: ".build/gradle")
        if files.fileExists(atPath: former.appending(path: "settings.gradle.kts").path) { try files.removeItem(at: former) }

        let isNew = !["settings.gradle.kts", "settings.gradle"].contains { files.fileExists(atPath: folder.appending(path: $0).path) }
        if isNew {
            let template = salangane.appending(path: "Plugin/DeployAndroid/Template/AndroidApp")
            func put(_ path: String, _ write: (URL) throws -> Void) throws {
                let file = folder.appending(path: path)
                if files.fileExists(atPath: file.path) { return }
                try files.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try write(file)
            }
            // Gradle itself, for whoever opens the project in Android Studio or IntelliJ: the version Salangane uses.
            for path in ["gradlew", "gradle/wrapper/gradle-wrapper.jar", "gradle/wrapper/gradle-wrapper.properties"] {
                try put(path) {
                    try files.copyItem(at: salangane.appending(path: "Plugin/Android/Gradle/\(path)"), to: $0)
                    // SwiftPM makes what it downloads read-only, and the project belongs to the app.
                    try files.setAttributes([.posixPermissions: path == "gradlew" ? 0o755 : 0o644], ofItemAtPath: $0.path)
                }
            }
            // The settings last: they are what says that the project is complete.
            for path in [".gitignore", "gradle.properties", "build.gradle.kts", "src/main/AndroidManifest.xml", "src/main/kotlin/MainActivity.kt", "settings.gradle.kts"] {
                // An app can already have its page, with the rest of its Kotlin.
                if path.hasSuffix("MainActivity.kt"), hasOwnPage { continue }
                try put(path) {
                    // Kotlin would read a variable after "$".
                    let name = library.replacing("\\", with: "\\\\").replacing("\"", with: "\\\"").replacing("$", with: "\\$")
                    try String(contentsOf: template.appending(path: path), encoding: .utf8).replacing("SALANGANE_ID", with: id).replacing("SALANGANE_LIBRARY", with: name).write(to: $0, atomically: true, encoding: .utf8)
                }
            }
        }
        try writeLocalProperties()
        return isNew
    }

    private var hasOwnPage: Bool {
        let files = FileManager.default.enumerator(at: kotlin, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return files.contains { ["MainActivity.kt", "MainActivity.java"].contains($0.lastPathComponent) }
    }

    /// Adds where Salangane is. What the developer or Android Studio wrote there stays.
    /// Older apps have another one, next to `Package.swift`: as long as it is there, what it says comes first.
    private func writeLocalProperties() throws {
        func lines(_ file: URL) -> [String] { ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline).map(String.init) }
        func key(_ line: String) -> String { line.prefix { $0 != "=" }.trimmingCharacters(in: .whitespaces) }
        let file = folder.appending(path: "local.properties")
        let ours = lines(package.appending(path: "local.properties")) + ["salangane.dir=\(salangane.path.replacing("\\", with: "\\\\"))"]
        let replaced = Set(ours.map(key))
        let text = (lines(file).filter { !replaced.contains(key($0)) } + ours).joined(separator: "\n") + "\n"
        // Rewriting an identical file would make Gradle start again.
        if (try? String(contentsOf: file, encoding: .utf8)) != text { try text.write(to: file, atomically: true, encoding: .utf8) }
    }
}
