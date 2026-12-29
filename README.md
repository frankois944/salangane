# Salangane

SwiftUI on Android, from the same code as your Apple apps.

- **One SwiftUI for every platform**: Apple's real SwiftUI on iPhone, iPad, Mac, Apple TV, Apple Watch and Vision Pro, a replacement written in Swift on Android.
- **All of Android from Swift**: your Kotlin and Java, Android's libraries and classes, and its views, with no JNI to write.

> [!WARNING]
> Salangane is an experiment, not ready for production. Part of SwiftUI is still missing: see [what does not work yet](#what-does-not-work-yet).

The same file everywhere, with no `#if`:

```swift
// Sources/Common/Counter.swift
import SwiftUI

struct Counter: View {
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("Tapped \(count) times")       // translated by your string catalog, if it has this key
                .font(.title)
            Button("Tap me") {
                withAnimation(.bouncy) { count += 1 }
            }
            .buttonStyle(.borderedProminent)    // drawn as on iOS, not in Material Design
        }
        .padding()
    }
}
```

## Work in progress

| Feature | Status | Notes |
| --- | --- | --- |
| Interoperability (Kotlin, Java, Android's API) | ✅ OK, experimental | Kotlin's enums do not come through |
| Debugging the Android app in Xcode | ✅ OK | breakpoints, variables, console; `po` does not work |
| SwiftUI on Android | 🚧 In progress | missing, among others: `TabView`, `NavigationSplitView`, `DatePicker` |
| Resources | ✅ OK | translations, images, fonts |
| Accessibility | ❌ Not yet | TalkBack cannot read the screens |
| Animations | 🚧 In progress | `withAnimation`, springs and simple transitions; no `repeatForever` |
| Android views in a SwiftUI screen | ✅ OK | with `AndroidViewRepresentable` |
| State (`@State`, `@Observable`…) | ✅ OK | no `ObservableObject` |
| Light and dark mode | ✅ OK | from the device, or chosen by the app |
| SF Symbols | 🚧 In progress | 115 symbols redrawn |
| Completion of the Android code in Xcode | ✅ OK | after a first build started from Xcode |
| Installing the tools (`setup`) | ✅ OK | Xcode and the emulator are installed by hand |
| Right-to-left languages | ❌ Not yet | laid out from left to right |

## Setup

You need an Apple silicon Mac and Xcode 27 or later. To try the example:

```bash
git clone https://github.com/frankois944/salangane.git
cd salangane/Example

# Looks for Swift, its Android SDK, the NDK, Java and the Android SDK, and offers to install what is missing.
swift package --disable-sandbox setup

# Builds, starts an emulator (create one first in Android Studio, with an arm64 image), installs and opens.
swift package --disable-sandbox android --emulator
```

`setup` offers to install what is missing to build for Android.

### The example's structure

```
Example/
├── Package.swift           the Android app: dependencies, identifier, permissions, Kotlin modules
├── Example.xcodeproj       the apps for Apple's platforms
├── Info.plist              declares the fonts to Apple's platforms
├── Sources/
│   ├── Common/             everywhere: screens, texts, images, fonts
│   │   ├── ExampleApp.swift    the `@main` app
│   │   ├── Home.swift          the first screen, which lists the others
│   │   ├── …Demo.swift         one screen per subject
│   │   └── Platform.swift      what each platform does in its own way
│   ├── Android/            Swift for Android only: Android's classes and views
│   └── Apple/              the same names, for Apple's platforms
└── AndroidApp/             the Android project, created by the first build, then yours
    └── src/main/
        ├── AndroidManifest.xml
        └── kotlin/
            ├── MainActivity.kt     starts the app
            └── bridge/             Kotlin that Swift calls
```

### Your own app

Screens go in `Sources/Common`, what is specific to a platform in `Sources/Android` (must exist, even empty) and `Sources/Apple`. Start `Package.swift` with the dependency alone:

```swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MyApp",
    dependencies: [.package(url: "https://github.com/frankois944/salangane.git", branch: "main")]
)
```

Run `swift package --disable-sandbox setup`, which adds what `androidSettings` and `.kotlin(…)` need at the end of the file, then complete it:

```swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MyApp",
    products: [.library(name: "MyApp", type: .dynamic, targets: ["MyApp"])],
    dependencies: [
        // SwiftPM downloads Salangane: nothing to clone.
        .package(url: "https://github.com/frankois944/salangane.git", branch: "main")
    ],
    targets: [
        .target(
            name: "MyApp",
            dependencies: [
                .product(name: "Salangane", package: "Salangane"),
                // Only needed to call Kotlin, Java or Android, with the modules declared below.
                .product(name: "SalanganeKotlin", package: "Salangane"),
                "KotlinImporter", "AndroidSDK", "Firestore",
            ],
            androidSettings: .init(
                id: "com.example.myapp",     // the identifier in the Play Store
                name: "My app",              // the name under the icon
                version: "1.0",
                build: 1,
                permissions: ["INTERNET"]    // Android's permissions
            )
        ),
        // Your own Kotlin and Java.
        .kotlin("KotlinImporter"),
        // A library of Android, named as in Gradle.
        .kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"),
        // Android's own classes: a subject, a package, two classes.
        .kotlin("AndroidSDK", .audio, "android.nfc", "android.os.Build", "android.widget.RatingBar"),
    ]
)
```

Then build, install and open the app:

```bash
swift package --disable-sandbox android
```

Add `--emulator` to start an emulator, `--release` for the release app, or `--debug` to debug it in Xcode.

## Interoperability (experimental)

Each `.kotlin(…)` of `Package.swift` becomes a Swift module:

| You want to use | Declare |
| --- | --- |
| your own Kotlin or Java | `.kotlin("KotlinImporter")` |
| a library of Android | `.kotlin("Firestore", "group:name:version")` |
| Android's own classes | `.kotlin("AndroidSDK", .bluetooth, "android.nfc")` |

Classes, functions, lambdas, interfaces, `suspend` functions and exceptions come through. Kotlin's enums do not.

### Your Kotlin and your Java

Kotlin goes in `AndroidApp/src/main/kotlin/bridge`, Java in `AndroidApp/src/main/java/bridge`.

```kotlin
// AndroidApp/src/main/kotlin/bridge/Greeter.kt
package bridge

import java.io.File
import java.io.IOException

class Greeter(private val name: String) {
    val greeting: String get() = "Hello, $name"

    fun listen(onChange: (String) -> Unit) = onChange(greeting)

    suspend fun load(): String = greeting

    // Without `@Throws`, an exception closes the app instead of reaching Swift.
    @Throws(IOException::class)
    fun read(path: String): String = File(path).readText()
}
```

```swift
// Sources/Android/Greeting.swift
import KotlinImporter      // your Kotlin and your Java
import SalanganeKotlin     // `callback`, `awaitResult`

func greet() async {
    // A Kotlin class, made and read like a Swift one.
    let greeter = Greeter("Swift")
    print(greeter.getGreeting())                        // a property is read with `get…()`

    // A Kotlin lambda, answered by a Swift closure.
    greeter.listen(callback { values in
        print(values.first??.toString() ?? "")
    })

    // A `suspend` function. `$0` is the `Continuation` Kotlin adds at the end.
    let loaded = try? await awaitResult { greeter.load($0 as Continuation<JavaObject>?) }
    print(loaded?.toString() ?? "")

    // A Kotlin exception is a Swift error.
    do {
        print(try greeter.read("/missing"))
    } catch {
        print("Kotlin said: \(error)")
    }
}
```

### A library of Android

Declared as in Gradle, then imported:

```swift
// Sources/Android/Notes.swift
import Firestore           // the library declared in `Package.swift`
import JavaUtil            // Java's collections
import SalanganeKotlin     // `JavaString`

func save(_ text: String, in note: DocumentReference) {
    let values = HashMap<JavaString, JavaString>()
    _ = values.put(JavaString("text"), JavaString(text))
    _ = note.set(values)
}
```

### One interface for all platforms

The screens ask a protocol, and each side answers in its own way, here with Android's own classes:

```swift
// Sources/Common/Platform.swift
/// What the screens need, and each platform does in its own way.
@MainActor protocol Platform {
    var system: String { get }
}

/// Each side provides its `CurrentPlatform`. If one forgets it, that side does not build.
@MainActor let platform: any Platform = CurrentPlatform()
```

```swift
// Sources/Android/CurrentPlatform.swift
import AndroidSDK
import SalanganeKotlin

struct CurrentPlatform: Platform {
    // `Build.VERSION.RELEASE`, Android's own class.
    var system: String { "Android \((try? JavaClass<Build.VERSION>().RELEASE) ?? "")" }
}
```

`Sources/Apple` has its own `CurrentPlatform`. A view can differ too: write it on each side, with the same name and the same `init`.

### A view of Android in a screen

Any Android `View` goes in a SwiftUI screen, as `UIViewRepresentable` does for UIKit:

```swift
// Sources/Android/RatingStars.swift
import AndroidSDK
import SalanganeKotlin
import SwiftUI

/// Android's own stars in a SwiftUI screen, as `UIViewRepresentable` does for UIKit.
struct RatingStars: AndroidViewRepresentable {
    @Binding var value: Int

    /// Lives as long as the view: what its listener writes to.
    @MainActor final class Coordinator {
        var value: Binding<Int>
        init(_ value: Binding<Int>) { self.value = value }
    }
    func makeCoordinator() -> Coordinator { Coordinator($value) }

    /// Called once: make and set up the view.
    func makeView(context: ViewContext) -> RatingBar {
        let bar = RatingBar(context.android())      // `android()` is Android's `Context`
        bar.setNumStars(5)
        bar.setStepSize(1)

        // Android → SwiftUI: the listener, a Java interface answered in Swift.
        // It holds the coordinator, never the view: neither would be released.
        let coordinator = context.coordinator
        let listener: RatingBar.OnRatingBarChangeListener = callback { values in
            let stars = Int(values.first??.as(RatingBar.self)?.getRating() ?? 0)
            MainActor.assumeIsolated {
                if coordinator.value.wrappedValue != stars { coordinator.value.wrappedValue = stars }
            }
        }
        bar.setOnRatingBarChangeListener(listener)
        return bar
    }

    /// SwiftUI → Android: called after `makeView`, then each time `value` changes.
    func updateView(_ bar: RatingBar, context: ViewContext) {
        context.coordinator.value = $value
        bar.setRating(Float(value))
    }
}
```

With a `RatingStars` in `Sources/Apple` too, every screen writes `RatingStars(value: $stars)`. The example also shows a [map](Example/Sources/Android/CityMap.swift).

## What works

- **Views**: texts, images, controls, stacks, grids, lists, forms, scrolling, navigation, sheets, alerts, `Canvas`, charts.
- **State and movement**: `@State`, `@Binding`, `@Observable`, `@Environment`, animations, transitions, gestures.
- **Resources**: string catalogs with plurals, asset catalogs, the fonts of your `Info.plist`, 115 SF Symbols redrawn.
- **Tools**: debugging and code completion in Xcode.

The screens of [the example](Example/Sources/Common) show them.

## What does not work yet

- **Accessibility**: TalkBack cannot read the screens.
- Missing, among others: `TabView`, `NavigationSplitView`, `SecureField`, `TextEditor`, `DatePicker`, `AsyncImage`, `searchable`, swipe actions, `ObservableObject`. A screen that uses them does not build on Android.
- Some modifiers build but do nothing, such as `shadow`.
- Right-to-left languages, and moving the page above the keyboard.

The plan is in [`Plugin/PLAN.md`](Plugin/PLAN.md).

Requirements: Android 7 or later on `arm64-v8a`; iOS and tvOS 16, macOS 13, watchOS 9, visionOS 1.

## Work on Salangane

```bash
swift package --disable-sandbox test-salangane
```

See [`CLAUDE.md`](CLAUDE.md).

## License

[MIT](LICENSE)
