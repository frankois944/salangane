import Foundation

/// What `android` builds, and what it says when it cannot: real builds, in a copy of `Tests/App` that is changed between two of them.
struct BuildScenarios: Side {
    let root: URL, settings: Settings, device: String
    /// Gradle's own code is only followed when the coverage is asked for: each build then needs a Gradle of its own.
    let measured: URL?
    /// Waits until nothing else uses the device.
    let waitForDevice: @Sendable () -> Void
    private var copy: URL { root.appending(path: "Plugin/Tests/.build/scenarios", directoryHint: .isDirectory) }
    private var cache: URL { AndroidApp.cache("scenarios", in: root) }
    private var generated: URL { copy.appending(path: ".build/Generated/KotlinImporter") }
    private var manifest: URL { copy.appending(path: "Package.swift") }

    func run() throws -> (text: String, passed: Bool) {
        // The first coverage of a Mac: the app brings the tool that measures Gradle.
        if measured != nil, Self.agent == nil { waitForDevice() }
        // What is refused builds nothing: in a copy of its own, it does not hold up the builds.
        let (refused, built) = try both({ try self.refusals().adding(self.byAddress()) }, { try self.builds() })
        let failures = refused.failures + built.failures, count = refused.count + built.count
        return ((failures + ["Build: \(count - failures.count) passed, \(failures.count) failed"]).joined(separator: "\n"), failures.isEmpty)
    }

    private struct Checks: Sendable {
        var failures: [String] = [], count = 0
        mutating func add(_ name: String, _ isRight: Bool, _ detail: () -> String) { count += 1; if !isRight { failures.append("FAILED \(name)\(detail().isEmpty ? "" : ": \(BuildScenarios.useful(detail()))")") } }
        func adding(_ others: Checks) -> Checks { Checks(failures: failures + others.failures, count: count + others.count) }
    }

    /// What the commands say without building.
    private func refusals() throws -> Checks {
        var checks = Checks()
        func check(_ name: String, _ isRight: Bool, _ detail: @autoclosure () -> String = "") { checks.add(name, isRight, detail) }
        let copy = root.appending(path: "Plugin/Tests/.build/refusals", directoryHint: .isDirectory)
        try prepare(copy)

        // What is asked for in the wrong way is said before building anything.
        for (arguments, answer) in [(["--help"], "--build-only"), (["--nothing"], "Unknown option: --nothing"), (["--build-only", "--debug"], "--debug needs a device"), (["--debug", "--release"], "only one of --debug and --release"), (["--build-only", "--emulator"], "do not go with --build-only"), (["--device", "nobody"], "nobody is not ready"), (["--device", "--emulator"], "Choose one device"), (["--emulator", "nobody"], "nobody is not an emulator of this Mac")] {
            let result = try deploy(copy, arguments, settings)
            // The first one that goes far enough creates the project.
            if arguments == ["--device", "nobody"] { check("the new project is announced", result.text.contains("AndroidApp was created"), result.text) }
            check(arguments.joined(separator: " "), result.text.contains(answer) && (result.status == 0) == (arguments == ["--help"]) && !result.text.contains("> Task"), result.text)
        }
        let locked = try deploy(copy, ["--build-only"], settings, sandbox: true)
        check("inside the sandbox", locked.status != 0 && locked.text.contains("swift package --disable-sandbox android --build-only"), locked.text)
        let setup = try deploy(copy, [], settings, command: "setup"), closed = try deploy(copy, [], settings, sandbox: true, command: "setup")
        check("setup", setup.status == 0 && setup.text.contains("Everything needed to build is there"), setup.text)
        check("setup inside the sandbox", closed.status != 0 && closed.text.contains("swift package --disable-sandbox setup"), closed.text)
        let bare = try deploy(copy, [], nil, command: "setup")
        check("setup without the tools", bare.status != 0 && bare.text.contains("✗ Android SDK: /nowhere does not exist") && bare.text.contains("not ready to build"), bare.text)
        // Stops before downloading anything.
        let unread = try deploy(copy, ["--install"], nil, command: "setup"), alone = try deploy(copy, ["--accept-licenses"], nil, command: "setup")
        check("setup and the license", unread.status != 0 && unread.text.contains("setup --install --accept-licenses") && !unread.text.contains("Downloading") && alone.text.contains("only goes with --install"), unread.text + alone.text)
        let complete = try deploy(copy, ["--install"], settings, command: "setup")
        check("setup with nothing to install", complete.status == 0 && !complete.text.contains("To install:"), complete.text)
        let refusedOption = try deploy(copy, ["--nothing"], settings, command: "setup"), help = try deploy(copy, ["--help"], settings, command: "setup")
        check("options of setup", refusedOption.status != 0 && refusedOption.text.contains("Unknown option: --nothing") && help.status == 0 && help.text.contains("--accept-licenses"), refusedOption.text + help.text)
        // The names of the modules made from Kotlin are read before any task.
        let manifest = copy.appending(path: "Package.swift"), before = try String(contentsOf: manifest, encoding: .utf8), app = ".kotlin(\"KotlinImporter\"),"
        for (added, answer) in [(".kotlin(\"Foundation\", \"android.nfc\"),", ".kotlin(\"Foundation\") has the name of a module that already exists"), (".kotlin(\"Twice\"),", "The app's own Kotlin is imported twice")] {
            try before.replacing(app, with: app + added).write(to: manifest, atomically: true, encoding: .utf8)
            let result = try deploy(copy, ["--build-only"], settings)
            check(answer, result.status != 0 && result.text.contains(answer) && !result.text.contains("> Task :buildSwift"), result.text)
        }
        // A new app: its manifest only names Salangane, and the command adds what `androidSettings` needs.
        let unwritten = "// swift-tools-version: 6.1\nimport PackageDescription\n\nlet package = Package(name: \"New\", dependencies: [.package(name: \"Salangane\", path: \"../../../..\")])\n"
        try unwritten.write(to: manifest, atomically: true, encoding: .utf8)
        let prepared = try deploy(copy, [], settings, command: "setup"), ready = try String(contentsOf: manifest, encoding: .utf8)
        check("setup adds the extensions", prepared.status == 0 && prepared.text.contains("Salangane extensions added") && ready.hasPrefix(unwritten) && ready.contains("\n// salangane:start "), prepared.text)
        try unwritten.write(to: manifest, atomically: true, encoding: .utf8)
        let added = try deploy(copy, ["--build-only"], settings), completed = try String(contentsOf: manifest, encoding: .utf8)
        check("a manifest without the extensions", added.status == 0 && added.text.contains("Salangane extensions added") && added.text.contains("androidSettings: .init(") && completed.hasPrefix(unwritten) && completed.contains("\n// salangane:start ") && !added.text.contains("> Task"), added.text)
        let next = try deploy(copy, ["--build-only"], settings)
        check("then the app has to be described", next.status != 0 && next.text.contains("no library of type .dynamic") && !next.text.contains("extensions added"), next.text)
        try before.write(to: manifest, atomically: true, encoding: .utf8)
        let lost = try deploy(copy, [], nil)
        check("without the Android SDK", lost.status != 0 && lost.text.contains("/nowhere/platform-tools/adb is missing") && lost.text.contains("setup"), lost.text)
        return checks
    }

