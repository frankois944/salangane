import Foundation

extension Target {
    /// A Swift module made from Kotlin or Java libraries: "group:name:version", as in Gradle. Without a library, from the app's own Kotlin.
    /// Also from Android itself: a package ("android.bluetooth", without those inside it) or a class ("android.os.Build").
    ///
    /// SwiftPM has no place for this: they travel in a setting that only `importKotlin` reads.
    static func kotlin(_ name: String, _ libraries: String...) -> Target {
        // The generated Swift stays hidden in `.build`. SwiftPM rejects a module without a folder and complains about an empty one: a file waits there for `importKotlin`, which deletes it.
        let folder = ".build/Generated/\(name)"
        let path = "\(Context.packageDirectory)/\(folder)"
        if (try? FileManager.default.contentsOfDirectory(atPath: path))?.isEmpty ?? true {
            try? FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true)
            try? "// Replaced by importKotlin.\n".write(
                toFile: "\(path)/Placeholder.swift",
                atomically: true,
                encoding: .utf8
            )
        }
        return .target(
            name: name,
            dependencies: (libraries.isEmpty ? [] : ["KotlinImporter"]) + [
                .product(name: "SalanganeKotlin", package: "Salangane")
            ],
            path: folder,
            cSettings: (libraries.isEmpty ? ["app"] : libraries).map { .android("KOTLIN_IMPORT", $0) },
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    }
}

/// The app itself: its identifier in the Play Store, the name under its icon, its version and its permissions ("INTERNET").
///
/// `kotlin` is the folder of its Kotlin, from the one of `Package.swift`.
struct AndroidSettings {
    var id: String, name: String, version: String, build: Int, permissions: [String] = []
    var kotlin = "AndroidApp/src/main/kotlin/bridge"
}

extension Target {
    /// The app's target: like SwiftPM's, plus `androidSettings`.
    ///
    /// `sources` says which folders of `path` go to Android, by any name and at any depth; the others (`Apple`…) are for Xcode.
    /// With "." as `path`, they start from the folder of `Package.swift`: ["Sources/Common", "AndroidApp/src/main/swift"].
    /// The Kotlin is in `AndroidApp`, or in the `kotlin` of `androidSettings`.
    /// Texts, images, fonts and data go in them too, with nothing to declare: Gradle takes them.
    /// Salangane adds what takes precedence over Foundation on Android (`UserDefaults`, `Bundle`…).
    static func target(
        name: String,
        dependencies: [Dependency] = [],
        path: String = "Sources",
        exclude: [String] = [],
        sources: [String] = ["Common", "Android"],
        androidSettings app: AndroidSettings
    ) -> Target {
        // SwiftPM complains about every file it does not build, unless it is excluded: the folders left to Xcode, the Kotlin and the resources, left to Gradle.
        let root = "\(Context.packageDirectory)/\(path)"
        // Only when the app keeps its Kotlin among its Swift.
        let kotlin = path == "." ? app.kotlin : app.kotlin.hasPrefix("\(path)/") ? String(app.kotlin.dropFirst(path.count + 1)) : nil
        // What is next to a folder of `sources`, down to it.
        func left(in folder: String) -> [String] {
            let names = (try? FileManager.default.contentsOfDirectory(atPath: "\(root)/\(folder)")) ?? []
            return names.sorted().filter { !$0.hasPrefix(".") }.flatMap { name -> [String] in
                let file = folder.isEmpty ? name : "\(folder)/\(name)"
                if exclude.contains(file) || sources.contains(file) { return [] }
                return sources.contains { $0.hasPrefix("\(file)/") } ? left(in: file) : [file]
            }
        }
        var others = left(in: "")
        if let kotlin, FileManager.default.fileExists(atPath: "\(root)/\(kotlin)"),
            !(exclude + others).contains(where: { $0 == kotlin || kotlin.hasPrefix("\($0)/") })
        {
            others.append(kotlin)
        }
        for folder in sources {
            let files = FileManager.default.enumerator(atPath: "\(root)/\(folder)")
            while let name = files?.nextObject() as? String {
                let file = "\(folder)/\(name)", kind = URL(fileURLWithPath: file).pathExtension
                var isFolder: ObjCBool = false
                FileManager.default.fileExists(atPath: "\(root)/\(file)", isDirectory: &isFolder)
                // A catalog of images is a folder, but a single resource.
                let isCatalog = kind == "xcassets"
                if (exclude + others).contains(file) || isCatalog { files?.skipDescendants() }
                if !name.split(separator: "/").contains(where: { $0.hasPrefix(".") }),
                    isCatalog || !isFolder.boolValue, !["swift", "c", "cpp", "h", "m", "s"].contains(kind),
                    !(exclude + others).contains(where: { $0 == file || file.hasPrefix("\($0)/") })
                {
                    others.append(file)
                }
            }
        }
        return .target(
            name: name,
            dependencies: dependencies,
            path: path,
            exclude: exclude + others,
            sources: sources,
            cSettings: [
                .android("ANDROID_ID", app.id), .android("ANDROID_NAME", app.name),
                .android("ANDROID_VERSION", app.version), .android("ANDROID_BUILD", "\(app.build)"),
                .android("ANDROID_KOTLIN", app.kotlin),
            ] + app.permissions.map { .android("ANDROID_PERMISSION", $0) },
            plugins: [.plugin(name: "SalanganeOverrides", package: "Salangane")]
        )
    }
}

extension CSetting {
    /// The only place where SwiftPM lets free text through. Reserved for a system that is never targeted: the compiler does not see it.
    static func android(_ key: String, _ value: String) -> CSetting {
        .define(key, to: value, .when(platforms: [.openbsd]))
    }
}
