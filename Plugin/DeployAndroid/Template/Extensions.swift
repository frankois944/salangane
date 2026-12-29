import Foundation

extension Target {
    /// A Swift module made from Kotlin or Java libraries: "group:name:version", as in Gradle. Without a library, from the app's own Kotlin.
    /// Also from Android itself: a subject (`.bluetooth`, see `AndroidAPI`), a package ("android.nfc", without those inside it) or a class ("android.os.Build").
    /// "android.nfc.*" is the same package; "android.nfc.**" takes those inside it too. Java's own classes stay one by one.
    /// They can be mixed: `.kotlin("AndroidSDK", .bluetooth, .wifi, "android.nfc")`.
    /// A library only gives its main package. Name the others after it, in the same way: `.kotlin("Maps", "org.maplibre.gl:android-sdk:13.8.1", "org.maplibre.android.maps")`.
    ///
    /// `uses` names other modules whose classes this one takes instead of importing them again: `.kotlin("Tags", "android.nfc.tech", uses: ["AndroidSDK"])`.
    /// Without it, a class in two modules is two different types for Swift.
    ///
    /// SwiftPM has no place for this: they travel in a setting that only `importKotlin` reads.
    static func kotlin(_ name: String, _ parts: AndroidAPI..., uses modules: [String] = []) -> Target {
        // Two subjects can share a class.
        var libraries: [String] = []
        for part in parts.flatMap(\.imported) where !libraries.contains(part) { libraries.append(part) }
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
            dependencies: (libraries.isEmpty ? [] : ["KotlinImporter"]) + modules.map { .byName(name: $0) } + [
                .product(name: "SalanganeKotlin", package: "Salangane")
            ],
            path: folder,
            cSettings: (libraries.isEmpty ? ["app"] : libraries).map { .android("KOTLIN_IMPORT", $0) },
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    }

    /// The same, for names kept in variables: only a text written in place can become an `AndroidAPI`.
    static func kotlin(_ name: String, _ library: String, _ others: String..., uses modules: [String] = []) -> Target {
        .kotlin(name, .names([library] + others), uses: modules)
    }
}

/// What to import from Android, by subject. A text is a package, a class or a library, as in `.kotlin(…)`.
///
/// To add a subject of your own, above this block: `extension AndroidAPI { static let nfc = names(["android.nfc", "android.nfc.tech"]) }`.
/// Subjects that share classes (`audio` and `video`) go in the same module, or one `uses` the other.
/// The permissions remain to be written in `androidSettings`, and asked for while the app runs when Android wants it.
enum AndroidAPI: ExpressibleByStringInterpolation {
    /// Classic and Low Energy. Permissions: BLUETOOTH_SCAN, BLUETOOTH_CONNECT and BLUETOOTH_ADVERTISE; before Android 12, BLUETOOTH, BLUETOOTH_ADMIN and ACCESS_FINE_LOCATION.
    case bluetooth
    /// The networks around, the connection and Wi-Fi Direct. Permissions: ACCESS_WIFI_STATE, CHANGE_WIFI_STATE, ACCESS_NETWORK_STATE, CHANGE_NETWORK_STATE, ACCESS_FINE_LOCATION; since Android 13, NEARBY_WIFI_DEVICES.
    case wifi
    /// Play, record, choose the output, effects. Permissions: RECORD_AUDIO to record, MODIFY_AUDIO_SETTINGS to change the output.
    case audio
    /// Play, record, read and write files, encode and decode. Not the camera: "android.hardware.camera2" and "android.hardware.camera2.params".
    case video
    /// Anything else, as texts.
    case names([String])

    init(stringLiteral name: String) { self = .names([name]) }

    /// A function that mentions a class nobody asked for is left out: hence the few classes from elsewhere.
    var imported: [String] {
        func media(_ classes: String...) -> [String] { classes.map { "android.media.\($0)" } }
        switch self {
        case .bluetooth:
            return ["android.bluetooth", "android.bluetooth.le", "android.os.Handler", "android.os.Looper", "android.os.ParcelUuid", "java.util.UUID"]
        case .wifi:
            return [
                "android.net.wifi", "android.net.wifi.p2p", "android.net.wifi.p2p.nsd", "android.net.ConnectivityManager", "android.net.LinkProperties",
                "android.net.MacAddress", "android.net.Network", "android.net.NetworkCapabilities", "android.net.NetworkInfo", "android.net.NetworkRequest",
                "android.net.NetworkSpecifier", "android.net.TransportInfo", "android.os.Handler", "android.os.Looper",
            ]
        // `android.media` holds 275 classes, for sound, pictures and television: only those of the subject.
        case .audio:
            return media(
                "AudioAttributes", "AudioDeviceCallback", "AudioDeviceInfo", "AudioFocusRequest", "AudioFormat", "AudioManager", "AudioPlaybackConfiguration",
                "AudioRecord", "AudioRecordingConfiguration", "AudioRouting", "AudioTimestamp", "AudioTrack", "MediaDataSource", "MediaPlayer", "MediaRecorder",
                "MicrophoneInfo", "PlaybackParams", "Ringtone", "RingtoneManager", "SoundPool", "ToneGenerator", "VolumeShaper"
            ) + ["android.media.audiofx", "android.net.Uri", "android.os.Handler", "android.os.Looper"]
        case .video:
            return media(
                "AudioAttributes", "CamcorderProfile", "Image", "ImageReader", "ImageWriter", "MediaCodec", "MediaCodecInfo", "MediaCodecList", "MediaDataSource",
                "MediaExtractor", "MediaFormat", "MediaMetadataRetriever", "MediaMuxer", "MediaPlayer", "MediaRecorder", "MediaSync", "MediaTimestamp",
                "PlaybackParams", "SyncParams", "TimedText"
            ) + [
                "android.graphics.Bitmap", "android.graphics.Rect", "android.graphics.SurfaceTexture", "android.net.Uri", "android.os.Handler", "android.os.Looper",
                "android.view.Surface", "android.view.SurfaceHolder",
            ]
        case .names(let names): return names
        }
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