    /// An app that depends on Salangane by its address, without a clone: SwiftPM puts it in `.build/checkouts`, read-only.
    /// The address is a repository made here from today's files: GitHub only has those already published.
    private func byAddress() throws -> Checks {
        var checks = Checks()
        let copy = root.appending(path: "Plugin/Tests/.build/address", directoryHint: .isDirectory), repository = copy.appending(path: "salangane.git")
        try prepare(copy)
        func git(_ arguments: [String]) throws {
            let result = try start(URL(filePath: "/usr/bin/env"), ["git", "--git-dir", repository.path, "--work-tree", root.path, "-c", "user.name=Tests", "-c", "user.email=tests@localhost", "-c", "commit.gpgsign=false"] + arguments)
            guard result.status == 0 else { throw Failure("git \(arguments[0]) failed: \(result.text)") }
        }
        // SwiftPM cannot read SHA-256.
        try git(["init", "--quiet", "--object-format=sha1", "--initial-branch=main"])
        try git(["add", "--", root.appending(path: "Package.swift").path, root.appending(path: "Plugin").path])
        try git(["commit", "--quiet", "--message", "Today"])
        let manifest = copy.appending(path: "Package.swift"), folder = ".package(name: \"Salangane\", path: \"../../../..\")"
        let text = try String(contentsOf: manifest, encoding: .utf8)
        guard text.contains(folder) else { throw Failure("Package.swift no longer contains \(folder)") }
        try text.replacing(folder, with: ".package(url: \"\(repository.absoluteString)\", branch: \"main\")").write(to: manifest, atomically: true, encoding: .utf8)

        let setup = try deploy(copy, [], settings, command: "setup")
        checks.add("setup by address", setup.status == 0 && setup.text.contains("Everything needed to build is there")) { setup.text }
        let built = try deploy(copy, ["--build-only", "--", "--console=plain", "-Psalangane.cache=\(AndroidApp.cache("address", in: root).path)"], settings)
        checks.add("build by address", built.status == 0 && built.text.contains("App built: ")) { built.text }
        // A newer Salangane, at the same address. What the build copied from the old one is read-only too, and has to be replaced.
        let newer = copy.appending(path: "newer"), changed = "Plugin/Android/Overrides/Foundation.swift"
        try FileManager.default.createDirectory(at: newer.appending(path: changed).deletingLastPathComponent(), withIntermediateDirectories: true)
        try (String(contentsOf: root.appending(path: changed), encoding: .utf8) + "// Newer\n").write(to: newer.appending(path: changed), atomically: true, encoding: .utf8)
        try git(["--work-tree", newer.path, "add", "--", newer.appending(path: changed).path])
        try git(["commit", "--quiet", "--message", "Newer"])
        let updated = try deploy(copy, [], settings, command: "update")
        let again = try deploy(copy, ["--build-only", "--", "--console=plain", "-Psalangane.cache=\(AndroidApp.cache("address", in: root).path)"], settings)
        let received = try? String(contentsOf: copy.appending(path: ".build/checkouts/salangane/\(changed)"), encoding: .utf8)
        checks.add("a newer Salangane by address", updated.status == 0 && received?.hasSuffix("// Newer\n") == true && again.status == 0 && again.text.contains("App built: ")) { updated.text + again.text }
        let properties = (try? String(contentsOf: copy.appending(path: "AndroidApp/local.properties"), encoding: .utf8)) ?? ""
        checks.add("Salangane in the checkouts", properties.contains("/.build/checkouts/salangane")) { properties }
        checks.add("a project that can be changed", FileManager.default.isWritableFile(atPath: copy.appending(path: "AndroidApp/gradlew").path)) { "" }
        return checks
    }

