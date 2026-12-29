# Salangane

- **Write your SwiftUI once**: Apple's real SwiftUI on iPhone, iPad, Mac, Apple TV, Apple Watch and Vision Pro, a replacement written in Swift on Android.
- **Call Android from Swift**: Kotlin, Java and Android's own classes, with no JNI to write.

> [!WARNING]
> Salangane is an experiment, not ready for production. A good part of SwiftUI is still missing: read [what does not work yet](#what-does-not-work-yet) first. Its names and settings can still change.

The same file on every platform, with no `#if`:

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

- [Configure your project](#configure-your-project)
- [Interoperability](#interoperability-experimental) (experimental)
  - [Your Kotlin and your Java](#your-kotlin-and-your-java)
  - [A library of Android](#a-library-of-android)
  - [Android's own classes](#androids-own-classes)
  - [What goes through](#what-goes-through)
  - [One interface for all platforms](#one-interface-for-all-platforms)
  - [A view of Android in a screen](#a-view-of-android-in-a-screen)
- [What works](#what-works)
- [What does not work yet](#what-does-not-work-yet)
- [How it works](#how-it-works)
- [Work on Salangane](#work-on-salangane)

## Configure your project

### 1. Try the example

You need an Apple silicon Mac and Xcode 27 or later.

```bash
git clone https://github.com/frankois944/salangane.git
cd salangane/Example

# Looks for Swift, its Android SDK, the NDK, Java and the Android SDK, and offers to install what is missing.
swift package --disable-sandbox setup

# Builds, starts an emulator (create one first in Android Studio, with an arm64 image), installs and opens.
swift package --disable-sandbox android --emulator
```

For Apple's platforms, open `Example/Example.xcodeproj`: scheme `Example`, `ExampleWatch` for the watch, `Android` to build and debug the Android app.

### 2. Lay out the sources

```
MyApp/
├── Package.swift          the Android app, described for SwiftPM
├── MyApp.xcodeproj        the apps for Apple's platforms
├── Sources/
│   ├── Common/            screens, texts, images, fonts: everywhere
│   ├── Android/           Swift for Android only (must exist, even empty; not compiled by Xcode)
│   └── Apple/             Swift for Apple's platforms only
└── AndroidApp/            the Android project, created by the first build, then yours
    └── src/main/
        ├── kotlin/bridge/  your Kotlin, which Swift can call
        └── java/bridge/    your Java
```

Other names: `sources: ["Common", "Droid"]` in the target of `Package.swift` (and `FOLDER_ANDROID` in Xcode), `kotlin: "…"` in `androidSettings`. For a folder outside `Sources`, write `path: "."`. [The example's Xcode project](Example/Example.xcodeproj) shows the settings.

### 3. Write `Package.swift`

`.kotlin(…)` and `androidSettings` are not SwiftPM's: they come from a block of extensions at the end of the file. Start with the dependency alone:

```swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MyApp",
    dependencies: [.package(url: "https://github.com/frankois944/salangane.git", branch: "main")]
)
```

```bash
# Downloads Salangane, adds the block of that version, then looks for the tools and offers to install what is missing.
swift package --disable-sandbox setup
```

`android` keeps the block up to date afterwards. Then complete the file: here is a full one, with the three kinds of modules used below. Without interoperability, keep only the app's target and the `Salangane` product.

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

`swift package update` takes the latest Salangane. To change Salangane itself, clone it and write `.package(name: "Salangane", path: "../salangane")`.

### 4. Build

```bash
# Builds, installs and opens. `--disable-sandbox` is always needed.
swift package --disable-sandbox android
```

| Option | What it does |
| --- | --- |
| `--build-only` | builds without installing |
| `--release` | release app, signed with your key if `AndroidApp/keystore.properties` gives one |
| `--debug` | a version Xcode can debug |
| `--device [name]` | chooses the device |
| `--emulator [name]` | chooses the emulator, and starts it if needed |
| `-- …` | passed to Gradle |

The debug app is not optimised; `-- -Psalangane.swift=release` optimises its Swift.

## Interoperability (experimental)

Each `.kotlin(…)` of `Package.swift` becomes a Swift module of that name. Add the name to the dependencies of your target, and import it in `Sources/Android`.

| You want to use | Declare | 
| --- | --- |
| your own Kotlin or Java | `.kotlin("KotlinImporter")` |
| a library of Android | `.kotlin("Firestore", "group:name:version")` |
| Android's own classes | `.kotlin("AndroidSDK", .bluetooth)` |

A module is imported again only when what it comes from changes.

### Your Kotlin and your Java

Java goes in `src/main/java`: among the Kotlin files, it is ignored.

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

```java
// AndroidApp/src/main/java/bridge/Dice.java
package bridge;

public class Dice {
    private final int sides;
    public Dice(int sides) { this.sides = sides; }
    public int highest() { return sides; }
}
```

Swift calls both:

```swift
// Sources/Android/Greeting.swift
import KotlinImporter      // your Kotlin and your Java
import SalanganeKotlin     // `callback`, `awaitResult`

func greet() async {
    // A Kotlin class, made and read like a Swift one.
    let greeter = Greeter("Swift")
    print(greeter.getGreeting())                        // a property is read with `get…()`

    // A Java class, the same way.
    print(Dice(6).highest())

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

In the example: [`Device.kt`](Example/AndroidApp/src/main/kotlin/bridge/Device.kt) and [`CurrentPlatform.swift`](Example/Sources/Android/CurrentPlatform.swift).

### A library of Android

It comes with everything it depends on.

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

Swift receives the main package of a library. Name the others, or a single class, after it:

```swift
.kotlin(
    "MapLibreAndroid", "org.maplibre.gl:android-sdk:13.8.1",
    "org.maplibre.android.maps", "org.maplibre.android.camera",   // other packages of the library
    "org.maplibre.android.geometry",
    "android.os.Bundle"     // a function that mentions a class nobody named is left out
),
```

`"org.maplibre.android.**"` takes a package and all those inside it. The abstract classes of a library still need Kotlin.

In the example: [Firestore](Example/Sources/Android/FirestoreNotes.swift) and [MapLibre](Example/Sources/Android/CityMap.swift).

### Android's own classes

Ask by subject (`.bluetooth`, `.wifi`, `.audio`, `.video`, or yours), by package or by class. `"android.nfc"` is that package alone, `"android.nfc.**"` adds those inside it (two words at least). Java's own classes are taken one by one.

```swift
// Sources/Android/Sound.swift
import AndroidSDK
import KotlinImporter
import SalanganeKotlin

@MainActor final class Sound {
    // The app's `Context`, then a service of Android, as in Kotlin.
    private let audio = try? JavaClass<Salangane>().getContext()?.getSystemService("audio")?.as(AudioManager.self)
    private var watcher: AudioDeviceCallback?

    var volume: Int32 {
        (try? audio?.getStreamVolume(JavaClass<AudioManager>().STREAM_MUSIC)) ?? 0
    }

    /// Called when headphones are plugged in or removed.
    func watch(_ onChange: @escaping @Sendable () -> Void) {
        // An abstract class of Android, answered in Swift.
        let watcher: AudioDeviceCallback = callback { _ in onChange() }
        audio?.registerAudioDeviceCallback(watcher, nil)
        self.watcher = watcher
    }

    /// Nothing checks that a function exists on an older Android: test the version first.
    var callDevice: AudioDeviceInfo? {
        guard ((try? JavaClass<Build.VERSION>().SDK_INT) ?? 0) >= 31 else { return nil }
        return audio?.getCommunicationDevice()
    }
}
```

Two things can close the app: **a missing permission** (declare it in `androidSettings`, no subject brings it) and **a function an older Android does not have**.

In the example: [`Speaker.swift`](Example/Sources/Android/Speaker.swift).

### What goes through

| From Kotlin or Java | In Swift |
| --- | --- |
| constructors, properties, functions, static ones | the same; a property of Kotlin is read with `getName()` |
| optional values, lists, arrays | yes |
| a lambda, an interface, most abstract classes of Android | a Swift function, with `callback` |
| a `suspend` function | `awaitResult` |
| an exception | an error, if the Kotlin function has `@Throws`; without it, the app closes |
| the collections of Java | `import JavaUtil` |
| an enum of Kotlin | no |
| a function that mentions a class nobody imported | no: left out, and written in the build's journal |

A class imported by two modules is two types for Swift, and the build warns: `uses: ["AndroidSDK"]`, in the second `.kotlin(…)`, shares those of the first.

### One interface for all platforms

The screens of `Sources/Common` hold no `#if`. What differs is written once per side; a side that forgets it does not build.

**A function: a protocol**, like `expect` and `actual` in Kotlin Multiplatform.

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
// Sources/Apple/CurrentPlatform.swift
import Foundation

struct CurrentPlatform: Platform {
    var system: String { ProcessInfo.processInfo.operatingSystemVersionString }
}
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

**A view: the same name and the same `init` on each side**, with no protocol.

```swift
// Sources/Apple/PlatformBadge.swift
import SwiftUI

struct PlatformBadge: View {
    let name: String
    var body: some View { Label(name, systemImage: "apple.logo").padding() }
}
```

```swift
// Sources/Android/PlatformBadge.swift
import SwiftUI

// The same name and the same `init` as in `Sources/Apple`.
struct PlatformBadge: View {
    let name: String
    var body: some View { Text(verbatim: name).padding(8).background(.green, in: .capsule) }
}
```

The screen uses them as anything else:

```swift
// Sources/Common/ShoppingList.swift
import SwiftUI

struct ShoppingList: View {
    @State private var items = ["Bread", "Milk"]
    @State private var newItem = ""
    @State private var stars = 3
    @State private var showsAbout = false

    var body: some View {
        NavigationStack {
            List {
                Section("To buy") {
                    // A tap on a row removes it.
                    ForEach(items, id: \.self) { item in
                        Button(item) {
                            withAnimation { items.removeAll { $0 == item } }
                        }
                    }
                    // The return key of the keyboard adds the item.
                    TextField("New item", text: $newItem)
                        .onSubmit {
                            guard !newItem.isEmpty, !items.contains(newItem) else { return }
                            items.append(newItem)
                            newItem = ""
                        }
                }
                Section("More") {
                    NavigationLink("Counter", value: "counter")
                    RatingStars(value: $stars)          // a view written for each platform, see below
                    Text(verbatim: platform.system)     // a function written for each platform, see below
                }
            }
            .navigationTitle("Shopping")
            .navigationDestination(for: String.self) { _ in Counter() }
            .toolbar {
                Button("About") { showsAbout = true }
            }
            .sheet(isPresented: $showsAbout) {
                PlatformBadge(name: "My app")
            }
        }
    }
}
```

### A view of Android in a screen

Any Android `View`, of a library or of your Kotlin, goes in a SwiftUI screen:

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

Apple's side has a `RatingStars` of its own, so the screen above writes `RatingStars(value: $stars)` everywhere:

```swift
// Sources/Apple/RatingStars.swift
import SwiftUI

struct RatingStars: View {
    @Binding var value: Int
    var body: some View {
        Stepper("\(value) stars", value: $value, in: 0...5)
    }
}
```

| | |
| --- | --- |
| `makeView`, `updateView` | make the view once, then update it when a value it reads changes |
| `dismantleView` | the view left the screen, or Android closes the page |
| `sizeThatFits` | the size, when the one Android measures is not right |
| `interaction` | the page takes the fingers back when it scrolls; write `var interaction: AndroidViewInteraction { .nonCooperative }` for a map |

- `frame`, `padding`, `clipShape`, `opacity`, `rotationEffect`, sheets and transitions apply to it.
- After a rotation, the view stays. When Android makes a new page, it is made again, and your `@State` stays. `context.environment.scenePhase` says when the app leaves the screen.
- A view with its own surface (`SurfaceView`) cannot always be cut or turned: take its `TextureView` version.
- A file that imports `android.view.View` has two types named `View`: write `SwiftUI.View`.
- Not passed on: theme, text size, language, focus of the keyboard. A Compose function needs a `ComposeView` written by your Kotlin.

In the example: [`RatingStars`](Example/Sources/Android/RatingStars.swift) and [`CityMap`](Example/Sources/Android/CityMap.swift), a [MapLibre](https://maplibre.org) map, without a key.

## What works

What Android has (Apple's platforms have everything). One screen of the example per subject: [`ControlsDemo`](Example/Sources/Common/ControlsDemo.swift), [`LayoutDemo`](Example/Sources/Common/LayoutDemo.swift), [`Drawing`](Example/Sources/Common/Drawing.swift), [`ChartDemo`](Example/Sources/Common/ChartDemo.swift), [`Motion`](Example/Sources/Common/Motion.swift), [`GestureDemo`](Example/Sources/Common/GestureDemo.swift), [`Scrolling`](Example/Sources/Common/Scrolling.swift), [`WindowsDemo`](Example/Sources/Common/WindowsDemo.swift), [`StateDemo`](Example/Sources/Common/StateDemo.swift), [`Home`](Example/Sources/Common/Home.swift), [`NativeViewDemo`](Example/Sources/Common/NativeViewDemo.swift), [`MapDemo`](Example/Sources/Common/MapDemo.swift), [`SoundDemo`](Example/Sources/Common/SoundDemo.swift), [`FirestoreDemo`](Example/Sources/Common/FirestoreDemo.swift).

### Views

| | |
| --- | --- |
| Texts and images | `Text` (styles, several joined with `+`, `format:`, `style: .timer`), `Image`, `Label` |
| Controls | `Button`, `Toggle`, `Picker`, `Menu`, `Slider`, `Stepper`, `TextField` on one line, `ProgressView` that spins, `LabeledContent` |
| Stacks and grids | `HStack`, `VStack`, `ZStack`, `Spacer`, `Divider`, `Grid`, `GridRow`, `LazyVGrid`, `Group`, `ForEach` |
| Lists and scrolling | `List`, `Form`, `Section`, `ScrollView` in one direction, `ScrollViewReader`, `scrollIndicators` |
| Adapting to the space | `ViewThatFits`, `GeometryReader`, your own `Layout`, `AnyLayout` with stacks |
| Navigation | `NavigationStack` with a path, `NavigationLink(value:)`, `navigationDestination(for:)`, `navigationTitle`, `toolbar`, `ToolbarItem`, `toolbarVisibility`, Android's back button |
| Windows | `sheet`, `fullScreenCover`, `popover`, `alert`, `presentationSizing`, `presentationBackground`, `interactiveDismissDisabled` |
| Drawing | `Canvas`, `TimelineView`, `Path`, your own `Shape`, `Rectangle`, `RoundedRectangle`, `UnevenRoundedRectangle`, `Circle`, `Ellipse`, `Capsule` |
| Charts | `Chart` with `LineMark`, `RuleMark(x:)`, `PointMark` if you give it a `symbol`, axes, annotations, `chartXSelection` |
| App | `App`, `WindowGroup`, `scenePhase` |
| Android's own | `AndroidViewRepresentable`, for any `View` of Android |

`LazyVStack` and `LazyHStack` work, but build all their rows at once, as `List` and `LazyVGrid` do: a list of thousands of rows is slow.

### Styles of the controls

| | |
| --- | --- |
| `buttonStyle` | `.automatic`, `.plain`, `.borderless`, `.bordered`, `.borderedProminent`, your own `ButtonStyle` |
| `labelStyle` | `.titleAndIcon`, `.titleOnly`, `.iconOnly`, your own `LabelStyle` |
| `toggleStyle` | `.switch`, your own `ToggleStyle` |
| `pickerStyle` | `.menu`, `.segmented` |

`controlSize`, `tint`, `disabled`, `labelsHidden` and the roles of a button are followed.

### State, layout, look, movement

| | |
| --- | --- |
| State | `@State`, `@Binding`, `@Bindable`, `@Observable` (only the views that read a value are built again), `@Environment` with your own keys, `@Entry`, `@GestureState`, `@ScaledMetric` |
| State, in part | `@AppStorage` for enumerations stored as text, `@FocusState` for a `Bool`, `PreferenceKey` with `anchorPreference` and `overlayPreferenceValue` |
| Life of a view | `onAppear`, `onDisappear`, `task`, `task(id:)`, `onChange`, `onSubmit`, `onGeometryChange` |
| Layout | `frame`, `padding`, `fixedSize`, `aspectRatio`, `scaledToFit`, `scaledToFill`, `position`, `offset`, `layoutPriority`, `alignmentGuide`, text baselines, `safeAreaInset` (top, bottom), `ignoresSafeArea`, `contentMargins`, `background`, `overlay` |
| Text | `font`, `fontWeight`, `bold`, `italic` on a `Text`, `monospacedDigit`, `lineLimit`, `minimumScaleFactor`, `multilineTextAlignment`, `dynamicTypeSize` |
| Colors | the system's, `primary` to `quaternary`, `opacity`, `mix`, `resolve`, `LinearGradient`, `RadialGradient`, light and dark (`preferredColorScheme`) |
| Effects | `opacity`, `scaleEffect`, `rotationEffect`, `clipped`, `clipShape`, `hidden`, `blendMode(.multiply)` |
| Animation | `withAnimation`, `animation(_:value:)`, `Binding.animation`, `Animatable` (a `Shape` has to say it too), linear, ease and spring curves, `delay`, `transition` (`opacity`, `scale`, `move`, `combined`), an approximate `symbolEffect` (`.pulse`, `.bounce`) |
| Touch | `onTapGesture`, `SpatialTapGesture`, `DragGesture`, `simultaneousGesture` with a tap, several fingers, `contentShape`, `allowsHitTesting`, throw and `scrollTo` |

A page that scrolls goes up to the edges of the screen, blurred under the title bar and the clock (Android 12 and later). For the colors of iOS 18 instead of those of Liquid Glass, write `override val liquidGlass get() = false` in your `MainActivity`.

### Texts, images and fonts

Taken from `Sources/Common`, with nothing to declare.

- **Translations** from string catalogs (`.xcstrings`): languages, plurals in every language, arguments, several tables, typed keys (`Text(.sheetHint)`), `String(localized:)`, `LocalizedStringResource`, `NSLocalizedString`.
- **Images** from asset catalogs: PNG and JPEG copied as they are, SVG turned into Android's vector images, 1x to 3x, dark and iPad versions, typed names (`Image(.logo)`), `resizable`, `renderingMode`. What Android cannot show gives a warning at the right line of the build.
- **Fonts** `.ttf` and `.otf`, variable ones included, with `Font.custom`.
- **Symbols**: 115 of the SF Symbols, redrawn because Apple's may not leave its devices. The names are in [`Symbols.swift`](Plugin/Sources/SwiftUI/Symbols.swift); any other shows a dotted circle.

### Beside SwiftUI

- **Foundation**: Swift's own, with `UserDefaults`, `Bundle`, dates and numbers in the language of the app, and `URLSession.data(from:)` or `data(for:)`, to read an address (permission `INTERNET`).
- **System**: `openURL`, the page of the app in the settings, sharing files with `UIActivityViewController`, keeping the screen on with `isIdleTimerDisabled`.
- **UIKit**: a tiny part, for a `UIViewRepresentable` that follows several fingers and draws with `CAShapeLayer`.
- **`os`**: `Logger`, in the separate product `SalanganeOS`.
- `#Preview` is accepted, and left to Xcode.

### Tools

- Debugging the Swift of the Android app in Xcode: breakpoints, variables, console. `po` does not work. Stopping the app can still end with "lost connection".
- Completion and quick help for `Sources/Android` in Xcode, after a first build started from Xcode. From a terminal, `swift package --disable-sandbox android -- -Psalangane.xcode=true` writes what they need too.
- The version, build number and name of the Xcode target, when the build starts from Xcode.
- An Android project of your own, in `AndroidApp`, which the tool creates and never changes afterwards.

## What does not work yet

### Accepted, but without effect

These build on Android and do nothing, or not all they should:

- every `accessibility…` modifier: **TalkBack cannot read the screens**;
- `shadow`, `contentTransition`, `toolbarBackground`, `presentationCompactAdaptation`;
- `navigationBarTitleDisplayMode`: titles are always small;
- `submitLabel`, `autocorrectionDisabled`, `textInputAutocapitalization`, `scrollDismissesKeyboard`, `scrollBounceBehavior`, `TextField(axis:)`;
- `onTapGesture(count:)`: the first tap counts;
- `pickerStyle(.inline)`: opens a menu;
- `simultaneousGesture` with a `DragGesture`, `SpatialTapGesture(count:)`, and the `coordinateSpace:` of a gesture;
- `PointMark` without a `symbol`, and the texts of the axes of a chart, white unless you give them a color;
- `.rounded` and `.monospaced` fonts, the second style of `foregroundStyle`, `lineLimit(_:reservesSpace:)`.

### Different from the iPhone

These work, but do not look as they should yet:

- a `popover` on a phone is a small bubble, where an iPhone shows a sheet;
- an `alert` has centered texts, and its buttons one below the other;
- an open menu has no shadow, and the page behind a sheet or an alert is too dark;
- the buttons of the title bar are not made of glass.

### Missing

The most expected ones. A screen that uses them does not build on Android:

- `TabView`, `NavigationSplitView`, `NavigationPath`, `NavigationLink` with a direct destination, `confirmationDialog`, `presentationDetents`;
- `SecureField`, `TextEditor`, `DatePicker`, `ProgressView(value:)`, `AsyncImage`, `Link`, `ShareLink`;
- `searchable`, `refreshable`, `swipeActions`, `onDelete`, `onMove`, `listStyle`, `ForEach($items)`;
- `ObservableObject`, `@Published`, `@StateObject`, `@EnvironmentObject`: use `@Observable`;
- `@AppStorage` for a `Bool`, a number or a text;
- long press, pinch and rotation gestures, `matchedGeometryEffect`, `repeatForever`;
- `preference(key:)`, `coordinateSpace(_:)`, `zIndex`;
- `foregroundColor`, `NavigationView` and the other old names;
- `blur`, `mask`, `cornerRadius`, materials, `glassEffect`;
- colors of the asset catalogs, Markdown in a `Text`.

Right-to-left languages are laid out from left to right, and the page does not move above the keyboard.

The goal is every view and modifier SwiftUI has on the iPhone and the iPad. What is planned, with its priorities, is in [`Plugin/PLAN.md`](Plugin/PLAN.md).

### Requirements

| | |
| --- | --- |
| To build | Apple silicon Mac, Xcode 27, Swift 6.4.4 from swift.org, NDK r30, Java 17 or later |
| Android | 7 (API 24) and later, `arm64-v8a` only |
| Apple | iOS, iPadOS and tvOS 16, macOS 13, watchOS 9, visionOS 1 |

## How it works

- On Apple's platforms, Salangane is not there: Xcode compiles your screens against Apple's SwiftUI.
- On Android, a Swift module also named `SwiftUI` takes its place. Swift holds the state, computes the place of every view and writes a list of drawings.
- A small Kotlin library replays that list on an Android view, and sends back the fingers, the keyboard and the theme.
- Kotlin and Java come into Swift through [swift-java](https://github.com/swiftlang/swift-java).

Sizes and colors were measured on an iPhone. The same tests run against both SwiftUIs, and pictures of the screens are compared.

## Work on Salangane

```bash
swift package --disable-sandbox test-salangane
```

Every test, at the root, on an Android emulator and the iPhone simulator. Rules and internals: [`CLAUDE.md`](CLAUDE.md). What is left to do: [`Plugin/PLAN.md`](Plugin/PLAN.md).

## License

[MIT](LICENSE)
