# Salangane

SwiftUI screens written once: the real SwiftUI on every Apple platform (iPhone, iPad, Mac, Apple TV, Apple Watch, Vision Pro), a replacement in Swift on Android, drawn by Kotlin. `README.md` is for the developer of an app: how to configure a project, interoperability (Java, Kotlin and Android's API from Swift, one interface for all platforms), what works, what does not work yet, in this order. Its lists are written by hand: a feature added, or a limit found, changes them in the same commit. Every piece of code in it has been built.

## Commands

```bash
xcodebuild -project Example/Example.xcodeproj -scheme Example -destination 'generic/platform=iOS Simulator' build
# the others: -scheme Example with 'generic/platform=macOS', 'tvOS Simulator' or 'visionOS Simulator', and -scheme ExampleWatch with 'watchOS Simulator'.
# If Xcode does not offer the destination (missing simulator): -target Example -sdk appletvsimulator, xrsimulator, macosx, or -target ExampleWatch -sdk watchsimulator
cd Example && swift package --disable-sandbox android    # builds everything, installs and opens; --emulator to start an emulator if no device is ready, --build-only to only build, --release for the release app, --debug to install a version Xcode can debug
cd Example && swift package --disable-sandbox setup     # what this Mac still needs to build for Android; asks about each thing whether to install it. --install takes everything
swift package --disable-sandbox test-salangane                  # at the root: every test, on an Android device and in the iPhone simulator. See "Tests"
```

`android` and `setup` run in the folder of an app that depends on Salangane, next to its `Package.swift`: here, `Example`. At the root, which is Salangane itself, they stop and say so. `test-salangane` is the opposite: only at the root.

`Example/AndroidApp/local.properties` says where the Android SDK is (`sdk.dir`); the other tools are looked for in the places of "`setup`". Ask before downloading a tool or a library. A change comes with its tests, by the protocol of "Tests".

## Rules

- Everything is in English: code, comments, file names, strings, messages, documentation. No French.
- A file in `Example/Sources/Common` never changes to suit Android. If it does not build, or looks different, the fix goes in `Plugin/Sources/`. That is the whole promise of the project.
- Common code builds on every Apple platform and on Android: after changing it, build them all.
- Screens have no `#if`: what SwiftUI does not have everywhere on Apple's side goes in `Common/Adaptations.swift`. A fixed size must fit on a watch.
- The example shows what Salangane can do: one screen per subject in `Common` (`ControlsDemo`, `LayoutDemo`, `ChartDemo`, `GestureDemo`, `WindowsDemo`, `StateDemo`…), listed by `Destination` in `Home.swift`, and in `README.md`. They are sketches, apart from `Gallery.swift`, which the tests photograph. One that does not build on every side stays out, and is written in `Plugin/PLAN.md` (4.12).
- What is specific to a platform goes in its folder of `Example/Sources` (`Android`, whose Kotlin is in `AndroidApp/src/main/kotlin/bridge`; `Apple` for all of Apple's, and inside it `iOS`, `macOS`…; inside `iOS`, `iOSDevice` and `iOSSimulator` if needed; a few lines only need an `#if os(…)` in `Apple/CurrentPlatform.swift`, never `canImport(UIKit)`, also true on the watch), behind the `Platform` protocol: the equivalent of expect/actual.
- A view that is not the same on each side does not go through `Platform`: the same name and the same `init` in `Apple` and in `Android`, as `PlatformBadge.swift` does, and the screens of `Common` write it without `#if`. Missing on one side, that side does not build. Never the same name in `Apple` and in `Apple/iOS`: iOS compiles both.
- Importing Kotlin and Java into Swift is at the heart of the project, like `cinterop` in KMP. It goes through `swift-java` (task `importKotlin`), not through hand-written JNI, which is reserved for the engine. The app's Kotlin arrives in the `KotlinImporter` module, an Android library in its own (`Firestore`).
- Android's own classes are imported by name, in the same place: `.kotlin("AndroidSDK", "android.bluetooth", "android.bluetooth.le", "android.os.Build")`. A package comes without those inside it, a class with the ones nested in it; a function that mentions a class nobody asked for is left out, and written in the journal next to the module. Without a name, only `Context` comes. Java's own classes are read from the Mac's Java: they are taken one by one (`java.util.UUID`, called `JavaUUID` in Swift, which Bluetooth needs), never by package. Swift answers an interface with `callback`, and an abstract class too (`ScanCallback`), or one named `…Callback` that is not abstract (`NetworkCallback`), when it can be made without any value: `ContentObserver`, which wants a `Handler`, and the abstract classes of the libraries still need Kotlin. A function that throws without declaring it (a missing permission) closes the app, and nothing checks that a function exists on an older Android: test `Build.VERSION.SDK_INT` first.
- Android's usual subjects have a short name, mixed with the others: `.kotlin("AndroidSDK", .bluetooth, .wifi, .audio, .video, "android.nfc")`. They are the cases of `AndroidAPI`, in `Extensions.swift`, with the few classes from elsewhere their functions need. An app adds its own above the block: `extension AndroidAPI { static let nfc = names(["android.nfc", "android.nfc.tech"]) }`. Two subjects that share classes go in the same module, or in one that `uses` the other. They bring no permission: the comment of each case names them. A new subject is added to the module of `Plugin/Tests/App`, with a check in `Checks.swift`: a name Android does not have stops the build.
- An app can have several `.kotlin(…)`. A class imported by two of them is two types for Swift: `importKotlin` notices it, and `sayWarnings` repeats it on every build, at the line of `Package.swift`. `uses: ["AndroidSDK"]` takes the classes from the other module, which is imported first. The name of a module that already exists, and the app's Kotlin imported twice, stop the build at once (`SwiftPackage.kt`).
- No script to run by hand to make an app: everything starts from `swift package`, and what gets built is in the Gradle tasks. The only exception is `swift-java.sh`, for whoever maintains the project.
- This file is updated with every feature added or changed, in the same commit: what it says must always be true.
- The Xcode project (`Example.xcodeproj/project.xcproj`, in JSON) is the reference for the resources and their settings: Android follows it, never the other way round. It does not list files one by one: what counts is the `Sources` folder, minus its exclusions (`EXCLUDED_SOURCE_FILE_NAMES`). A setting that changes what the code can write must have the same effect on Android, as `STRING_CATALOG_GENERATE_SYMBOLS` does.
- What is planned and not done yet is in `Plugin/PLAN.md`: check off a step there in the commit that finishes it.
- `Plugin/` knows no app: no name, language, size or font. What depends on the app is a setting (`SwiftUIPage`).
- At the root, only `Package.swift`, `swift-java.sh`, `Example/`, `Plugin/` and the usual files of a repository. All the code of the tool goes in `Plugin/`.
- The developer of an app only has to write `Package.swift`, their Swift and their Kotlin. The Android project, `AndroidApp`, next to `Package.swift`, belongs to the app and is kept in its repository: `android` creates it from `Plugin/DeployAndroid/Template/AndroidApp` when it is missing, and never changes it afterwards. It holds the app's Kotlin: to have it created again, keep `src/main/kotlin/bridge`, and the rest is written around it. See "The Android project".
- What is built or generated stays in `.build`: `.build/gradle` for Gradle, `.build/Generated` for the imported Swift. Never in the sources, nor in `AndroidApp`.
- Minimums: iOS 16 and its equivalents (in the Xcode project), Android 7. Android's is written in three places, to change together: `SalanganeApp.kt`, `Plugin/Android/Kotlin/build.gradle.kts` (`minSdk`) and `SwiftTask.kt` (`android24`).
- The "Tablette DoReMi" emulator and the "iPad Tests DoReMi" simulator are also used by another app: do not stop them, and check that the example is in front before sending a gesture.

## How it works on Android

- Swift computes everything: the view tree (`Node`), their place (`Box`), then a list of numbers (`Renderer`, in `Host.swift`). `Drawings.kt` replays it. The commands are the same on both sides: change them together.
- `Bridge.swift` and `Bridge.kt` are tied by their names, Java package included (`io_github_frankois944_salangane`). Renaming the project means changing both.
- The app's `@main` generates a `main` function, which `Bridge.swift` calls at launch: it stores the app in `Launch.root`.
- Swift only calls Kotlin (`AndroidSystem.kt`) from the main thread.
- Translated texts are in `SalanganeTexts`, apart from `SwiftUI`: a module without screens only imports Foundation. In the app's `Package.swift`, it asks for the `SalanganeTexts` product and the `SalanganeOverrides` plugin. The reference is Apple's Foundation: `locale:` only changes the numbers and the plural rule, only `LocalizedStringResource.locale` changes the language, and a missing translation shows the key.
- Plurals (`Plurals.swift`) follow the rules of ICU, the library Android's Foundation already contains (`_FoundationICU`), as on Apple's side: every language works, with no table to maintain. A `zero` written in the catalog is used in every language.
- Typed keys (`Text(.sheetHint)`) are written by Xcode's own tool, `xcstringstool`, which `Plugin/AddOverrides` calls for the catalogs that have keys added by hand (`"extractionState" : "manual"`): only those need Xcode. Only the app's module has them, because only its catalogs reach the device. Without an Xcode project next to `Package.swift`, they are always written.
- Images and fonts have their own section below: "Images and fonts".
- The Swift app lives as long as the process. Android can recreate the page (language, memory): the new one finds the same `Host`, and the numbers of the texts (`Texts`) must stay valid.

## As on the iPhone

- What SwiftUI does not say (the size of a switch, the gray of a disabled button, the space between two sections) was measured on an iPhone, never guessed. A size is confirmed on Apple's side by `Plugin/Tests/Common/ControlSizeTests.swift`; a color, which Apple does not let a test see, was read in a picture of an iPhone, and is kept by `ControlColorTests` in `Engine`.
- `Texts.kt` lays a text out 48 times larger (`FINER`), then draws it smaller: Android counts in whole points, Apple in thirds. The lines of a font have Apple's heights, checked on both sides with `LineSamples`; those of the system's font are Apple's own numbers, since the letters are not the same.
- Colors are mixed in Oklab, by `mix` as well as in gradients (`Gradient.perceptual`), as Apple does, except in a `Canvas`.
- A `Canvas` mixes its colors apart (`Renderer.layerApart`), then goes on the page: on a white page nothing shows it, on a dark one everything does. Before Android 10, whose multiply would erase the drawing, it is still mixed with the page.
- The grays of the system are in `Colors.swift`, some of them see-through, with another opacity in the dark. `.secondary`, `.tertiary`… written alone are levels (`HierarchicalShapeStyle`): a share of the color chosen around, and a gray without any. `Color.secondary` is always the gray.
- The icon of a `Label` is centered on the capitals of its first line (`VerticalAlignment.capitals`), not on its baseline.
- A guide written with `alignmentGuide` goes through what surrounds one view (`Box.guide`, moved by the place of the content: `Wrap.room`), and through a stack of one view. A stack of several views only lets the lines of texts through: the first from the top, the last from the bottom. `ignoresSafeArea`, a `GeometryReader`, a `ScrollView` and a `LazyVGrid` let nothing through. A `ZStack` is as large as what the guides push apart (`Lineup`). For who aligns on the text, a control without a text (switch, stepper, slider, progress) has its first line at its top and its last one at its bottom (`ControlBox`).
- A box remembers its guides as it does its sizes: `measuresHold` compares both, because a guide can change without the size.
- In a `List` or a `Form` (`isInList`), a control does not make its row higher, and a menu shows its label. `isInForm` is there for the only difference known between them: the height of a slider.
- A symbol is our own drawing, fitted in the place Apple's takes: `sizes`, in `Symbols.swift`, holds that place, its baseline and the limits of its ink, in a font of 100 points, and nothing of the drawing. A new symbol needs its line there, otherwise a test fails.
- How the switch, the slider and the buttons of an iPhone move, their glass, and the design from before it, are measured in `Plugin/MEASUREMENTS.md`. Ours do not follow it yet: see 4.10 in `Plugin/PLAN.md`.
- Two designs, and no other: Liquid Glass (iOS 26 and later, compared with the newest iOS) and the one from before it (compared with iOS 18). `SwiftUIPage.liquidGlass` chooses, once per page; it arrives with `Bridge.resize` (`SystemLook`), like the theme, then in the environment (`hasLiquidGlass`). It is always on unless the app says otherwise: nothing chooses by the version of Android yet.
- A color of the system holds both designs, each in light and dark (`Color.system(…, old:)`), and `resolved(in:)` takes the right one. A new color of a control is read on both iPhones; when only its shape changed, it has no `old`.
- What still differs is written in `Plugin/PLAN.md`: corners that are plain arcs, letters of the system's font, a few symbols, the glass of the buttons of a bar.

## The edges of the screen

- A page that scrolls starts below the clock and the title bar, but is drawn up to the edges of the screen, and of a sheet. `ScrollBox` draws in `extended(frame, .all)`, which adds the margins of each box around it (`Box.pageMargins`: the page, the title bar, `safeAreaInset`). Those of the way it scrolls stop there: its own content does not see them again.
- The title bar is 54 points high, 70 in a sheet, and draws nothing over a page at rest. From the first point scrolled (`isScrolled(under:)`), what goes under it is blurred, behind a veil, with a thin line at the bottom. Without a bar, or with a hidden one, the blur is under the clock: no veil, and it fades towards the bottom. A bar put with `safeAreaInset` has none.
- What is behind the title bar cannot be touched, nor scrolled from there: the bar answers for its whole place (`NavigationBox.hit`). Under the clock alone, the page can be touched.
- `Renderer.glass` writes the command: the place, the color of the page, the kind, then what is under the bar, with its length, because Kotlin plays it twice. That color is the last one that fills the whole bar before the page starts to scroll (`startsScrolling`): a `background`, a `Color` in a `ZStack`, the gray of a `List`. A `ScrollBox` that forgets to say it starts would give the veil the color of a row.
- `Glass.kt` draws the blur, only since Android 12 and with the graphics card. Elsewhere, the picture of a view made by a test included, the page stays sharp behind the veil. The formula of the veil and the widths of the blurs were read on an iPhone, on plain pages and on edges between black and white: do not adjust them by eye. A bar is sharper in its last 20 points; between the two widths, what is black spreads 10 levels out of 255 too much, and what is white as much too little.

## Light and dark

- The device's theme arrives with `Bridge.resize` (`SystemLook`), at launch and when it changes. `Host.update` then builds the page again from the top, with its state: it must not write into the environment of each node, which would erase what a part of the page chose for itself.
- `preferredColorScheme` is a wish (`SchemeWish`) for the whole window, not for the view: `Host.chooseThemes` looks for the one that counts, among the visible views, as Apple does. The outermost decides, even with `nil`; side by side, the first one that asks for something. A sheet follows its page unless it asks for its own.
- `Platform.forceTheme` tells Kotlin, for the clock and the battery (`SwiftUIPage.bars`, which the app can still replace). That style reads the theme each time it is asked: `enableEdgeToEdge` keeps the first one it receives, and applies it again after every change of the device. A page made again by Android is told again (`Host.redraw`).
- A color of the system holds its light and its dark version: it is drawn only after `resolved(in:)`, gradients included. `argb` alone is the light one.
- An iPhone test window (`Stage`) cannot open a sheet: what sheets do was read in a real app, and is written in `Engine/ThemeDrawingTests.swift`.

## Images and fonts

- They are in `Common`, like the texts, with nothing to declare in `Package.swift`: images in an asset catalog (`.xcassets`), fonts as `.ttf` or `.otf` files. The extensions of `Package.swift` exclude every resource of the sources by themselves; a file added later is seen because Gradle has the manifest read again when the files of the package change (`SALANGANE_FILES`).
- **No conversion**: a file reaches the device byte for byte, or not at all. PNG and JPEG are copied (`isCrunchPngs = false`, otherwise Android writes the PNGs of the release app again), color profile included: Android follows it since Android 8, Android 7 shows Display P3 colors a little duller. The only exception is SVG, turned into a `VectorDrawable` by Google's own tool, `Svg2Vector`, already in the libraries of Android's Gradle plugin (`sdk-common`: its number is the plugin's plus 23, change both together).
- What Android cannot show as Apple does is left out, and the build goes on: another format (PDF, HEIC…), a photo turned by its Exif orientation, an SVG with a part the tool does not know, languages, high contrast, size classes, parts to stretch, the colors, data and symbols of a catalog, a font that is not `.ttf` or `.otf`. Each gives a `path:line: warning: ignored…`, the form Xcode shows next to the file. While there is one, the task runs again on every build (`ResourceTask.kt`): a warning seen only once would be forgotten.
- `convertImages` (`ConvertImages.kt`) writes Android resources in `.build/gradle/build/generated/res`: 1x, 2x and 3x become `mdpi`, `xhdpi` and `xxhdpi`, the dark appearance `night`, and iPad `sw600dp`, only when there is another image for it, always with both themes: Android looks at the size before the theme. The kind of a file is read in its first bytes, not in its name.
- A drawable has a name Android accepts (`Shapes/My Dot` becomes `shapes_my_dot`), and `values/salangane_images.xml` holds the names of the catalog, which Swift uses. `Images.kt` reads them. The arrays exist empty in the Kotlin library, for an app without images.
- Swift only knows the number, the size in points and the "template" mark of an image (`Images.swift`, asked for once per name and theme). Kotlin decodes and draws it. A `VectorDrawable` is drawn once for each size it has on the screen: Android keeps a single picture per drawing, and the smaller ones of a page would have rough edges.
- Typed names (`Image(.logo)`) are written by Xcode's own tool, `actool`, which `Plugin/AddOverrides` calls; only the images are kept from it. `ASSETCATALOG_COMPILER_GENERATE_ASSET_SYMBOLS` set to `NO` in the Xcode project turns them off on Android too. An image left out by the build keeps its name: it is then missing on the screen, with a line in the log.
- Resources follow the Xcode project: `EXCLUDED_SOURCE_FILE_NAMES` and `INCLUDED_SOURCE_FILE_NAMES` of the target that starts `android`, then of the project, without the settings of one SDK (`[sdk=…]`). `XcodeProject.kt` (Gradle) and `XcodeProject.swift` (`AddOverrides`) follow the same rules: change them together. Without an Xcode project, everything is taken.
- A font is found by the names written in it, PostScript, full or family, without looking at capitals, as Apple does (`Fonts.kt`). Then the nearest weight of the family is taken; nothing is made bold or slanted artificially, and `bold()` and `italic()` are applied in Apple's order. Variable fonts work. `.system` stays the font of the device: Apple's license keeps San Francisco for its own platforms.
- On Apple's side, a font must also be in the `Info.plist` (`UIAppFonts`, and `ATSApplicationFontsPath` on the Mac): Xcode has no build setting for it, hence `Example/Info.plist`, merged with the generated one. The license of a font goes next to it.

## `setup`

- `Plugin/SetupAndroid` looks at what the build needs (processor, Xcode, Swift tools, Java, Android SDK, device, disk) and says how to get what is missing. In a terminal, it then asks about each of them (yes, no, or another folder) and installs only what is agreed to; `--install` installs everything without asking, in the usual folders. It fails when something is missing; what only deserves advice (`!`: no device, little space, a part Gradle downloads by itself) does not count.
- `Installer.swift` downloads Swift, its Android SDK, the NDK, a JDK and Google's command line tools, whose `sdkmanager` brings the rest of the Android SDK. It never replaces what is there, goes on with a download that stopped (`~/Library/Caches/Salangane/downloads`), checks each file before opening it, and opens it on the side before moving it in one go. Xcode and an emulator remain to be installed by hand.
- Where the tools are looked for, in this order. Only the exact version of `dependencies.json` counts:
  - Swift: Swiftly's folder (`SWIFTLY_TOOLCHAINS_DIR`, or `~/Library/Developer/Toolchains` without it), then the chosen folders;
  - its Android SDK: Swiftly's folder too, then SwiftPM's (`~/Library/org.swift.swiftpm/swift-sdks`), then the chosen folders, and `sdk` in them. Swiftly itself does not install it;
  - the NDK: `ANDROID_NDK_HOME`, `ANDROID_NDK_ROOT`, `ndk` in the Android SDK, then the chosen folders. A variable that leads to another version is said (`!`), and not used;
  - the Android SDK: `sdk.dir` in `local.properties`, `ANDROID_HOME`, then `ANDROID_SDK_ROOT`, as Android's own Gradle plugin does.
- Salangane has no folder of its own for the tools. The chosen folders are those of `SWIFT_ANDROID_TOOLS`, then of `swift.tools` in `local.properties`, separated by ":": `setup` writes there the ones given as an answer. Java has no other folder: macOS and Gradle would not find it. This order is written three times, to change together: `Places` in `Dependencies.swift`, `Places.kt` and `swift-java.sh`.
- `--install` puts Swift and its Android SDK in Swiftly's folder, the NDK where Google's tools do (`ndk/<full version>` in the Android SDK), the Android SDK where Android Studio does (then written in `AndroidApp/local.properties`), and Java where macOS looks for it.
- The Swift SDK holds links to one NDK, for every app of the Mac: `setup` makes them again when they lead to another one than the one found.
- An app opened from the Dock (Xcode, Android Studio) does not see the variables of the terminal: only the usual folders and `local.properties` work there.
- Google's license covers the NDK and the Android SDK: only the developer accepts it, by answering or with `--accept-licenses`. Never accept it for them.
- SwiftPM keeps the keyboard and starts a command in the background, where reading the terminal fails: `Terminal.swift` opens `/dev/tty` and takes the foreground for the time of a question. Without a terminal (Xcode, a server), nothing is asked.
- `Checkup.swift` looks, tested in `Plugin/Tests/Tool`. Everything it looks for or downloads is in `Plugin/dependencies.json`.
- `Plugin/dependencies.json` is the only place for the versions of Swift, its Android SDK, the NDK, Java and Google's command line tools. `setup`, `test-salangane`, Gradle (`toolVersion` in `SwiftTask.kt`) and `swift-java.sh` read it. To change a version:
  1. change `version`: `{version}` in `url` follows. `swift` and `swiftSDK` go together;
  2. replace `checksum` with the one the author publishes. Without any, download the file from its official address and use `shasum -a 256`. Google's SHA-1, in `https://dl.google.com/android/repository/repository2-3.xml`, is accepted too. `checksumFrom` is a comment, which nothing reads: say there where the checksum comes from;
  3. for Swift or the NDK, run `./swift-java.sh` again (see "Pitfalls");
  4. run `test-salangane`.
- What Gradle, its Android plugin and Xcode accept is in `Accepted` (`Dependencies.swift`), compared with Gradle by a test.
- `android` and the Gradle plugin name this command when a tool is missing (`SETUP_HINT` in `SwiftTask.kt`).
- Every command starts with `Sandbox.check`, before anything else: inside SwiftPM's sandbox, it stops at once and says the exact command to run with `--disable-sandbox`. A test refuses a command of `Package.swift` that forgets it. It tries to write outside the package, because `--allow-writing-to-package-directory` opens the package only.
- `Devices.swift` and `Sandbox.swift` are in `Plugin/DeployAndroid`, `Dependencies.swift` in `Plugin/SetupAndroid`; the other commands have links to them, because SwiftPM plugins cannot share a module.

## The Android project

- `AndroidApp` is a single Gradle module: `build.gradle.kts` and `src` are next to `settings.gradle.kts`, without an `app` folder. It stays as small as possible, because an existing one is never updated: the logic, and every default value, go in `Plugin/Android/Gradle/`. A newer plugin must still build a project created by an older one: do not remove or rename what the template relies on (the two plugins, `@string/salangane_name`, `@style/Salangane`, `SwiftUIPage`, `salangane.dir`).
- The identifier, the name, the version, the build number and the permissions come from `Package.swift`, read by the Gradle plugin on every build (`SwiftPackage.kt`). They are default values: what the project writes in `android { }` or in its manifest wins. Permissions are added to those of its manifest.
- `AndroidApp/src/main/kotlin/MainActivity.kt` starts the app: it loads the Swift library, and the developer changes it as they like, before or after that. It is not created when the folder of the app's Kotlin already has a `MainActivity`. The manifest names it in full: a new identifier in `Package.swift` does not lose it.
- The theme is in the Kotlin library, where the app can replace it.
- The project has its own `gradlew`, copied from `Plugin/Android/Gradle`, for Android Studio and IntelliJ. `android` uses Salangane's: after an update of Salangane that needs a newer Gradle, change the address in the project's `gradle-wrapper.properties`.
- The app's Kotlin goes in `AndroidApp/src/main/kotlin/bridge`. `androidSettings` can name another folder, from the one of `Package.swift`, with `kotlin:`; a `res` folder and an `AndroidManifest.xml` found in it are taken too. The usual folder is written twice, to change together: `Extensions.swift` and `AndroidProject.swift`. The rest of `AndroidApp/src/main/kotlin` is built and imported as well. The app's Java goes in `AndroidApp/src/main/java`, and arrives in `KotlinImporter` too: a `.java` file among the Kotlin ones is ignored without a word.
- The Swift that is only for Android is in `Sources/Android`, unless `sources:` of the app's target names another folder: `sources: ["Common", "Droid"]`. Outside `Sources`, `path: "."` makes every folder start from the one of `Package.swift`: `sources: ["Sources/Common", "AndroidApp/src/main/swift"]`. `Extensions.swift` excludes what is next to them. In Xcode, the name is in `FOLDER_ANDROID`; a folder outside `Sources` is added to the project instead, for the `AndroidCode` target only.
- `AndroidApp/local.properties` stays outside the repository. The developer writes there where the Android SDK is, and `android` adds where Salangane is (`salangane.dir`). Older apps have a `local.properties` next to `Package.swift`: if it is there, its lines are copied and come first. Without it, Gradle asks to run the command once.
- `AndroidApp/gradle.properties` turns on Gradle's build cache and its configuration cache. Our own tasks (`buildSwift`, `importKotlin`) stay out of the build cache: what they write holds paths of this machine, and SwiftPM has its own.
- Signing: `AndroidApp/keystore.properties`, outside the repository, is read by the template. Without it, the release app is signed with the debug key, only to try it: stores refuse that key, and Android refuses to replace an app signed with another one.
- Each version of the app has its own `importKotlin` and `buildSwift` (`importKotlinRelease`, `buildSwiftRelease`): the debug ones keep the short names. They write the imported Swift in the same folder, so one version is finished before the next one starts (`mustRunAfter`). The Swift of the release app is built in release, and the debug app's in debug, which takes much less time to build; `-Psalangane.swift=release` optimises it.
- `android` tells Gradle and Kotlin to keep their notes in `.build/gradle` (`--project-cache-dir`, `kotlin.project.persistent.dir`). Started another way, Gradle leaves `.gradle` in `AndroidApp`, and its reports in `AndroidApp/build` when it cannot read the project: its `.gitignore` ignores them.

## The build settings of Xcode

- The `Android` target gives its settings to `android` (`pass-build-settings-in-environment`), and `XcodeBuild.swift` reads them. `XCODE_VERSION_ACTUAL` and `CONFIGURATION` together say that Xcode is there: without them, or in an app whose target does not give its settings, nothing changes.
- `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` and `INFOPLIST_KEY_CFBundleDisplayName` win over the version, the build number and the name of `Package.swift`. The identifier stays the one of `Package.swift`, unless `PRODUCT_BUNDLE_IDENTIFIER` is set on the `Android` target. From the terminal, `Package.swift` applies: the two ways of building can give different versions. What the Android project writes in `android { }` still wins over both.
- The `Android` target only sees the settings of the project and its own: a version written on the target of the iOS app does not reach it.
- They go to Gradle as `-Psalangane.version`, `build`, `name` and `id`, after `-Psalangane.xcode=true`, which only says that Xcode builds; all are read in `SalanganeApp.kt`. The namespace and the page keep the identifier of `Package.swift`.
- `CONFIGURATION` chooses: a name with "debug" or "development" does as `--debug`, any other as `--release`. An option wins over it, so the target must not pass `--debug`. The debugger needs Debug: Android does not let anyone into a release app.
- Before it starts anything, the command takes out of its environment what Xcode chose for Apple's platforms: `SDKROOT`, `TOOLCHAINS`, `DEVELOPER_DIR`, the `…_DEPLOYMENT_TARGET`, and Xcode's own folders in `PATH`. The first `swift package` receives them, and works with them.
- "Clean Build Folder" runs the target too (`ACTION` is `clean`): the command then stops at once.

## The Android folder in the editor of Xcode

- Completion, quick help and jumps in `Sources/Android` need a target that owns these files: `AndroidCode`, a library for the Mac that nothing ships. The targets of the Apple platforms do not depend on it. The `Android` scheme names it, for Analyze only, so Run does not build it: Xcode's editor only looks at the targets of the chosen scheme, and showed nothing without that line. Choose the `Android` scheme to work in this folder.
- It is for the Mac on purpose. Xcode's editor only reads modules written by its own compiler, and macOS keeps it from loading the SourceKit of swift.org: choosing that toolchain on a target changes nothing.
- `prepareXcode` (`PrepareXcode.kt`) writes those modules in `.build/xcode` after each `importKotlin`, when there is an Xcode project and Xcode builds (`-Psalangane.xcode=true`): swift-java's own, from the sources in its archive (`swift-java.sh` puts them there), `SalanganeKotlin`, then those of `.kotlin(…)`. Without the bodies of the functions, to be quick. It never stops the build: a failure is a warning, as with an archive made before those sources were in it.
- Only Xcode's builds wait for them: they took about 50 seconds of a first build of 2 minutes. So the imports are resolved after a first build started from Xcode (Run on the `Android` scheme), not before, and a change of Kotlin made since shows after the next one. The `Android` target must give its build settings, otherwise `android` does not know that Xcode is there. From a terminal, `-- -Psalangane.xcode=true` writes them too. A jump opens the Swift, generated or not; not the Kotlin behind it.
- In these files, SwiftUI is Apple's: a mistake that only Android sees appears when building.
- An app gets this by adding the same target to its project and to the scheme of its `Android` target: its `Sources` without `Apple`, `SWIFT_INCLUDE_PATHS` and the macro of `OTHER_SWIFT_FLAGS` in `.build/xcode`, macOS 15, and the name of the app's module in `PRODUCT_MODULE_NAME`.

## Tests

### Protocol: every new feature, every fixed bug

**A feature is not finished until it is completely tested.** The code coverage must be as high as possible, and never go down. In this order, without skipping a step:

1. **Both sides**, `Plugin/Tests/Common`: what an app sees (places, sizes, texts, values, order of the calls). The same test runs against Apple's SwiftUI, which decides what is right: write the expected value, then see it pass there. Every way to write the feature is called at least once (`LocalizedStringKey`, `LocalizedStringResource`, `String`, optional arguments).
2. **The engine**, `Plugin/Tests/Engine`: what Apple does not let us see (drawings, colors, fingers, windows, animations), with the limits: empty, disabled, too long, dark theme, large text, right after a change.
3. **What touches Android**: a change of the bridge, of the Kotlin, of a drawing or of the page gets its test in `Plugin/Tests/App`, in the real app. A new command of `Renderer` is replayed there and its pixels are read.
4. **What touches the build**: a change of `Plugin/Android/Gradle`, `Plugin/DeployAndroid`, `Plugin/SetupAndroid`, `AddOverrides` or of the extensions of `Package.swift` gets its scenario in `Plugin/TestSalangane/Build.swift`, or its test in `Plugin/Tests/Tool` for what needs no Gradle.
5. **The screen**, compared between iOS and Android: a component gets its place in `Example/Sources/Common/Gallery.swift`, in all its states, light and dark. Each part has a name (`.place("…")`). Its texts use the font of the example, `Salangane Test`, and its icons the catalog: the same files on both sides, so that a difference is a real one. Only `system` and `symbols` show the font and the symbols of each system. A place named `hole` is left out of the picture: the line of the system at the bottom of the screen. Look at both pictures in the report, not only at the numbers. A limit that is raised says why, next to it, in `Pictures.swift`.
6. **The coverage**: `test-salangane --coverage`, then read `Plugin/Tests/.build/coverage/uncovered.txt`. No line of the change may be in it, unless it cannot be reached; say then which one and why. Code that nothing calls is removed, not tested.
7. **Everything**, before a commit: `test-salangane` with no option, and the example built for every Apple platform.

A bug first gets the test that shows it, which must fail, and only then its fix. A test is never weakened to pass: either the expected value was wrong, and Apple's side proves it, or the code is. A test that needs an exact time, the network or a value that changes is made independent of it.

### Commands

```bash
swift package --disable-sandbox test-salangane --engine      # the engine on Android: the quickest, while working
swift package --disable-sandbox test-salangane --apple       # the common tests, against Apple's SwiftUI
swift package --disable-sandbox test-salangane --android     # the engine, the app that tests itself and the builds
swift package --disable-sandbox test-salangane --app         # only the app that tests itself
swift package --disable-sandbox test-salangane --build       # only the builds
swift package --disable-sandbox test-salangane --pictures    # only the screens, iOS against Android, with and without Liquid Glass. The report: Plugin/Tests/.build/gallery/index.html
swift package --disable-sandbox test-salangane --record      # keeps the pictures of today as Android's reference: only after having looked at them
swift package --disable-sandbox test-salangane --coverage    # everything, with the lines covered in Swift, in Kotlin and in the commands
```

### Where they are

- The command is in `Plugin/TestSalangane`, the tests in `Plugin/Tests`, a package of its own. The engine does not run on a Mac: our `CoreGraphics` hides Apple's there, and Foundation no longer builds.
- `Common` only uses the public SwiftUI and Foundation, and runs on both sides. Its images and fonts are in `Common/Resources`; `test-salangane` copies them into `App` (`addResources`), where git ignores them. The widths of `FontSamples.swift` are Apple's, checked there, then on the device.
- `Engine` sees inside our modules, only on Android. `Bench` replaces Kotlin: texts of a known size (a letter is half its size wide), a clock moved by hand, and a reader of the list of drawings, to change together with `Renderer` and `Drawings.kt`. The first drawing is the background of the page. A test on the size of a text goes there: in `Common`, nothing measures texts on Android.
- `App` is a small app (its `AndroidApp` is created again by every test, and not kept) that tests itself on the device, through the real bridge and the real Kotlin, with Android's own `Instrumentation` and no library. It is built by the real `android`, and its difficult name is on purpose.
- `Tool` checks on the Mac what `android` writes, and what `setup` finds on a made-up Mac. `Build.swift` builds a copy of `App` for real, changed between two builds: first build, nothing changed, Swift, Kotlin or a resource changed, images and fonts of every kind with an Xcode project that leaves some out, mistakes, wrong options, debugging.
- The app and the pictures are always tested on the same device, written in `TestDevice.swift` (1080x2400, 420 dots, Android API 37: the "Medium Phone" emulator). `test-salangane` finds it, starts it if needed and refuses another one; `--engine` takes any device. Changing it means looking at every picture again, then `--record`.
- `Devices.swift` finds the devices and starts the emulators, for `android --emulator` and for the tests (a link in `Plugin/TestSalangane`). It never stops an emulator. The name is optional after `--device` and `--emulator`: without it, the first of the list. The `Android` target of Xcode uses `--emulator`.
- Everything runs at the same time, except what needs the device: the pictures follow the app, and the builds wait for both (`waitForDevice`) before they install anything. Each part says its result as soon as it is over.
- What makes that possible: the app and the builds each have their own Swift in `Plugin/Tests/.build/swift` (`-Psalangane.cache`), the Kotlin library is built in the `.build` of each app, and the Gradle plugin, which they share, is built before they start (`warm`). What they both read or write is prepared before too (`AndroidApp.prepare`).
- What the commands refuse without building is tested in a copy of its own (`refusals`), next to the builds.
- The wait of `swiftBuild` is set to zero (`-Psalangane.pause`) only for the builds that pretend to lose the NDK: the others need it, because memory is short when everything runs at once. `LostNDKTests` checks the real one.
- With `--coverage`, the builds share one Gradle of their own, which writes what it measured when it stops: `stopGradle` stops that one only. The classes named `_Decorated`, which Gradle writes itself, stay out of the report: JaCoCo refuses two of the same name.
- A second run on the same device, from another copy of the repository for example, waits for its turn and says so (`Turn`, a lock in `~/Library/Caches/Salangane`).
- `Plugin/Tests/.build/times.txt` says when each program of the last run started and how long it took: read it first when the tests become slow.
- `References` holds Android's pictures: they only fit that device. A picture is compared with iOS (places, then colors), and with its reference, almost without tolerance.
- The pictures are compared with two iPhones, found by `Simulators.swift`: one with the newest iOS, for Liquid Glass, and one with iOS 18, for the design from before it, which an Android too old or too slow for the glass must follow. iOS 18 has to be installed (`xcodebuild -downloadPlatform iOS -buildVersion 18.6`, about 9 GB): without it, `--pictures` and the whole run stop before building. iOS 27 cannot replace it: `UIDesignRequiresCompatibility` does nothing there.
- Android is photographed in both designs too: the pages of the old one are opened with `--ez liquidGlass false`, which the example's `MainActivity` reads. It only has the colors of iOS 18 today, not its shapes nor its sizes: the limits of `oldLimits` say how far it still is, and go down with each part that is drawn. Only the screens Liquid Glass changed are there, those with the colors of the system included.
- iOS 18 shows a blank screen for longer when an app opens, and forgets where a page was scrolled when the app changes its theme at once: a picture of a single color is taken again, and the simulator itself changes its theme before a dark page. It is closed at the end, unless it was open.
- How two pictures are compared (`Picture.compared`): two dots per point; a flat color must be the same; on an edge or a letter, which each system smooths in its own way, half a point around is allowed. The share that differs is counted on what is drawn, not on the whole page: an empty background would hide a mistake. The limits (`limits`) are just above what is measured, and the same in light and dark.
- `--record` runs every test too, unless `--pictures` is given with it.
- When a test fails on Apple's side, the values it saw follow it, after "↳".
- The Gradle side of the coverage is in `Plugin/Tests/coverage.gradle` (JaCoCo 0.8.15).
- In the tests, Swift's main queue is not the main thread: an observed change arrives after `await stage.settle()`.

### SonarQube Cloud

`sonar-scanner`, at the root, analyzes the code with the settings of `sonar-project.properties`; a new folder of code at the root of `Plugin` is added there. `Example` is left out on purpose. The key comes from `SONAR_TOKEN`, never from a file. Automatic Analysis stays off on the site: Sonar refuses both at once. Nothing starts it after a push yet.

Run `test-salangane --coverage` first: it writes `Plugin/Tests/.build/coverage/sonar.xml`, the lines covered in Swift, C, Kotlin and Gradle, in Sonar's own format (`SonarReport.swift`, tested in `Plugin/Tests/Tool`). `sonar-scanner` sends that file as it is, even an old one: after a change of the code, measure again.

### What cannot be tested

Say it when it grows. Today: the code for older versions of Android than the device's (fonts, `multiply`, shape of the screen), `fatalError` that nothing should reach, and `DeployAndroid.swift` and `SetupAndroid.swift` themselves, which SwiftPM runs: the scenarios go through them, but their lines are not counted. The accessibility and the measurements of speed have no test yet.

## Pitfalls already met

- SwiftPM builds a module again when its files are written again, even with the same text: `importKotlin` keeps the Swift of a module while what it comes from has not changed (the classes asked for, their libraries, the plugin; the app's classes only for the module that holds them), and notes it in `.build/Generated/<module>.stamp`. The tests keep that folder of their copies from one run to the next.
- Content that SwiftUI calls later (`ForEach`, `GeometryReader`, a sheet) is read inside `node.tracking`, otherwise the screen is not rebuilt when a value changes.
- The eventfd of Dispatch's main queue is drained on every wake-up (`CJNI.c`), otherwise the processor spins for nothing.
- `UserDefaults` crashes on Android when writing some lists: `SavedDefaults` replaces it.
- A name declared in the app's module wins over Foundation's; in another module, it would be ambiguous. That is why `Plugin/Android/Overrides` is compiled inside the app, copied by the build plugin `Plugin/AddOverrides` (product `SalanganeOverrides`), which `androidSettings` asks for: the app has nothing to declare. A quick test is misleading: on a Mac, or with a member that only our type has, the ambiguity does not show.
- The device's languages come from `LocaleList.getDefault()`: the list in `resources.configuration` is reordered according to the translations of the Android libraries, and Welsh became English.
- SwiftPM from swift.org points `DEVELOPER_DIR` at itself: a build plugin that calls `xcrun` must first forget it.
- A function in `Overrides` only hides Foundation's with exactly the same signature: otherwise both remain, and the call is ambiguous (`NSLocalizedString`).
- A closed page must no longer ask for frames: it would swallow the first drawing of the next one, which would stay empty (`Screen.onDetachedFromWindow`).
- A module named after one of Apple's misleads `canImport` in every library built with it: `os` made `swift-java` fail. Hence its separate product, `SalanganeOS`. `UIKit`, `SwiftUI` and `CoreGraphics` can do the same with others.
- `swift-java` 0.7.0: one `--cp` per path, or it crashes; it needs every library, even indirect ones. Its version is only written in the addresses of the root `Package.swift`: `swift-java.sh` takes the latest one published, or the one given with `--version`.
- Gradle builds the Swift in `~/Library/Caches/Salangane`, shared by all apps (but those of the tests, see "Tests"), and not in `.build`: `swift package android` already holds `.build`, and a second SwiftPM would wait there forever.
- The `ANDROID_…` and `KOTLIN_IMPORT` settings go through a C setting, reserved for OpenBSD so that the compiler does not read them: an apostrophe in the name bothered it.
- The extensions at the bottom of an app's `Package.swift` come from `Plugin/DeployAndroid/Template/Extensions.swift`: change that file, `android` copies it. Add rather than rename, otherwise existing apps have to fix their manifest: `KotlinImporter` is hard-coded there.
- Moving a folder expected in an app must be announced: `AndroidProject.swift` stops if there is Kotlin left in `Sources/Kotlin` or `Sources/Android/Kotlin` and `kotlin:` does not name that folder, otherwise it would be silently ignored. Gradle alone still takes `Sources/Android/Kotlin` for a `Package.swift` that `android` has not updated yet.
- SwiftPM rejects a module without a folder and complains about an empty one: `.kotlin(…)` puts `Placeholder.swift` there, which `importKotlin` deletes.
- swift-java, and swift-syntax at the version it uses, come prebuilt from a GitHub release (`binaryTarget`), for Apple silicon Macs only. A Swift module can only be read by the compiler that wrote it: changing swift-java, Swift or the NDK means running `./swift-java.sh` again (about ten minutes), trying the result with `path: ".build/swift-java/….artifactbundle"` in the three `binaryTarget` of a copy of the repository, never here: the root `Package.swift` is what other projects build with, and that path only exists on this Mac (outside `/tmp`, where the simulator writes its files in a folder of its own, and the pictures fail), then `./swift-java.sh --publish --no-build`, which publishes those same files and updates `Package.swift`.
- `swift build` (6.4.4) sometimes says "No Android NDK is installed at any of the standard locations", although the NDK is there. SwiftPM notes where it is in a cache that macOS empties when memory is short, and does not look again: one warning from macOS in the first half second is enough. The fix waits in https://github.com/swiftlang/swift-build/pull/1799. `swiftBuild` (`SwiftTask.kt`), and `LostNDK.swift` for the tests of the engine, start it again, five times in all, each time after a longer pause, only for this message; to be removed with the first Swift that has the fix.
- SwiftPM looks for the NDK by itself, and reads `ANDROID_NDK_ROOT` before `ANDROID_NDK_HOME`: `SwiftTask.kt`, `TestSalangane.swift` and `swift-java.sh` give it both. With one only, a wrong variable of the developer stops every build, with the same message as above.
- SwiftPM only knows the C headers of a binary library: `SwiftTask.android()` shows the compiler the Swift modules and the macro. It must stay a function: Gradle reads the properties of a task before running it, and calling SwiftPM there breaks its configuration cache.
- From an archive, no `Java_…` function nor `JNI_OnLoad` leaves the app. `Loading.swift` therefore provides `JNI_OnLoad`: without it the home screen works, but Firestore crashes (`NoClassDefFoundError`). After changing the binaries, also try `FirestoreDemo`, and `@Entry`.
- To try new binaries, set `~/Library/Caches/Salangane` aside: old modules there would hide a failure.
- The root `Package.swift` states a macOS version, for the macros only: without it, they fail to link.
- The Xcode project is in the JSON format (`Example.xcodeproj/project.xcproj`), without XcodeGen: change it in Xcode or by hand; it needs Xcode 27 or later. `Sources` is a synchronized folder there, with no group or reference: an added file is picked up by itself.
- A new platform folder needs a `FOLDER_…` setting in that project, added to the `EXCLUDED_SOURCE_FILE_NAMES` of each SDK that does not want it, otherwise it gets compiled. No `INCLUDED_SOURCE_FILE_NAMES`: it takes precedence over exclusions, and would bring `iOSDevice` back on the simulator. A star does not cross subfolders: there is one series per level, up to four.
- In Xcode, a package plugin started from the menu stays in the sandbox, where Gradle does not work: hence the `Android` target of the Xcode project, which calls `swift package … android --emulator`. See "The build settings of Xcode".
- Run on the `Android` scheme debugs the Swift. Xcode believes it launches `~/Library/Caches/Salangane/debugger/app_process64`, the program every Android app runs in (a scheme understands `~` in this path, not `$(SRCROOT)`), and reads `.build/debugger/lldbinit`, which starts the relay `Plugin/DeployAndroid/Debugger/salangane_lldb.py` between LLDB and `lldb-server`. The scheme must keep "Launch automatically": with "Wait for the executable", Xcode stays on "Waiting to attach".
- In Xcode, `po` and expressions do not work on Android: its LLDB refuses modules written by the Swift of swift.org. The variables panel and `v` do. LLDB would show our `State` the way it shows Apple's, and fail: `salangane_lldb.py` reads the current value itself, in the memory of `StateBox`. `value` must stay the first property of that class.
- Android throws away what an app prints: `print_to_log` (`CJNI.c`) sends Swift's `print` to its log, under the name `Swift`, next to Kotlin's `println` (`System.out`). The relay reads these names only and passes them to Xcode's console, while the app runs: LLDB refuses text during a pause, so it waits for the next "go on".
- `.kotlin(…)` in `Package.swift`: SwiftPM plugins do not see this setting, only `swift package dump-package` returns it. Gradle reads it again on every build.
- Callbacks go through a Java `Proxy` (`SwiftCallback.kt`) that forwards everything to a Swift function, known by its number (`Callbacks.swift`). Kotlin forgets it in `finalize`, otherwise it would stay in memory.
- Java's `Proxy` only does interfaces: `writeCallbacks` (`WriteCallbacks.kt`) writes a subclass, in bytecode, for each abstract class of Android named in `Package.swift`, and each `…Callback` that is not final, and `SwiftCallback.kt` finds it by its name. It passes on every function that can be replaced. Android's own runs first when no answer is expected, and takes over when Swift answers `nil`.
- Swift must not call a function of an interface made by `callback` (a class is fine): in a debug app, Android's JNI checks close it ("the return type of CallVoidMethodA does not match"). Only Kotlin and Java call it.
- A Kotlin function called by Swift that can fail carries `@Throws`, otherwise the error closes the app.
- Apple's symbols may not leave its devices: a new one is redrawn in `Symbols.swift`.
- Offline, the versions of the Android libraries are pinned in `Plugin/Android/Kotlin/build.gradle.kts`, as `api`.

- An app depends on Salangane by its address (`url:`, `branch: "main"`), as `README.md` says, or on a clone with `path:`. By its address, SwiftPM puts it in `.build/checkouts`, where every file is read-only: what `android` copies from there into the app must be made writable (`AndroidProject.swift`), and what a build copies must be replaced, not written again (`cp -f` in `AddOverrides`), or the next version of Salangane does not build. `byAddress`, in `Build.swift`, builds an app that way, from a repository made with today's files, then with a newer one.
- SwiftPM keeps what it read in `Package.swift` as long as its text does not change: a file added to the sources is not seen. It keys that note on the environment too: Gradle therefore gives it `SALANGANE_FILES`, a digest of the names of the package's files (`SwiftTask.kt`), and the manifest is read again only when they change. A `Package.swift` that read what a file contains would not be. For the first command, after `.build` is deleted, it does not read it again, the folder `.kotlin(…)` creates stays missing, and everything stops on "invalid custom path". `swift package --disable-sandbox --manifest-cache none android` gets out of it. The tests always do so.
- `BlendMode.MULTIPLY` only exists since Android 10, and only replaces the color: inside a layer, the old way erased everything already drawn (`Drawings.kt`).
- swift-java does not import Kotlin's enums; the rest of the class arrives.
- Two Swift files of an app cannot have the same name, even in different folders. SwiftPM and Xcode already write a `GeneratedAssetSymbols.swift`: ours is `GeneratedImageSymbols.swift`.
- The size of a `VectorDrawable` is rounded to a whole dot: `Images.kt` loads it at 640 dots per inch, so that half a point is right.
- `/*` and `*/` in a path, inside a KDoc, open or close the comment: write patterns such as `*/Common/*` in `//` comments.
- What Swift prints is only written at once with `fflush(nil)`: the pictures wait for the places printed by `Gallery.swift`.

## Style

- Comments are simple and say why, not what. No needless jargon.
- No token, key or personal path in the repository.