    private func builds() throws -> Checks {
        var checks = Checks()
        func check(_ name: String, _ isRight: Bool, _ detail: @autoclosure () -> String = "") { checks.add(name, isRight, detail) }
        try prepare(copy)
        // A Gradle that is still there writes what it measured when it stops.
        defer { if measured != nil { stopGradle() } }

        // A first build, and what is inside the app.
        let first = try build()
        check("first build", first.status == 0 && first.text.contains("App built: "), first.text)
        guard first.status == 0 else { return checks }
        check("nothing built next to the library", FileManager.default.fileExists(atPath: copy.appending(path: ".build/gradle/salangane/intermediates").path))
        check("a Swift that is quick to build in the debug app", swiftBuilt("debugger").contains("Products/Debug-android"), swiftBuilt("debugger"))
        let content = try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk.path]).text.split(separator: "\n").map(String.init)
        check("libraries of the app", Set(content.filter { $0.hasPrefix("lib/") }) == ["lib/arm64-v8a/libTestApp.so", "lib/arm64-v8a/libc++_shared.so"], "\(content.filter { $0.hasPrefix("lib/") })")
        check("files of the app", Set(content.filter { $0.hasPrefix("assets/app/") }) == ["assets/app/Localizable.xcstrings", "assets/app/data.txt", "assets/app/SalanganeTest-Regular.ttf", "assets/app/SalanganeTest-Bold.ttf", "assets/app/SalanganeTest-Italic.ttf", "assets/app/DancingScript.ttf"], "\(content.filter { $0.hasPrefix("assets/") })")
        check("resources with nothing to declare", !first.text.contains("no rule to process") && !first.text.contains("unhandled"), first.text)
        check("images of the app", drawables == ["drawable-mdpi/flag.png", "drawable-xhdpi/flag.png", "drawable-xxhdpi/flag.png", "drawable-xhdpi/mark.png", "drawable-mdpi/my_big_photo_2.jpg", "drawable-mdpi/night.png", "drawable-night-mdpi/night.png", "drawable-mdpi/ring.png", "drawable-mdpi/shapes_dot.png", "drawable/slope.xml", "drawable-mdpi/tablet.png", "drawable-sw600dp-mdpi/tablet.png", "drawable/vector.xml", "drawable-mdpi/wide.png"], "\(drawables.sorted())")
        check("photos as they are", try Data(contentsOf: converted.appending(path: "drawable-mdpi/my_big_photo_2.jpg")) == Data(contentsOf: copy.appending(path: "Sources/Common/Images.xcassets/My Big-Photo 2.imageset/photo.jpg")))
        // In the form Xcode shows next to the file.
        let ignored = warnings(first)
        check("what Android cannot show", ignored == ["Images.xcassets/brand.colorset/Contents.json:1: ignored: Android cannot use the colors of a catalog yet, only its images", "Images.xcassets/camera.imageset/camera.heic:1: ignored: Android only takes PNG, JPEG and SVG images", "Images.xcassets/page.imageset/page.pdf:1: ignored: Android only takes PNG, JPEG and SVG images",
            "Images.xcassets/turned.imageset/turned.jpg:1: ignored: this photo is turned by its Exif orientation, which Android does not follow"], ignored.joined(separator: "\n"))
        check("no source in the app", !content.contains { $0.hasSuffix(".swift") || $0.hasSuffix(".kt") })
        let journal = (try? String(contentsOf: copy.appending(path: ".build/Generated/KotlinImporter.txt"), encoding: .utf8)) ?? ""
        check("what is imported from Kotlin", try exists("Shapes.swift") && exists("Shapes+Listener.swift") && exists("Reports.swift") && !exists("MainActivity.swift") && !exists("Placeholder.swift") && journal.contains("Shapes$Side"))

        // The project it created, where nothing that is built may go.
        func project() throws -> Set<String> { Set(try FileManager.default.subpathsOfDirectory(atPath: copy.appending(path: "AndroidApp").path).filter { !$0.hasSuffix(".DS_Store") }) }
        let created = try project()
        check("project created", created == [".gitignore", "build.gradle.kts", "src", "src/main", "src/main/AndroidManifest.xml", "src/main/kotlin", "src/main/kotlin/MainActivity.kt", "gradle", "gradle/wrapper", "gradle/wrapper/gradle-wrapper.jar", "gradle/wrapper/gradle-wrapper.properties", "gradlew", "gradle.properties", "local.properties", "settings.gradle.kts"], "\(created.sorted())")
        let described = try describe()
        check("what Package.swift says", described.contains("package: name='\(AndroidApp.id)' versionCode='34' versionName='1.2 beta'") && described.contains("uses-permission: name='android.permission.INTERNET'"), described)

        // Nothing changed, then one thing at a time.
        let second = try build()
        check("nothing changed", !second.text.contains("AndroidApp was created") && isUpToDate("buildSwift", second) && isUpToDate("importKotlin", second) && isUpToDate("copyResources", second) && isUpToDate("writeCallbacks", second), tasks(second))
        check("a warning that stays", warnings(second) == ignored, warnings(second).joined(separator: "\n"))
        check("configuration cache", second.text.contains("Configuration cache entry reused"), String(second.text.suffix(300)))
        // Gradle's cache is outside the project: what was built comes back from it.
        try FileManager.default.removeItem(at: copy.appending(path: ".build/gradle/build"))
        let cached = try build()
        check("build cache", cached.status == 0 && cached.text.contains("> Task :compileDebugKotlin FROM-CACHE") && FileManager.default.fileExists(atPath: apk.path), cached.text)
        // SwiftPM sometimes says that there is no NDK, by mistake. This Swift says it too, the first times it builds, then leaves it to the real one.
        for (times, isBuilt) in [(4, true), (9, false)] {
            let tools = copy.appending(path: ".build/forgetful-\(times)"), calls = tools.appending(path: "calls")
            let program = tools.appending(path: "swift-\(settings.needs.swift.version)-RELEASE/usr/bin/swift"), message = "error: No Android NDK is installed at any of the standard locations"
            try FileManager.default.createDirectory(at: program.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.createSymbolicLink(at: tools.appending(path: settings.swiftSDK.lastPathComponent), withDestinationURL: settings.swiftSDK)
            try """
                #!/bin/sh
                if [ "$1" = build ]; then
                    echo call >> "\(calls.path)"
                    if [ $(wc -l < "\(calls.path)") -le \(times) ]; then echo "\(message)" >&2; exit 1; fi
                fi
                # The real folder of the SDK: with another one, SwiftPM would build everything again.
                for argument; do shift; if [ "$argument" = "\(tools.path)" ]; then argument="\(settings.swiftSDK.deletingLastPathComponent().path)"; fi; set -- "$@" "$argument"; done
                exec "\(settings.swift.appending(path: "usr/bin/swift").path)" "$@"
                """.write(to: program, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: program.path)
            // Without waiting between two tries, only here: the other builds need that time when SwiftPM really loses the NDK.
            let result = try deploy(copy, ["--build-only"] + gradle + ["-Psalangane.pause=0"], settings, adding: ["SWIFTLY_TOOLCHAINS_DIR": tools.path])
            let count = ((try? String(contentsOf: calls, encoding: .utf8)) ?? "").split(separator: "\n").count
            // An error that was got over is not shown: Xcode would count it.
            check("an NDK that SwiftPM does not see, \(times) times", (result.status == 0) == isBuilt && result.text.contains("building once more") && result.text.contains(message) != isBuilt && (isBuilt || count == 5), "\(count) calls\n\(result.text)")
        }
        // The NDK of the environment is taken, if it is the right one. SwiftPM reads the second variable first: wrong, it must not reach it.
        let other = copy.appending(path: ".build/ndk")
        try FileManager.default.createSymbolicLink(at: other, withDestinationURL: settings.ndk)
        for (path, isUsed) in [(other.path, true), ("/nowhere", false)] {
            let moved = try deploy(copy, ["--build-only"] + gradle, settings, adding: ["ANDROID_NDK_HOME": path, "ANDROID_NDK_ROOT": "/nowhere"])
            let said = (try? String(contentsOf: copy.appending(path: ".build/gradle/build/debugger.json"), encoding: .utf8)) ?? ""
            check("ANDROID_NDK_HOME is \(path)", moved.status == 0 && !said.isEmpty && said.replacing("\\/", with: "/").contains(other.path) == isUsed, moved.status == 0 ? said : moved.text)
        }
        try write("Sources/Common/Added.swift", "func added() -> Int { 1 }\n")
        try write("Sources/Common/more.txt", "more")
        let third = try build()
        check("Swift changed", third.status == 0 && !isUpToDate("buildSwift", third) && isUpToDate("importKotlin", third), third.status == 0 ? tasks(third) : third.text)
        // Unless `Package.swift` is read again, SwiftPM finds a file it was not told to leave out.
        check("a file added is seen by Package.swift", !third.text.contains("unhandled"), third.text)
        check("a file added", try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk.path]).text.contains("assets/app/more.txt"))
        try write("Sources/Android/Kotlin/Added.kt", """
            package io.github.frankois944.salangane.tests
            class Added { fun value() = 7 }
            /** Its functions already are in what it inherits from: Swift would refuse them twice. */
            open class Parent<T : Any> { open fun take(value: T?): String = "parent" }
            class Child : Parent<Shapes>() { override fun take(value: Shapes?): String = "child"; fun Shapes(): Int = 1 }
            /** This one crashes swift-java 0.7.0: it must leave alone. */
            class Order : java.util.Comparator<String> { override fun compare(a: String, b: String) = a.compareTo(b) }
            """)
        try write("Sources/Android/AddedInKotlin.swift", "import KotlinImporter\nfunc addedInKotlin() -> Int32 { Added().value() }\nfunc child() -> String { Child().take(nil) }\n")
        // At the same time, resources of every kind, and an Xcode project that leaves some of them out.
        try addResources()
        let fourth = try build()
        check("Kotlin changed", try fourth.status == 0 && !isUpToDate("importKotlin", fourth) && exists("Added.swift") && exists("Child.swift"), fourth.text)
        // Written again, a module is built again, which is most of the time of a build: only what changed may be.
        check("only what changed is imported", fourth.text.contains("KotlinImporter: ") && !fourth.text.contains("AndroidSDK: "), fourth.text)
        try checkResources(fourth, check)
        // What the editor of Xcode reads is only written when Xcode builds: from a terminal, nobody waits for it.
        let modules = copy.appending(path: ".build/xcode")
        check("from a terminal, nothing for the editor of Xcode", !fourth.text.contains(":prepareXcode") && !FileManager.default.fileExists(atPath: modules.path), fourth.text)
        // Its own compiler has to accept these modules, and to know where each declaration is.
        let fromXcode = ["XCODE_VERSION_ACTUAL": "2730", "CONFIGURATION": "Debug"]
        let prepared = try deploy(copy, ["--build-only"] + gradle, settings, adding: fromXcode)
        try write(".build/editor.swift", "import AndroidSDK\nimport JavaUtil\nimport KotlinImporter\nimport SalanganeKotlin\nfunc added() -> Int32 { Added().value() }\nfunc map() -> HashMap<JavaString, JavaString> { HashMap() }\nfunc adapter(_ some: BluetoothAdapter) -> Bool { some.isEnabled() }\nlet heard: Shapes.Listener = callback { _ in }\n")
        let read = try start(URL(filePath: "/usr/bin/xcrun"), ["--sdk", "macosx", "swiftc", "-typecheck", "-target", "arm64-apple-macos15", "-I", modules.path, "-load-plugin-executable", "\(modules.appending(path: "SwiftJavaMacros").path)#SwiftJavaMacros", copy.appending(path: ".build/editor.swift").path], forXcode: true)
        check("modules for the editor of Xcode", prepared.status == 0 && read.status == 0 && !prepared.text.contains("Xcode will not complete"), read.text + prepared.text)
        check("the place of the declarations", FileManager.default.fileExists(atPath: modules.appending(path: "KotlinImporter.swiftsourceinfo").path))

        // A mistake is shown where it is, in a form Xcode can open.
        // Xcode is told not to name the images: the app must not find their names here either. In the same file: a debug build stops at the first one that is wrong.
        try write("Sources/Common/Added.swift", "func added() -> Int { \"a\" }\nimport SwiftUI\nfunc named() -> ImageResource { .flag }\n")
        try replace(Self.xcode, "\"SWIFT_VERSION\"", "\"ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS\": \"NO\",\n    \"SWIFT_VERSION\"")
        let broken = try build()
        check("mistake in Swift", broken.status != 0 && broken.text.contains(copy.appending(path: "Sources/Common/Added.swift").path + ":1:23: error:") && !broken.text.contains("\u{1B}["), broken.text)
        check("no names for the images", broken.text.contains("has no member 'flag'"), broken.text)
        try replace(Self.xcode, "\"ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS\": \"NO\",\n", "")
        try write("Sources/Common/Added.swift", "func added() -> Int { 1 }\n")
        try write("Sources/Android/Kotlin/Added.kt", "package io.github.frankois944.salangane.tests\nclass Added { fun value() = nothing }\n")
        let wrong = try build()
        check("mistake in Kotlin", wrong.status != 0 && wrong.text.contains("Added.kt:2:29"), wrong.text)
        try FileManager.default.removeItem(at: copy.appending(path: "Sources/Android/AddedInKotlin.swift"))
        try FileManager.default.removeItem(at: copy.appending(path: "Sources/Android/Kotlin/Added.kt"))
        // Its Kotlin in the Android project, where it goes when `Package.swift` says nothing: imported once, and with the manifest next to it.
        try replace("Package.swift", "permissions: [\"INTERNET\"],\n                // Among the Swift: `AndroidApp` is created again by every test.\n                kotlin: \"Sources/Android/Kotlin\"", "permissions: [\"INTERNET\"]")
        let forgotten = try build()
        check("Kotlin left where it was", forgotten.status != 0 && forgotten.text.contains("AndroidApp/src/main/kotlin/bridge") && !forgotten.text.contains("> Task"), forgotten.text)
        try FileManager.default.moveItem(at: copy.appending(path: "Sources/Android/Kotlin"), to: copy.appending(path: "AndroidApp/src/main/kotlin/bridge"))
        // A library, by its name, and another of its packages, here from what it depends on. This one is small, and its `Task` is what Google's others answer with.
        try replace("Package.swift", ".kotlin(\"KotlinImporter\"),", ".kotlin(\"KotlinImporter\"), .kotlin(\"Waiting\", \"com.google.android.gms:play-services-tasks:18.4.1\", \"com.google.android.gms.common.api\"),")
        try replace("Package.swift", "\"KotlinImporter\", \"AndroidSDK\", .product(", "\"KotlinImporter\", \"AndroidSDK\", \"Waiting\", .product(")
        try write("Sources/Android/UsesLibrary.swift", "import SalanganeKotlin\nimport Waiting\nfunc wait(for task: JavaTask<JavaObject>) async throws -> JavaObject? { try await task.awaitResult() }\nfunc name(of code: Int32) -> String? { try? JavaClass<CommonStatusCodes>().getStatusCodeString(code) }\n")
        // With a project nobody can read: the app is built, and it is said.
        let readable = try String(contentsOf: copy.appending(path: Self.xcode), encoding: .utf8)
        try write(Self.xcode, "{ " + readable)
        let library = try build(), imported = copy.appending(path: ".build/Generated/Waiting")
        check("a library", library.status == 0 && FileManager.default.fileExists(atPath: imported.appending(path: "AwaitResult.swift").path), library.text)
        func waiting(_ name: String) -> Bool { FileManager.default.fileExists(atPath: imported.appending(path: "\(name).swift").path) }
        check("another package of a library, and only that one", waiting("CommonStatusCodes") && !waiting("ConnectionResult"), library.text)
        check("Kotlin in the Android project", try exists("Shapes.swift") && !exists("Added.swift"), library.text)
        check("an Xcode project that cannot be read", library.text.contains(copy.appending(path: Self.xcode).path + ":1: warning: this project cannot be read"), library.text)
        try write(Self.xcode, readable)
        // Only what was named comes from Android: neither the packages inside, nor the classes next to the one asked for.
        func android(_ name: String) -> Bool { FileManager.default.fileExists(atPath: copy.appending(path: ".build/Generated/AndroidSDK/\(name).swift").path) }
        check("packages and classes of Android", android("BluetoothAdapter") && android("NfcAdapter") && android("Build") && !android("IsoDep") && !android("Bundle"))
        let server = try String(contentsOf: copy.appending(path: ".build/Generated/AndroidSDK/BluetoothGattServer.swift"), encoding: .utf8)
        check("a function that needs a class of Java", server.contains("func getService(_ arg0: JavaUUID?)"), server)
        check("subjects of Android", ["BluetoothLeScanner", "WifiManager", "WifiP2pManager", "AudioTrack", "Equalizer", "MediaCodec", "Surface"].allSatisfy(android) && !android("MediaDrm"))
        // The same classes in two modules, then taken from the first one.
        let alone = try String(contentsOf: copy.appending(path: "Package.swift"), encoding: .utf8), near = ".kotlin(\"Near\", \"android.nfc\", \"android.nfc.tech\")"
        try replace("Package.swift", ".kotlin(\"KotlinImporter\"),", ".kotlin(\"KotlinImporter\"), \(near),")
        try replace("Package.swift", "\"KotlinImporter\", \"AndroidSDK\",", "\"KotlinImporter\", \"AndroidSDK\", \"Near\",")
        for time in ["the first time", "again"] {
            let twice = try build()
            check("classes in two modules, \(time)", twice.status == 0 && twice.text.contains("Package.swift:") && twice.text.contains(": warning: ") && twice.text.contains("both import android.nfc."), twice.text)
        }
        try replace("Package.swift", near, near.dropLast() + ", uses: [\"AndroidSDK\"])")
        try write("Sources/Android/UsesNear.swift", "import AndroidSDK\nimport Near\nimport SalanganeKotlin\nfunc message(of tag: Tag) -> Ndef? { try? JavaClass<Ndef>().get(tag) }\n")
        let sharing = try build(), tags = copy.appending(path: ".build/Generated/Near")
        check("classes taken from another module", sharing.status == 0 && !sharing.text.contains("both import") && FileManager.default.fileExists(atPath: tags.appending(path: "Ndef.swift").path) && !FileManager.default.fileExists(atPath: tags.appending(path: "Tag.swift").path), sharing.text)
        try replace("Package.swift", "\"android.nfc\", \"android.nfc.tech\", uses", "\"android.nfc\", uses")
        let nothing = try build()
        check("nothing left to import", nothing.status != 0 && nothing.text.contains("everything is already in the modules it uses"), nothing.text)
        try write("Package.swift", alone)
        try FileManager.default.removeItem(at: copy.appending(path: "Sources/Android/UsesNear.swift"))
        // With an `Info.plist` nobody can read, every font is taken, and it is said.
        let plist = try String(contentsOf: copy.appending(path: "App.plist"), encoding: .utf8)
        try write("App.plist", "<plist")
        let restored = try build()
        check("a module that is removed", restored.status == 0 && !restored.text.contains("both import"), restored.text)
        let all = try fontsInApp()
        check("an Info.plist that cannot be read", restored.text.contains(copy.appending(path: "App.plist").path + ":1: warning: this file cannot be read") && all.contains("SalanganeTest-Italic.ttf"), restored.text)
        try write("App.plist", plist)
        for name in ["android.blutooth", "java.util", "com.google.android.gms.nothing", "android.blutooth.**", "java.util.**"] {
            try replace("Package.swift", "\"android.os.Build\"", "\"\(name)\"")
            let unknown = try build()
            check("\(name) is nowhere", unknown.status != 0 && unknown.text.contains("\(name) is neither a package nor a class of Android"), unknown.text)
            try replace("Package.swift", "\"\(name)\"", "\"android.os.Build\"")
        }
        // `.*` is the package, as without it; `.**` brings those inside it too.
        try replace("Package.swift", "\"android.nfc\", \"android.os.Build\"", "\"android.nfc.**\", \"android.hardware.usb.*\", \"android.os.Build\"")
        let wildcards = try build()
        check("a package and those inside it", wildcards.status == 0 && android("NfcAdapter") && android("IsoDep") && android("HostApduService"), wildcards.text)
        check("a package written with a star", android("UsbManager"), wildcards.text)
        try replace("Package.swift", "\"android.nfc.**\"", "\"android.**\"")
        let wide = try build()
        check("a wildcard too wide", wide.status != 0 && wide.text.contains("android.** is too wide"), wide.text)
        try write("Package.swift", alone)
        // Two stars bring packages that end alike: each class of the same name keeps one of its own.
        let namesakeFiles = ["one.util", "two.util", "three"].map { (file: "AndroidApp/src/main/kotlin/bridge/Same\($0.prefix(3)).kt", package: $0) }
        for one in namesakeFiles { try write(one.file, "package \(one.package)\n\nclass Same\n") }
        let namesakes = try build()
        let sameNames = try FileManager.default.contentsOfDirectory(atPath: copy.appending(path: ".build/Generated/KotlinImporter").path).filter { $0.hasSuffix("Same.swift") }
        check("three classes of the same name", namesakes.status == 0 && sameNames.count == 3, "\(sameNames) \(namesakes.text)")
        for one in namesakeFiles { try FileManager.default.removeItem(at: copy.appending(path: one.file)) }
        let tools = try deploy(copy, ["--build-only"], nil)
        check("without the Swift tools", tools.status != 0 && tools.text.contains("Swift \(settings.needs.swift.version) of swift.org was not found") && tools.text.contains("setup"), tools.text)

        // The project belongs to the app: what is written there wins, stays, and the rest still comes from Package.swift.
        try replace("Package.swift", "name: \"App's \\\"tests\\\" & <more>\"", "name: \"@a\\\\b\"")
        try replace("Package.swift", "permissions: [\"INTERNET\"]", "permissions: [\"INTERNET\", \"com.other.PERMISSION\"]")
        try replace("AndroidApp/build.gradle.kts", "android {\n", "android {\n    defaultConfig { versionName = \"9.9\"; applicationIdSuffix = \".mine\" }\n")
        try replace("AndroidApp/build.gradle.kts", "dependencies {\n", "dependencies {\n    implementation(\"com.google.android.gms:play-services-tasks:18.4.1\")\n")
        try replace("AndroidApp/src/main/AndroidManifest.xml", "android:allowBackup=\"false\"", "android:allowBackup=\"false\" android:isGame=\"true\"")
        try write("AndroidApp/keystore.properties", "storeFile=mine.jks\nstorePassword=secret\nkeyAlias=me\nkeyPassword=secret\n")
        // Before the Swift is loaded, with a library the project asked for itself.
        try replace("AndroidApp/src/main/kotlin/MainActivity.kt", "        super.onCreate", "        com.google.android.gms.tasks.Tasks.forResult(1)\n        super.onCreate")
        // Gradle leaves its reports there when it cannot read a project, as without the Swift tools above. Its .gitignore ignores them.
        try? FileManager.default.removeItem(at: copy.appending(path: "AndroidApp/build"))
        let script = try String(contentsOf: copy.appending(path: "AndroidApp/build.gradle.kts"), encoding: .utf8)
        let changed = try deploy(copy, ["--build-only"] + gradle + [":signingReport"], settings), mine = try describe()
        check("a project changed by its developer", try changed.status == 0 && String(contentsOf: copy.appending(path: "AndroidApp/build.gradle.kts"), encoding: .utf8) == script, changed.text)
        _ = try deploy(copy, ["--build-only"] + gradle, settings, adding: fromXcode)
        let same = try deploy(copy, ["--build-only"] + gradle, settings, adding: fromXcode)
        check("modules for Xcode that did not change", isUpToDate("prepareXcode", same), same.text)
        check("the project wins", mine.contains("package: name='\(AndroidApp.id).mine' versionCode='34' versionName='9.9'") && mine.contains("application-isGame"), mine)
        // aapt2 writes "\" twice when it shows it.
        check("a name that needs care", mine.contains("application-label:'@a\\\\b'"), mine)
        check("permissions", mine.contains("name='android.permission.INTERNET'") && mine.contains("name='com.other.PERMISSION'"), mine)
        check("the key of the store", changed.text.contains("Store: \(copy.appending(path: "AndroidApp/mine.jks").path)") && changed.text.contains("Alias: me"), changed.text)
        let kept = try project()
        let bridge = ["", "/AndroidManifest.xml", "/AppTests.kt", "/Card.kt", "/Shapes.kt", "/Strip.kt"].map { "src/main/kotlin/bridge" + $0 }
        check("nothing built in the project", kept == created.union(["keystore.properties"] + bridge), "\(kept.sorted())")
        // What only the editor of Xcode needs never stops a build, and is tried again as long as it fails.
        try write(".build/Generated/AndroidSDK/Broken.swift", "let broken: Int = nothing\n")
        for time in ["once", "again"] {
            let broken = try start(root.appending(path: "Plugin/Android/Gradle/gradlew"), ["-p", copy.appending(path: "AndroidApp").path, "--project-cache-dir", copy.appending(path: ".build/gradle/cache").path] + gradle.dropFirst() + ["-Psalangane.xcode=true", "prepareXcode", "-x", "importKotlin"], settings.environment)
            check("modules for Xcode that do not build, \(time)", broken.status == 0 && broken.text.contains("warning: Xcode will not complete the Swift of the Android folder: AndroidSDK") && broken.text.contains("Broken.swift:1:19: error:"), broken.text)
        }
        try FileManager.default.removeItem(at: copy.appending(path: ".build/Generated/AndroidSDK/Broken.swift"))
        // Opened on another machine, before the command was ever run there.
        try FileManager.default.removeItem(at: copy.appending(path: "AndroidApp/local.properties"))
        let unknown = try start(root.appending(path: "Plugin/Android/Gradle/gradlew"), ["-p", copy.appending(path: "AndroidApp").path, "--project-cache-dir", copy.appending(path: ".build/gradle/cache").path, "help"], settings.environment)
        check("opened before android", unknown.status != 0 && unknown.text.contains("android --build-only"), unknown.text)
        // Deleted, it comes back as it was at first, around the Kotlin that is already there.
        let ours = copy.appending(path: "AndroidApp/src/main/kotlin/bridge"), aside = copy.appending(path: ".build/bridge")
        try FileManager.default.moveItem(at: ours, to: aside)
        try FileManager.default.removeItem(at: copy.appending(path: "AndroidApp"))
        try FileManager.default.createDirectory(at: ours.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: aside, to: ours)

        // A new version of Salangane brings new extensions.
        let current = try String(contentsOf: manifest, encoding: .utf8)
        try replace("Package.swift", "// salangane:end", "extension String { static let extra = \"TestApp\" }\n// salangane:end")
        let updated = try deploy(copy, ["--device", "nobody"], settings)
        let again = try project()
        check("a project around its Kotlin", again == created.union(bridge), "\(again.sorted())")
        check("extensions put back", try updated.text.contains("its content was replaced") && String(contentsOf: manifest, encoding: .utf8) == current, updated.text)
        try replace("Package.swift", "// salangane:end", "extension String { static let extra = \"TestApp\" }\n// salangane:end")
        try replace("Package.swift", "name: \"SalanganeTestApp\"", "name: .extra")
        let before = try String(contentsOf: manifest, encoding: .utf8), refused = try deploy(copy, ["--device", "nobody"], settings)
        check("extensions that no longer fit", try refused.text.contains("cp .build/migration/Package.swift Package.swift") && String(contentsOf: manifest, encoding: .utf8) == before, refused.text)
        try current.write(to: manifest, atomically: true, encoding: .utf8)

        // For the store, from the terminal. The project was created again: it has no key of its own.
        let release = try deploy(copy, ["--build-only", "--release"] + gradle, settings), published = try describe("release")
        check("release", release.status == 0 && release.text.contains("App built: \(apk("release").path)") && !published.contains("application-debuggable") && published.contains("versionCode='34' versionName='1.2 beta'"), release.status == 0 ? published : release.text)
        guard release.status == 0 else { return checks }
        check("an optimised Swift in the release app", swiftBuilt("debuggerRelease").contains("Products/Release-android"), swiftBuilt("debuggerRelease"))
        check("libraries of the release app", try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk("release").path]).text.contains("lib/arm64-v8a/libTestApp.so"))
        // Neither changed nor written again, even for the store.
        let opened = copy.appending(path: ".build/opened")
        try start(URL(filePath: "/usr/bin/unzip"), ["-q", "-o", apk("release").path, "res/*", "-d", opened.path])
        let inside = Set(try files(in: opened).map { try Data(contentsOf: opened.appending(path: $0)) })
        check("the images of the release app", try ["flag.png", "flag@2x.png", "flag@3x.png"].allSatisfy { try inside.contains(Data(contentsOf: copy.appending(path: "Sources/Common/Images.xcassets/flag.imageset/\($0)"))) }, "\(inside.count) files")
        // Both write the imported Swift in the same place: one must not wait for the other, nor spoil what it did.
        let both = try deploy(copy, ["--build-only", "--release"] + gradle + [":assembleDebug"], settings), after = try build()
        check("debug and release together", both.status == 0 && isUpToDate("buildSwiftRelease", both) && after.status == 0 && isUpToDate("buildSwift", after) && isUpToDate("importKotlin", after), both.status == 0 ? tasks(after) : both.text)

        // The Swift of Android in another folder, even outside `Sources`, for all that follows. Nothing next to it may be built, nor complained about.
        try FileManager.default.moveItem(at: copy.appending(path: "Sources/Android"), to: copy.appending(path: "AndroidApp/src/main/swift"))
        try replace("Package.swift", "exclude: [\"Common/Localizable.xcstrings\"],", "path: \".\", exclude: [\"Sources/Common/Localizable.xcstrings\"], sources: [\"Sources/Common\", \"AndroidApp/src/main/swift\"],")
        let elsewhere = try build()
        check("the Swift of Android in another folder", elsewhere.status == 0 && !isUpToDate("buildSwift", elsewhere) && !elsewhere.text.contains("unhandled") && !elsewhere.text.contains("Invalid Source"), elsewhere.text)

        // From Xcode, whose values win over Package.swift. What it chose for Apple's platforms goes no further than the command.
        let sdk = try start(URL(filePath: "/usr/bin/xcrun"), ["--sdk", "macosx", "--show-sdk-path"], forXcode: true, errors: false).text.trimmingCharacters(in: .whitespacesAndNewlines)
        func xcode(_ configuration: String, _ arguments: [String], _ others: [String: String] = [:]) throws -> (text: String, status: Int32) {
            let given = ["XCODE_VERSION_ACTUAL": "2730", "CONFIGURATION": configuration, "MARKETING_VERSION": "2.0", "CURRENT_PROJECT_VERSION": "35", "INFOPLIST_KEY_CFBundleDisplayName": "It's $HOME \"X\"", "SDKROOT": sdk, "MACOSX_DEPLOYMENT_TARGET": "13.0"]
            return try deploy(copy, arguments, settings, adding: given.merging(others) { $1 })
        }
        let cleaning = try xcode("Debug", ["--emulator"], ["ACTION": "clean"])
        check("cleaning in Xcode", cleaning.status == 0 && cleaning.text.contains("Nothing to clean") && !cleaning.text.contains("> Task"), cleaning.text)
        let number = try xcode("Debug", ["--build-only"], ["CURRENT_PROJECT_VERSION": "1.2"])
        check("a build number Android refuses", number.status != 0 && number.text.contains("CURRENT_PROJECT_VERSION is \"1.2\"") && !number.text.contains("> Task"), number.text)
        try replace("AndroidApp/build.gradle.kts", "android {\n", "println(\"Gradle sees \" + System.getenv(\"SDKROOT\") + \", \" + System.getenv(\"MACOSX_DEPLOYMENT_TARGET\") + \".\")\nandroid {\n")
        let named = try xcode("Release", ["--build-only"] + gradle, ["PRODUCT_BUNDLE_IDENTIFIER": "com.example.fromXcode"]), its = try describe("release")
        // aapt2 writes "\" before a quote when it shows it.
        check("the values of Xcode", named.status == 0 && its.contains("package: name='com.example.fromXcode' versionCode='35' versionName='2.0'") && its.contains("application-label:'It's $HOME \\\"X\\\"'") && its.contains("name='\(AndroidApp.id).MainActivity'"), named.status == 0 ? its : named.text)
        check("the environment of Xcode is forgotten", named.text.contains("Gradle sees null, null."), named.text)

        waitForDevice()
        // On the device: installed and open, then ready for Xcode.
        // Without the release app, now or once it is over: Android refuses to put an older version in its place, even with `-d`.
        func uninstall() throws { try start(settings.adb, ["-s", device, "uninstall", AndroidApp.id]) }
        try uninstall()
        defer { try? uninstall() }
        let open = try deploy(copy, ["--device", device] + gradle, settings)
        check("installed and open", open.status == 0 && open.text.contains("\(AndroidApp.id) is open on \(device)"), open.text)
        var isRunning = false
        for _ in 0..<20 where !isRunning { isRunning = try !start(settings.adb, ["-s", device, "shell", "pidof", AndroidApp.id]).text.isEmpty; if !isRunning { Thread.sleep(forTimeInterval: 0.25) } }
        check("the app runs", isRunning)
        let debug = try deploy(copy, ["--debug", "--device", device] + gradle, settings)
        let folder = copy.appending(path: ".build/debugger"), said = (try? JSONSerialization.jsonObject(with: Data(contentsOf: folder.appending(path: "debugger.json")))) as? [String: String] ?? [:]
        check("ready to be debugged", debug.status == 0 && said["app"] == AndroidApp.id && said["device"] == device && said["page"]?.hasSuffix(".MainActivity") == true && said["server"].map(FileManager.default.fileExists) == true, "\(said) \(debug.text)")
        // The same choice, made by the configuration of Xcode.
        let followed = try xcode("Debug", ["--device", device] + gradle), final = try xcode("Release", ["--device", device] + gradle)
        check("Debug in Xcode", followed.status == 0 && followed.text.contains("is ready to be debugged on \(device)"), followed.text)
        check("Release in Xcode", final.status == 0 && final.text.contains("\(AndroidApp.id) is open on \(device)") && final.text.contains(":assembleRelease"), final.text)
        check("LLDB's file", ((try? String(contentsOf: folder.appending(path: "lldbinit"), encoding: .utf8)) ?? "").contains("salangane_lldb.py"))
        // LLDB would otherwise stop the app at each function Java compiles, thousands of times, and `lldb-server` can crash on Stop.
        let lldb = try start(URL(filePath: "/usr/bin/xcrun"), ["lldb", "-b", "-o", "command source '\(folder.appending(path: "lldbinit").path)'", "-o", "settings show plugin.jit-loader.gdb.enable"], forXcode: true)
        check("LLDB leaves Java's compiler alone", lldb.text.contains("plugin.jit-loader.gdb.enable (enum) = off"), lldb.text)
        return checks
    }

    private static let xcode = "App.xcodeproj/project.xcproj"

    /// An `Info.plist` as Xcode writes it, one font on each line from line 6.
    private static func plist(_ fonts: [String]) -> String {
        """
        <?xml version="1.0" encoding="UTF-8"?>
        <!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
        <plist version="1.0">
        <dict>
        <key>UIAppFonts</key><array>
        \(fonts.map { "<string>\($0)</string>\n" }.joined())</array>
        </dict>
        </plist>

        """
    }

    private func fontsInApp() throws -> Set<String> {
        Set(try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk.path]).text.split(separator: "\n").filter { $0.hasPrefix("assets/app/") && $0.hasSuffix(".ttf") }.map { String($0.dropFirst(11)) })
    }

    /// What an app can have next to its Swift: images Android can use or not, with difficult names, and fonts.
    private func addResources() throws {
        let png = try Data(contentsOf: copy.appending(path: "Sources/Common/Images.xcassets/flag.imageset/flag.png")), jpg = try Data(contentsOf: copy.appending(path: "Sources/Common/Images.xcassets/My Big-Photo 2.imageset/photo.jpg"))
        func add(_ path: String, _ content: String, _ files: [String: Data] = [:]) throws {
            let folder = copy.appending(path: "Sources/Common/\(path)")
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Data(content.utf8).write(to: folder.appending(path: "Contents.json"))
            for (name, data) in files { try data.write(to: folder.appending(path: name)) }
        }
        /// `images`: the name of a file, then what else is said of it.
        func image(_ path: String, _ images: [(String, String)], _ files: [String: Data]) throws {
            let list = images.map { "{ \"filename\": \"\($0.0)\"\($0.1.contains("idiom") ? "" : ", \"idiom\": \"universal\"")\($0.1.isEmpty ? "" : ", \($0.1)") }" }
            try add("\(path).imageset", "{ \"images\": [\(list.joined(separator: ", "))], \"info\": { \"version\": 1 } }", files)
        }
        func svg(_ content: String) -> Data { Data("<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"10.5\" height=\"20\">\(content)</svg>".utf8) }
        let square = "<rect width=\"10\" height=\"20\"/>", dark = "\"appearances\": [{ \"appearance\": \"luminosity\", \"value\": \"dark\" }]", light = dark.replacing("dark", with: "light")

        for name in ["switch", "9", "日本", "été 1", "a&b <c> 'd'", "shapes dot"] { try image("More.xcassets/\(name)", [("a.png", "")], ["a.png": png]) }
        try image("More.xcassets/renamed", [("a.png", "")], ["a.png": jpg])
        try image("More.xcassets/scaled", [("a.svg", "\"scale\": \"1x\""), ("b.svg", "\"scale\": \"2x\"")], ["a.svg": svg(square), "b.svg": svg(square)])
        try image("More.xcassets/themes", [("a.png", ""), ("b.png", light), ("c.png", dark)], ["a.png": png, "b.png": png + [1], "c.png": png + [2]])
        try image("More.xcassets/full", [("a.png", "\"idiom\": \"iphone\""), ("b.png", "\"idiom\": \"iphone\", \(dark)"), ("a.png", ""), ("c.png", "\"idiom\": \"ipad\""), ("d.png", "\"idiom\": \"ipad\", \(dark)")], ["a.png": png, "b.png": png + [1], "c.png": png + [2], "d.png": png + [3]])
        // What follows cannot be used, in part or at all.
        try image("More.xcassets/written", [("a.svg", "")], ["a.svg": svg("\n\(square)\n<text>a</text><filter id=\"f\"/>")])
        try image("More.xcassets/broken", [("a.svg", ""), ("b.svg", dark)], ["a.svg": Data("<svg".utf8), "b.svg": Data("<a/>".utf8)])
        try image("More.xcassets/cut", [("a.png", "\"scale\": \"1x\""), ("b.png", "\"scale\": \"2x\""), ("c.jpg", "\"scale\": \"3x\"")], ["a.png": png.prefix(60), "b.png": png, "c.jpg": jpg.prefix(20)])
        try image("More.xcassets/special", [("a.png", "\"display-gamut\": \"sRGB\", \"resizing\": {}"), ("a.png", "\"display-gamut\": \"display-P3\""), ("a.png", "\"locale\": \"fr\""), ("a.png", "\"width-class\": \"compact\""), ("a.png", "\"subtype\": \"tall\""), ("a.png", "\"appearances\": [{ \"appearance\": \"contrast\", \"value\": \"high\" }]")], ["a.png": png])
        try image("More.xcassets/lost", [("gone.png", "")], [:])
        try image("More.xcassets/mac", [("a.png", "\"idiom\": \"mac\"")], ["a.png": png])
        try image("More.xcassets/flag", [("a.png", "")], ["a.png": png])
        try add("More.xcassets/unreadable.imageset", "{")
        try add("More.xcassets/list.dataset", "{ \"data\": [{ \"filename\": \"a.txt\" }] }")
        // Every new app has this one, empty: not worth a word.
        try add("More.xcassets/AccentColor.colorset", "{ \"colors\": [{ \"idiom\": \"universal\" }] }")
        try write("Sources/Common/fake.ttf", "not a font")
        try write("Sources/Common/several.ttc", "ttcf")

        // Left out by the Xcode project, but one file that it takes back.
        try image("Hidden.xcassets/hidden", [("a.png", "")], ["a.png": png])
        try FileManager.default.createDirectory(at: copy.appending(path: "Sources/Common/Secret"), withIntermediateDirectories: true)
        for name in ["secret", "shown", "two words", "only for apple"] { try write("Sources/Common/Secret/\(name).txt", name) }
        // The fonts the iPhone loads: not the italic one, and one that is not there. Another target has another list.
        try write("App.plist", Self.plist(["DancingScript.ttf", "SalanganeTest-Regular.ttf", "Fonts/SalanganeTest-Bold.ttf", "Gone.ttf"]))
        try write("Watch.plist", Self.plist([]))
        try FileManager.default.createDirectory(at: copy.appending(path: "App.xcodeproj"), withIntermediateDirectories: true)
        try write(Self.xcode, """
            {
              "targets": [
                { "name": "App", "product-type": "application", "build-settings": { "EXCLUDED_SOURCE_FILE_NAMES": "more.txt", "INFOPLIST_FILE[sdk=iphone*]": "$(SRCROOT)/$(TARGET_NAME).plist", }, },
                { "name": "Watch", "product-type": "application", "build-settings": { "INFOPLIST_FILE": "Watch.plist", }, },
                { "name": "Android", "build-tool-arguments": "swift package android", "build-settings": { "EXCLUDED_SOURCE_FILE_NAMES": [ "$(inherited)", "Hidden*.xcassets", ], }, },
              ],
              "build-settings": {
                "EXCLUDED_SOURCE_FILE_NAMES": [ "$(MINE)", "\\"two words.txt\\"", ],
                "EXCLUDED_SOURCE_FILE_NAMES[sdk=iphoneos*]": "more.txt",
                "INFOPLIST_FILE": "Watch.plist",
                "INCLUDED_SOURCE_FILE_NAMES": "shown.txt",
                "MINE": "*/Common/Secret/s*.txt $(MINE)",
                "STRING_CATALOG_GENERATE_SYMBOLS": "YES",
                "SWIFT_VERSION": "6.0",
              },
            }

            """)
    }

    private func checkResources(_ result: (text: String, status: Int32), _ check: (String, Bool, @autoclosure () -> String) -> Void) throws {
        check("resources added without a word in Package.swift", !result.text.contains("no rule to process") && !result.text.contains("duplicate output file"), result.text)
        let assets = Set(try start(URL(filePath: "/usr/bin/unzip"), ["-Z1", apk.path]).text.split(separator: "\n").filter { $0.hasPrefix("assets/app/") && $0.hasSuffix(".txt") }.map { String($0.dropFirst(11)) })
        check("what the Xcode project leaves out", assets == ["data.txt", "more.txt", "shown.txt", "only for apple.txt"], "\(assets.sorted())")
        let fonts = try fontsInApp()
        check("only the fonts of UIAppFonts", fonts == ["DancingScript.ttf", "SalanganeTest-Regular.ttf", "SalanganeTest-Bold.ttf"], "\(fonts.sorted())")
        check("a font of UIAppFonts that is not there", result.text.contains(copy.appending(path: "App.plist").path + ":9: warning: UIAppFonts names Gone.ttf, which Android does not find"), result.text)
        let added = drawables.filter { file in ["flag", "mark", "my_big", "night", "ring", "shapes_dot.png", "slope", "tablet", "vector", "wide"].allSatisfy { !file.contains("/\($0)") } }
        check("images added", added == ["drawable-mdpi/image_switch.png", "drawable-mdpi/image_9.png", "drawable-mdpi/image.png", "drawable-mdpi/ete_1.png", "drawable-mdpi/a_b_c_d.png", "drawable-mdpi/shapes_dot_2.png", "drawable-mdpi/renamed.jpg", "drawable/scaled.xml", "drawable-mdpi/themes.png", "drawable-night-mdpi/themes.png",
            "drawable-mdpi/full.png", "drawable-night-mdpi/full.png", "drawable-sw600dp-mdpi/full.png", "drawable-sw600dp-night-mdpi/full.png", "drawable-xhdpi/cut.png", "drawable-mdpi/special.png"], "\(added.sorted())")
        func last(_ file: String) -> UInt8? { try? Data(contentsOf: converted.appending(path: file)).last }
        check("light, dark, telephone and tablet", last("drawable-mdpi/themes.png") == 1 && last("drawable-night-mdpi/themes.png") == 2 && last("drawable-night-mdpi/full.png") == 1 && last("drawable-sw600dp-mdpi/full.png") == 2 && last("drawable-sw600dp-night-mdpi/full.png") == 3, "")
        check("an SVG for Android", ((try? String(contentsOf: converted.appending(path: "drawable/scaled.xml"), encoding: .utf8)) ?? "").contains("android:width=\"10.5dp\""), "")
        let names = try String(contentsOf: converted.appending(path: "values/salangane_images.xml"), encoding: .utf8)
        check("the names of the catalog", names.contains("<item>\"a&amp;b &lt;c> \\'d\\'\"</item>") && names.contains("<item>\"été 1\"</item>"), names)
        let said = warnings(result).filter { !$0.hasPrefix("Images.xcassets") }.map { $0.replacing("More.xcassets/", with: "") }.sorted()
        let expected = [
            "SalanganeTest-Italic.ttf:1: ignored: App.plist does not name it in UIAppFonts, so the iPhone does not load it either",
            "broken.imageset/a.svg:1: ignored, Android's tool cannot convert this SVG: ", "broken.imageset/b.svg:1: ignored, Android's tool cannot convert this SVG: No <svg> tags found.",
            "cut.imageset/a.png:1: ignored: this image cannot be read", "cut.imageset/c.jpg:1: ignored: this image cannot be read",
            "fake.ttf:1: ignored: this font cannot be read", "flag.imageset/Contents.json:1: ignored: another image is already named \"flag\"",
            "list.dataset/Contents.json:1: ignored: Android cannot use the data of a catalog yet, only its images", "lost.imageset/Contents.json:1: ignored: gone.png is missing",
            "mac.imageset/Contents.json:1: ignored: it has no image for a phone nor a tablet", "scaled.imageset/b.svg:1: ignored: Android takes an SVG as a single file for every scale",
            "several.ttc:1: ignored: Android only takes .ttf and .otf fonts", "special.imageset/Contents.json:1: ignored: the parts to stretch, Display P3, languages, size classes, subtype, high contrast",
            "unreadable.imageset/Contents.json:1: ignored: this file cannot be read", "written.imageset/a.svg:3: ignored, Android's tool cannot convert this SVG: <filter> is not supported; <text> is not supported",
        ]
        // What is wrong in a broken XML file is said in the language of the Mac.
        check("each warning", said.count == expected.count && zip(said, expected).allSatisfy { $0.hasPrefix($1) }, said.joined(separator: "\n"))
    }

    /// The Android resources made from the catalogs.
    private var converted: URL { copy.appending(path: ".build/gradle/build/generated/res/convertImages") }
    private var drawables: Set<String> { Set(((try? files(in: converted)) ?? []).filter { !$0.hasPrefix("values") }) }
    private func files(in folder: URL) throws -> [String] { try FileManager.default.subpathsOfDirectory(atPath: folder.path).filter { !URL(filePath: $0).pathExtension.isEmpty } }
    /// "Images.xcassets/a.imageset/a.png:1: ignored…", in the order of their names.
    private func warnings(_ result: (text: String, status: Int32)) -> [String] {
        let start = copy.appending(path: "Sources/Common").path + "/"
        return result.text.split(separator: "\n").filter { $0.hasPrefix(start) && !$0.contains(".swift:") }.map { String($0.dropFirst(start.count)).replacing(" warning:", with: "") }.sorted()
    }

    /// The errors of a build, or the end of what was said.
    private static func useful(_ text: String) -> String {
        let errors = text.split(separator: "\n").filter { $0.contains("error:") || $0.hasPrefix("e: ") }
        return errors.isEmpty ? String(text.suffix(700)) : errors.prefix(8).joined(separator: "\n")
    }

    private var apk: URL { apk("debug") }
    private func apk(_ variant: String) -> URL { copy.appending(path: ".build/gradle/build/outputs/apk/\(variant)/AndroidApp-\(variant).apk") }
    private var gradle: [String] {
        let common = ["--", "--console=plain", "-Psalangane.cache=\(cache.path)"]
        guard let measured, let agent = Self.agent else { return common }
        // The code Gradle runs is not exactly the one that was compiled: JaCoCo keeps what it saw.
        return common + ["-Dorg.gradle.jvmargs=-Xmx3g -javaagent:\(agent)=destfile=\(measured.path)/gradle.exec,append=true,includes=io.github.frankois944.salangane.gradle.*,classdumpdir=\(measured.path)/classes"]
    }
    /// Only the Gradle that is measured: its agent, and the file it writes, are in its command line.
    private func stopGradle() {
        guard let measured else { return }
        let ours = "destfile=\(measured.path)/gradle.exec"
        _ = try? start(URL(filePath: "/usr/bin/pkill"), ["-TERM", "-f", ours])
        for _ in 0..<100 { guard (try? start(URL(filePath: "/usr/bin/pgrep"), ["-f", ours]))?.status == 0 else { return }; Thread.sleep(forTimeInterval: 0.1) }
    }
    /// Already there: the coverage of the app needed it.
    private static var agent: String? {
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".gradle/caches/modules-2/files-2.1/org.jacoco/org.jacoco.agent/0.8.15")
        return (FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL])?.first { $0.lastPathComponent.hasSuffix("-runtime.jar") }?.path
    }

    /// Where SwiftPM put the library of the app, as written for the debugger: the folder says how it was built.
    private func swiftBuilt(_ file: String) -> String {
        ((try? String(contentsOf: copy.appending(path: ".build/gradle/build/\(file).json"), encoding: .utf8)) ?? "").replacing("\\/", with: "/")
    }

    /// What Android will read in the app: its name, its version, its permissions.
    private func describe(_ variant: String = "debug") throws -> String {
        let versions = settings.adb.deletingLastPathComponent().deletingLastPathComponent().appending(path: "build-tools")
        guard let version = try FileManager.default.contentsOfDirectory(atPath: versions.path).filter({ !$0.hasPrefix(".") }).max(by: { $0.compare($1, options: .numeric) == .orderedAscending }) else { throw Failure("\(versions.path) is empty") }
        return try start(versions.appending(path: "\(version)/aapt2"), ["dump", "badging", apk(variant).path]).text
    }
    private func build() throws -> (text: String, status: Int32) { try deploy(copy, ["--build-only"] + gradle, settings) }
    private func tasks(_ result: (text: String, status: Int32)) -> String { result.text.split(separator: "\n").filter { $0.contains(":buildSwift") || $0.contains(":importKotlin") || $0.contains(":copyResources") }.joined(separator: ", ") }
    private func isUpToDate(_ task: String, _ result: (text: String, status: Int32)) -> Bool { result.text.contains("> Task :\(task) UP-TO-DATE") }
    private func exists(_ name: String) throws -> Bool { FileManager.default.fileExists(atPath: generated.appending(path: name).path) }
    private func write(_ path: String, _ text: String) throws { try text.write(to: copy.appending(path: path), atomically: true, encoding: .utf8) }
    private func replace(_ path: String, _ old: String, _ new: String) throws {
        let text = try String(contentsOf: copy.appending(path: path), encoding: .utf8)
        guard text.contains(old) else { throw Failure("\(path) no longer contains \(old)") }
        try write(path, text.replacingOccurrences(of: old, with: new))
    }

    /// The same app, somewhere it can be changed. What was built last time goes away: the first build must be a real one.
    /// But for the Swift made from Kotlin, which takes the longest to build: `importKotlin` sees by itself when it no longer holds.
    private func prepare(_ copy: URL) throws {
        let app = root.appending(path: "Plugin/Tests/App")
        for (folder, kept) in [(copy, ".build"), (copy.appending(path: ".build"), "Generated")] {
            for name in (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? [] where name != kept { try? FileManager.default.removeItem(at: folder.appending(path: name)) }
        }
        try FileManager.default.createDirectory(at: copy, withIntermediateDirectories: true)
        for name in ["Package.swift", "Sources"] { try FileManager.default.copyItem(at: app.appending(path: name), to: copy.appending(path: name)) }
        try AndroidApp.addResources(to: copy, from: root)
        let manifest = copy.appending(path: "Package.swift")
        try String(contentsOf: manifest, encoding: .utf8).replacing("path: \"../../..\"", with: "path: \"../../../..\"").write(to: manifest, atomically: true, encoding: .utf8)
    }
}

