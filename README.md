# Salangane

The *salangane* (swiftlet) is a small bird, a cousin of the swift.

Write SwiftUI screens once, and run them:

- on iPhone, iPad, Mac, Apple TV, Apple Watch and Vision Pro, with Apple's real SwiftUI;
- on Android, with a SwiftUI replacement written in Swift, whose drawings are replayed by Kotlin on Android's `Canvas`.

It is the idea behind Compose Multiplatform, but in Swift. The Android code comes from the port of the Do Ré Mi Piano app; this project does not depend on it.

![The example on iPad, left, and on Android, right](Plugin/docs/captures/ipad-et-android.png)

On the Android side you write `Package.swift`, your Swift and, if you need it, your Kotlin. You never write Gradle.

## Status

This is a working draft, not a product. What has been tried, and nothing more:

- **iPad**: in the simulator (iOS 27.3), by touch.
- **Mac**: a real Mac app, without Catalyst, opened on macOS 27.3; the list and the drawing work.
- **iPhone**: built along with the iPad app, never opened.
- **Apple TV, Apple Watch, Vision Pro**: built for their simulators, never opened.
- **Android**: in two emulators running Android 17, a tablet and a phone. Never on a real device, nor on an older version.

### Minimum versions

| | Declared minimum | What prevents going lower |
|---|---|---|
| iPhone, iPad | iOS 16 | `NavigationStack`, which the example uses |
| Mac, Apple TV, Apple Watch, Vision Pro | macOS 13, tvOS 16, watchOS 9, visionOS 1 | the releases that match iOS 16 |
| Android | Android 7 (API 24) | reading the languages of the device |

Everything builds with these minimums, but nothing has run on systems that old yet.

- On Apple's side, the minimum is that of your app: a screen that uses a newer SwiftUI feature raises it.
- Before Android 9, the system font has only six weights, and other fonts only regular and bold.
- Before Android 9, Android may draw less sharp paths when they are enlarged, and the whole screen is.

## Use it in your app

### 1. Install the tools, once per Mac

Only Macs can build for now, and only for 64-bit ARM Android devices. You need:

- Xcode, the Android SDK, and Java 17 or later, set in `JAVA_HOME` (required by swift-java; tried with 17 and 21);
- in one folder: Swift 6.4.4 from swift.org (`swift-6.4.4-RELEASE`), its Android SDK (`sdk`) and NDK r30 (`android-ndk-r30`);
- a copy of this repository.

Adding Salangane by its git address (`url:`) does not work: this repository uses SHA-256 hashes, which SwiftPM (Swift 6.4) rejects with "expected an object hash".

### 2. Lay out the app

The quickest start is to copy `Exemple` and adapt it. There is one source folder per platform, like the source sets of Kotlin Multiplatform:

```
MyApp/
  Package.swift          the whole Android configuration
  local.properties       where the tools are on this Mac; keep it out of git
  MyApp.xcodeproj        your Xcode project, for Apple's platforms
  Sources/
    Common/              the screens, on every platform
    Apple/               what all of Apple's platforms share
      iOS/               iPhone and iPad only
        iOSDevice/       real devices only (optional)
        iOSSimulator/    the simulator only (optional)
      macOS/  tvOS/  watchOS/  visionOS/
    Android/             the Swift code for Android only
      Kotlin/            your Kotlin (optional)
```

`Package.swift` takes `Common` and `Android`; pass `sources: […]` to its target for other folders. In Xcode, `Sources` is a real folder, Android and Kotlin included: a file you add is picked up by itself, and build settings keep each folder for its own platform (`EXCLUDED_SOURCE_FILE_NAMES`, one list per SDK, and the `DOSSIER_…` settings, up to four levels of subfolders). A folder inside another adds to it: the simulator gets `Apple/`, `Apple/iOS/` and `Apple/iOS/iOSSimulator/`. It is all one module, so a file of `Apple/` that uses code from `iOS/` only fails when you build for another platform. To reuse them, start from the project of the example. Folders you do not need can be left out, except those two.

`local.properties` contains:

```
sdk.dir=/path/to/Android/sdk
outils.swift=/path/to/the/folder/with/the/three/tools
```

**What replaces Foundation on Android?** `Plugin/Android/Overrides`, a small Swift file compiled *inside* your app. `androidSettings` adds it by itself, there is nothing to create. It replaces the parts of Foundation that do not suit Android:

- `UserDefaults`, which crashes there when writing some lists;
- `Bundle`, which has to find the app's files, taken out of the APK;
- `URLSession`, whose requests go through Android;
- the formatting of dates and numbers, which must follow the language of the app.