/// The files `android` writes, checked on the Mac.
struct ToolTests: Side {
    let root: URL
    func run() throws -> (text: String, passed: Bool) {
        let package = root.appending(path: "Plugin/Tests/Tool")
        let result = try start(URL(filePath: "/usr/bin/env"), ["swift", "test", "--package-path", package.path, "--enable-code-coverage"], forXcode: true)
        let lines = result.text.split(separator: "\n").map(String.init).filter { $0.contains("recorded an issue") || $0.contains("error:") || $0.contains("Test run with") }
        return (lines.joined(separator: "\n"), result.status == 0)
    }
    func measure() throws -> [(name: String, covered: Int, count: Int)] {
        let files = try JSONDecoder().decode(Coverage.self, from: Data(contentsOf: summary())).data.flatMap(\.files)
        let folders = ["AndroidProject": "DeployAndroid", "ManifestBlock": "DeployAndroid", "Devices": "DeployAndroid", "Sandbox": "DeployAndroid", "XcodeBuild": "DeployAndroid", "XcodeProject": "AddOverrides", "Checkup": "SetupAndroid", "Dependencies": "SetupAndroid", "Installer": "SetupAndroid", "Terminal": "SetupAndroid"]
        return files.compactMap { file in
            let name = URL(filePath: file.filename).lastPathComponent
            return folders[String(name.dropLast(6))].map { ("\($0)/\(name)", file.summary.lines.covered, file.summary.lines.count) }
        }
    }
    func lines() throws -> String {
        let folder = try summary().deletingLastPathComponent(), program = folder.deletingLastPathComponent().appending(path: "ToolTests.xctest/Contents/MacOS/ToolTests")
        let tool = try start(URL(filePath: "/usr/bin/xcrun"), ["-f", "llvm-cov"], forXcode: true, errors: false).text.trimmingCharacters(in: .whitespacesAndNewlines)
        return try lcov(URL(filePath: tool), folder.appending(path: "default.profdata").path, [program.path], forXcode: true)
    }
    private func summary() throws -> URL {
        let package = root.appending(path: "Plugin/Tests/Tool")
        return URL(filePath: try start(URL(filePath: "/usr/bin/env"), ["swift", "test", "--package-path", package.path, "--show-codecov-path"], forXcode: true, errors: false).text.trimmingCharacters(in: .whitespacesAndNewlines))
    }
}