A name declared in your own module wins over Foundation's; from another module it would be ambiguous. That is why a build plugin of Salangane copies it into your module, instead of a normal library.

### 3. Write `Package.swift`

```swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MyApp",
    products: [.library(name: "MyApp", type: .dynamic, targets: ["MyApp"])],
    dependencies: [.package(name: "Salangane", path: "../salangane")],
    targets: [
        .target(name: "MyApp",
                dependencies: ["KotlinImporter", "Firestore",
                               .product(name: "Salangane", package: "Salangane"),
                               .product(name: "SalanganeKotlin", package: "Salangane")],
                androidSettings: .init(id: "com.example.app", name: "My app", version: "1.0", build: 1, permissions: ["INTERNET"])),
        // The Kotlin of the app, in Sources/Android/Kotlin.
        .kotlin("KotlinImporter"),
        // An Android library.
        .kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"),
    ]
)

// salangane:début … — generated by the plugin, do not modify
// …
// salangane:fin
```

Salangane is the only dependency to declare: `swift-java` and the `deploy-android` command come with it. Add `exclude: ["Common/Localizable.xcstrings"]` before `androidSettings` if you have a string catalog.

The block at the very end provides `.kotlin(…)` and `androidSettings`. Copy it from the example the first time: without it, SwiftPM rejects the file before the plugin can run. After that the plugin takes care of it (see [Updating Salangane](#updating-salangane)).

### 4. Build and run

In the folder that holds `Package.swift`:

```bash
swift package --disable-sandbox deploy-android
```

It builds everything, installs the app and opens it.

| Option | Effect |
|---|---|
| `--build-only` | builds without installing |
| `--device <name>` | picks the device when there are several |
| `-- <options>` | the rest goes to Gradle, for example `-- --info` |

`--disable-sandbox` is required: Gradle writes outside the package, which SwiftPM forbids to its plugins. Without it, the command stops and says so.

The very first build on a Mac took about 8 minutes, because it also builds the `swift-java` tool. With that tool already cached, a first build takes 3 to 6 minutes. After that, builds take from a few seconds to about a minute, depending on what changed.

**From Xcode**: the example project has an `Android` scheme. It is an "External Build System" target that calls the same command; there is no script. Swift errors show up with their file and line. Tried with `xcodebuild`, not yet with ⌘R in the Xcode window.

### 5. Write code for one platform

Swift has no `expect`/`actual`, but a protocol gives the same result:

| Kotlin Multiplatform | here, in the example |
|---|---|
| `commonMain` | `Sources/Common` |
| `appleMain` | `Sources/Apple` |
| `iosMain`, `macosMain`… | `Sources/Apple/iOS`, `Sources/Apple/macOS`… |
| `iosArm64Main`, `iosSimulatorArm64Main` | `Sources/Apple/iOS/iOSDevice`, `Sources/Apple/iOS/iOSSimulator` |
| `androidMain` | `Sources/Android`, and `Sources/Android/Kotlin` for the Kotlin |
| `expect` | `protocol Plateforme`, in `Common/` |
| `actual` | `PlateformeActuelle`, in the folder of each platform |

If one is missing, the app on that side does not build. Unlike Kotlin, you only find out when building that side. For a small difference, `#if os(Android)` is enough.

Apple's platforms do not all have the same SwiftUI: Apple TV has no slider, the Mac has only one kind of title. The example gathers these differences in `Common/Adaptations.swift`, so that its screens contain no `#if`.

### Settings

| Setting | Where |
|---|---|
| Identifier, name, version, permissions | `androidSettings` |
| Minimum size, below which everything shrinks | `PageSwiftUI.tailleMinimale` |
| Color of the clock and battery | `PageSwiftUI.barres` |
| Languages | those of the `.xcstrings` catalogs; the first one the device speaks, otherwise `sourceLanguage` |
| Fonts | a file `assets/polices/<name>.ttf`, then `.custom("<name>", size: …)` |

Everything in `Sources/Android/Kotlin` is optional: Kotlin code, a `res` folder, an `AndroidManifest.xml` merged into the generated one, and a `MainActivity.kt` to configure the page. All of these were tried in the emulator, with small files.

### Updating Salangane

Update your copy of the repository, then run `deploy-android` again. The plugin carries the template of the block at the end of `Package.swift`, and compares the two on every run:

| Situation | Result |
|---|---|
| The block is up to date | nothing changes |
| The template changed | the block is updated |
| The block was edited by hand (its checksum no longer matches) | its content is erased and replaced |
| The new block does not fit the rest of the file | `Package.swift` is left alone; a copy to fix is prepared, with the command to put it in place |
| A marker is missing | nothing is changed; the command says what to put back |

Only `deploy-android` updates the block. Until you run it, Xcode and `swift build` keep using the old one.

## Import Kotlin or Java into Swift

The equivalent of `cinterop` for Objective-C in Kotlin Multiplatform. The tool is [swift-java](https://github.com/swiftlang/swift-java), by the Swift team: it reads compiled classes, Kotlin or Java, and generates the Swift classes that call them.

Generated Swift stays hidden in `.build/Generated/<Module>`, with a `journal.txt` that says what could not be imported.

### Your own Kotlin

Write it in `Sources/Android/Kotlin`. All its public classes enter the `KotlinImporter` module; there is no list to maintain. Then, in `Sources/Android`:

```swift
import KotlinImporter
import SalanganeKotlin

let appareil = Appareil(try! JavaClass<Salangane>().getContexte())
appareil.getModele()
```

The shared screens only see the protocol: `import KotlinImporter` in `Common/` would not build on Apple's side.

### An Android library, in one line

```swift
.kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"),
```

Then add `"Firestore"` to the dependencies of the target, and write `import Firestore`. The build adds the library to the app and generates the module. There is no class to list: the public classes of the main package are imported, then the types their functions need from other libraries, at most two steps away.

| Library | Result |
|---|---|
| Firestore 27.3.0 | 111 classes; writing, reading and listening to a document, tried in the emulator with Firestore's network off (`EssaiFirestore.swift`, a screen the example does not open) |
| Gson 2.14.0 | 25 classes, build only |
| kotlinx-datetime 0.8.0 (`kotlinx-datetime-jvm`) | 85 classes, build only |
| OkHttp 5.1.0 | **does not build**, even after removing 31 functions |

A name already used by Swift gets a `Java` prefix: `Task` becomes `JavaTask`. Google's answers (`Task`) are awaited with `try await ….attendre()`. Never tried with a real Firebase project.

### What to expect

With swift-java 0.7.0; all of this was observed here.

| In Kotlin | In Swift |
|---|---|
| function, constructor, `@JvmStatic`, generic class | works |
| property `modele` | function `getModele()` |
| `String?` that is `null` | an empty string: the difference is lost |
| error declared with `@Throws` | `throws` |
| undeclared error | the app closes, as in Kotlin Multiplatform |
| lambda, listener, interface | a Swift function, with `rappel` |
| `suspend` function | `try await`, with `attendre` |
| `Flow` | both together (see below) |
| `enum` | not imported |
| generic static function, such as `Tasks.await` | badly generated, removed |
| `java.util.Comparator` | crashes the tool, removed |
| parameter names | lost |

When a function does not get through, a small Kotlin class in between is enough.

### Callbacks from Kotlin to Swift

The `SalanganeKotlin` module adds them to swift-java.

```swift
// A listener, or a Kotlin lambda
document.addSnapshotListener(rappel { valeurs in … })

// A suspend function: `$0` is the continuation Kotlin adds at the end
let texte = try await attendre { appareil.lire("nom", $0) }

// A Flow
_ = try await attendre { flux.collect(rappel { valeurs in … }, $0) }
```

- Values arrive as `JavaObject`: `valeurs.first??.as(JavaInteger.self)`.
- The callback runs on the thread Kotlin chose. To touch the screen: `Task { @MainActor in … }`.
- Kotlin keeps the Swift function as long as it keeps the listener; then it is released.
- Cancelling a Swift task does not stop the `suspend` function.

Tried in the emulator: a lambda called from another thread, 20,000 callbacks in a row (250 ms), 3,000 functions all released afterwards, `suspend` with and without waiting, a failing `suspend`, `Flow`, a Firestore listener. Not tried: an interface with several functions, and returning a value to Kotlin.

## How it works

`deploy-android` reads `Package.swift`, writes a Gradle project in `.build/gradle`, then runs Gradle, which itself runs swift-java and SwiftPM.

```
Package.swift     the package to add to an app
Exemple/          a complete app that uses it: copy it to start yours
Plugin/           the tool itself; you never need to open it
  DeployAndroid/        the `deploy-android` command, and the template of the block in `Package.swift`
  AddOverrides/         the build plugin that adds `Android/Overrides` to the app
  Sources/              the Swift modules, for Android only
    SwiftUI/                  the SwiftUI replacement
    CoreGraphics/ Charts/ UIKit/ os/   just what is needed around it (`os` is separate: product `SalanganeOS`)
    PontAndroid/ CJNI/        the bridge between Swift and Kotlin
    SalanganeKotlin/          callbacks from Kotlin to Swift, and `suspend`
    EntryMacros/              @Entry and #Preview
  Android/Gradle/       the Gradle plugin: builds the Swift, imports the Kotlin
  Android/Kotlin/       the Android library: drawing, text, keyboard, page
  Android/Overrides/    what replaces a Foundation name, compiled inside the app
```

To build the example for Apple's platforms, open `Exemple/Exemple.xcodeproj`. The `Exemple` target covers everything except the watch, which has its own (`ExempleMontre`). The project uses Xcode's JSON format (`project.xcproj`): it needs Xcode 27 or later, and was tried with Xcode 27.3.

### Workarounds

Everything that is not the normal way of doing things, and what you see of it:

| Workaround | Why | What you see |
|---|---|---|
| `--disable-sandbox` | Gradle writes outside the package | an option to type, or the Xcode scheme |
| Libraries and app settings travel in a C setting (`KOTLIN_IMPORT`, `ANDROID_…`), reserved for a system that is never targeted | SwiftPM has no free-form field | nothing: `.kotlin(…)` and `androidSettings` hide it |
| `.kotlin(…)` and `androidSettings` copied into each `Package.swift` | a manifest cannot import code | a block kept up to date by the plugin, to copy once into a new app |
| Gradle project written to `.build/gradle` on every run | you should not need to know Gradle | nothing; changes made there are lost |
| `Package.swift` creates the module folders, with a placeholder file | SwiftPM rejects a module without a folder, and warns about an empty one | nothing |
| `Overrides` copied into the app's module by a build plugin | a name must be declared in the app to win over Foundation's | nothing: `androidSettings` asks for it |
| All Android Swift is built in `~/Library/Caches/Salangane`, shared by all apps | SwiftPM's lock, and swift-java is not published prebuilt | about 1 GB on disk. Meant to spare each new app the long wait, but **moving the example to another folder still rebuilt almost everything**, in 6 minutes |
| Main package guessed from the library name | nothing says which classes are the API | a class from another package may be missing, with no setting to add it |
| Classes that crash swift-java are found and removed | a flaw in swift-java 0.7.0 | they are missing; `journal.txt` names them |
| Generated Swift is patched, then built to remove what is rejected | flaws in swift-java 0.7.0 | functions are missing; `journal.txt` names them |
| `attendre()` added to the generated Swift | swift-java does not know `Task` | nothing |
| Versions of Swift, the NDK and swift-java are hard-coded | they must match each other | three tools to install by hand |

## What is covered

**Tried on Android with this project**: `App`, `WindowGroup`, `@State`, `@Binding`, `@Environment(\.dismiss)`, `@AppStorage` (a choice kept after closing), `Text`, `Button` (`bordered`, `borderedProminent`, `plain`), `TextField`, `Image(systemName:)`, `HStack`, `VStack`, `ZStack`, `LazyVStack`, `ForEach`, `List`, `Section`, `ScrollView`, `NavigationStack`, `NavigationLink(value:)`, `sheet`, `Canvas`, `Slider`, `withAnimation`, `task`, `URLSession.data(from:)`, a string catalog in two languages, dark mode, the system text size, the back button, and changing the language without losing state.

**Written for Do Ré Mi Piano, built here but not tried again**: `Toggle`, `Picker`, `Stepper`, `Menu`, `popover`, `alert`, `fullScreenCover`, `Grid`, `LazyVGrid`, `GeometryReader`, `ViewThatFits`, `Layout`, `TimelineView`, `toolbar`, gestures, transitions, `Charts`, a small part of UIKit, file sharing.

## What is missing

- **TalkBack**: nothing is read aloud. This is the most important gap before publishing an app.
- **Release builds**: only development builds; nothing is ready for signing an app or sending it to the Play Store.
- **Symbols**: Apple's may not leave its devices. About a hundred are redrawn in `Symboles.swift`; any other shows as a dotted circle.
- **Lists**: a single style (`insetGrouped`), with no selection, row swiping or reordering.
- **Long lists**: `LazyVStack` and `List` prepare every row in advance. Too slow for thousands.
- **Images**: symbols only; no photos or image catalogs.
- **Text field**: a single line, and the screen does not move up if the keyboard hides the field.
- **Navigation**: `NavigationLink` to a value only; no `TabView`, `NavigationSplitView` or large title. Pages change without animation.
- **Look**: that of iOS everywhere, without the glass effect or the bounce at the end of a scroll.
- **Plurals**: two forms (one, many). Russian and Arabic have more.
- **One Android page** at a time, and no SwiftUI inside an existing Android app.
- **Size**: the example, with Firestore, weighs 142 MB as a development build. Nothing has been done to make it smaller.
- **Speed**: never measured in this project.

A screen that uses anything else does not build for Android, so you see it right away.

## License

MIT, see [LICENSE](LICENSE). Some symbols come from Google's Material Icons, under the Apache 2.0 license.
