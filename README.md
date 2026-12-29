# Salangane

Salangane has two goals:

- **Write your SwiftUI once.** The same screens run on iPhone, iPad, Mac, Apple TV, Apple Watch and Vision Pro with Apple's real SwiftUI, and on Android with a replacement written in Swift.
- **Make Android feel natural from Swift.** Kotlin, Java and Android's own classes are called like any other Swift code, with no JNI to write.

## SwiftUI, written once

```swift
import SwiftUI

struct Counter: View {
    @State private var count = 0

    var body: some View {
        VStack(spacing: 16) {
            Text("Tapped \(count) times").font(.title)
            Button("Tap me") { withAnimation(.bouncy) { count += 1 } }
                .buttonStyle(.borderedProminent)
        }
        .padding()
    }
}
```

This file is the same on every platform: no `#if`, no other `import`. On Android it keeps the look of iOS, not that of Material Design.

## Android, as naturally as possible

What SwiftUI does not cover stays within reach. Take a class in Java, or in Kotlin:

```java
public class Dice {
    private final int sides;
    public Dice(int sides) { this.sides = sides; }
    public int highest() { return sides; }
}
```

The build makes a Swift module of it, and Swift uses it as one of its own:

```swift
import KotlinImporter

func highest() -> Int32 { Dice(6).highest() }
```

It works the same way for [your Kotlin and your Java](#your-kotlin-and-your-java), [the libraries of Android](#a-library-of-android) and [Android's own classes](#androids-own-classes), Bluetooth or audio for example. A component of Android, such as a map, goes [in the middle of a SwiftUI screen](#a-view-of-android-in-a-screen). Not everything goes through yet: [what does, and what does not](#what-goes-through).

## Before you start

> [!WARNING]
> Salangane is an experiment, not ready for production. A good part of SwiftUI is still missing: read [what does not work yet](#what-does-not-work-yet) before you start. Its names and settings can still change.

- [Configure your project](#configure-your-project)
- [Interoperability](#interoperability-experimental) (experimental)
  - [Declare the modules](#declare-the-modules)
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

### 1. Install the tools, with the example

You need an Apple silicon Mac and Xcode 27 or later. `setup` looks for everything else (Swift from swift.org, its Android SDK, the NDK, Java, the Android SDK) and offers to install what is missing.

```bash
git clone https://github.com/frankois944/salangane.git
```

```bash
cd salangane/Example
```

```bash
swift package --disable-sandbox setup
```

```bash
swift package --disable-sandbox android --emulator
```

The last one builds the app, starts an emulator if no device is ready, installs the app and opens it. The emulator has to exist already: create one in Android Studio, with an arm64 image.

For Apple's platforms, open `Example/Example.xcodeproj` and run the `Example` scheme, or `ExampleWatch` for the watch. The `Android` scheme builds, installs and debugs the Android app from Xcode.

### 2. Lay out the sources

```
MyApp/
├── Package.swift          the Android app, described for SwiftPM
├── MyApp.xcodeproj        the apps for Apple's platforms
├── Sources/
│   ├── Common/            the screens, the texts, the images, the fonts: everywhere
│   ├── Android/           Swift for Android only
│   └── Apple/             Swift for Apple's platforms only
└── AndroidApp/            the Android project, created by the first build, then yours
    └── src/main/
        ├── kotlin/bridge/  your Kotlin, which Swift can call
        └── java/bridge/    your Java, if you have any
```

`Sources/Android` must exist, even empty. In the Xcode project, `Sources/Android` must not be compiled: [the example's](Example/Example.xcodeproj) shows how.

These are the usual names, and you can change them:

- **Swift of Android**: `sources:`, in the target of `Package.swift`, lists the folders that go to Android, `["Common", "Android"]` by default. For a folder outside `Sources`, write `path: "."` and start each one from the folder of `Package.swift`. In Xcode, give the new name to the `FOLDER_ANDROID` setting.
- **Your Kotlin**: `kotlin:`, in `androidSettings`, names its folder, from the one of `Package.swift`. A `res` folder and an `AndroidManifest.xml` found in it are taken too.

### 3. Write `Package.swift`

Depend on Salangane by its address: SwiftPM downloads it, with nothing to clone.

```swift
// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "MyApp",
    products: [.library(name: "MyApp", type: .dynamic, targets: ["MyApp"])],
    dependencies: [.package(url: "https://github.com/frankois944/salangane.git", branch: "main")],
    targets: [
        .target(
            name: "MyApp",
            dependencies: [.product(name: "Salangane", package: "Salangane")],
            androidSettings: .init(id: "com.example.myapp", name: "My app", version: "1.0", build: 1)
        )
    ]
)
```

`androidSettings` comes from a block of extensions at the end of the file. Add it once; `android` then keeps it up to date:

```bash
{ echo; echo "// salangane:start"; curl -fsSL https://raw.githubusercontent.com/frankois944/salangane/main/Plugin/DeployAndroid/Template/Extensions.swift; echo "// salangane:end"; } >> Package.swift
```

Android permissions go in `androidSettings` too: `permissions: ["INTERNET"]`.

`Package.resolved` keeps the version of Salangane you build with; `swift package update` takes the latest one. To change Salangane itself, clone it next to your app and write `.package(name: "Salangane", path: "../salangane")` instead.

### 4. Build

The first time, run `setup` in the folder of your app too: it finds the Android SDK, or asks where it is, and says what is missing.

```bash
swift package --disable-sandbox setup
```

```bash
swift package --disable-sandbox android
```

| Option | What it does |
| --- | --- |
| `--build-only` | builds without installing |
| `--release` | builds the release app, signed with your key if `AndroidApp/keystore.properties` gives one |
| `--debug` | installs a version Xcode can debug |
| `--device [name]` | chooses the device |
| `--emulator [name]` | chooses the emulator, and starts it if needed |
| `-- …` | passes what follows to Gradle |

`--disable-sandbox` is always needed: Gradle does not work inside SwiftPM's sandbox.

The Swift of the debug app is not optimised: it builds much faster, and runs slower than in the release app. `-- -Psalangane.swift=release` optimises it.

## Interoperability (experimental)

What SwiftUI does not cover is written for each platform. On Android, Swift calls Kotlin, Java and Android itself through modules made by the build: no JNI to write.

| You want to use | Declare in `Package.swift` | Read |
| --- | --- | --- |
| your own Kotlin or Java | `.kotlin("KotlinImporter")` | [Your Kotlin and your Java](#your-kotlin-and-your-java) |
| a library of Android | `.kotlin("Firestore", "group:name:version")` | [A library of Android](#a-library-of-android) |
| Android's own classes | `.kotlin("AndroidSDK", .bluetooth)` | [Android's own classes](#androids-own-classes) |
| a component of Android in a screen | the module it comes from | [A view of Android in a screen](#a-view-of-android-in-a-screen) |

To use the result from the screens you share, read [one interface for all platforms](#one-interface-for-all-platforms).

### Declare the modules

Each `.kotlin(…)` is a target of `Package.swift`, and becomes a Swift module of that name:

```swift
.kotlin("KotlinImporter"),                                             // your Kotlin and your Java
.kotlin("Firestore", "com.google.firebase:firebase-firestore:27.3.0"), // a library, as in Gradle
```

Then add their names to the dependencies of your app's target, with `.product(name: "SalanganeKotlin", package: "Salangane")`. The Swift that imports them goes in `Sources/Android`.

A module is imported again only when what it comes from changes: a class added to your Kotlin does not rebuild the modules of your libraries, nor of Android.

### Your Kotlin and your Java

Kotlin goes in `AndroidApp/src/main/kotlin/bridge`, Java in `AndroidApp/src/main/java`: next to the Kotlin files, Java ones are ignored.

```kotlin
// AndroidApp/src/main/kotlin/bridge/Greeter.kt
package bridge

class Greeter(private val name: String) {
    val greeting: String get() = "Hello, $name"
    fun listen(onChange: (String) -> Unit) = onChange(greeting)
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

Swift finds both in `KotlinImporter`:

```swift
// Sources/Android/Greeting.swift
import KotlinImporter
import SalanganeKotlin

func greet() -> String {
    let greeter = Greeter("Swift")
    // A lambda of Kotlin, answered by a Swift function.
    greeter.listen(callback { values in print(values.first??.toString() ?? "") })
    return greeter.getGreeting()
}

func highest() -> Int32 { Dice(6).highest() }
```

In the example: [`Device.kt`](Example/AndroidApp/src/main/kotlin/bridge/Device.kt).

### A library of Android

Name it as in Gradle, `group:name:version`. It comes with everything it depends on. Kotlin is only needed for its abstract classes, which Swift cannot answer yet.

Swift receives the main package of the library. When its classes are in several packages, name the others after it, or a single class:

```swift
.kotlin(
    "MapLibreAndroid", "org.maplibre.gl:android-sdk:13.8.1",
    "org.maplibre.android.maps", "org.maplibre.android.camera", "org.maplibre.android.geometry", "android.os.Bundle"
),
```

A package comes without those inside it: write `"org.maplibre.android.**"` to have them all. A function that mentions a class nobody named is left out: that is why `Bundle`, a class of Android, is there too.

In the example, written in Swift alone: [Firestore](Example/Sources/Android/FirestoreNotes.swift) and [MapLibre](Example/Sources/Android/CityMap.swift).

### Android's own classes

Ask for them by subject, by package or by class:

```swift
.kotlin("AndroidSDK", .bluetooth, .audio, "android.nfc", "android.os.Build"),
```

`"android.nfc"`, or `"android.nfc.*"`, is that package alone. `"android.nfc.**"` adds those inside it (`android.nfc.tech`, `android.nfc.cardemulation`). It needs two words at least, and Java's own classes stay one by one. The larger the choice, the longer the first build.

The ready-made subjects are `.bluetooth`, `.wifi`, `.audio` and `.video`, and you can add yours.

```swift
// Sources/Android/Sound.swift
import AndroidSDK
import KotlinImporter
import SalanganeKotlin

@MainActor final class Sound {
    private let audio = try? JavaClass<Salangane>().getContext()?.getSystemService("audio")?.as(AudioManager.self)
    private var watcher: AudioDeviceCallback?

    var volume: Int32 { (try? audio?.getStreamVolume(JavaClass<AudioManager>().STREAM_MUSIC)) ?? 0 }

    /// Called when headphones are plugged in or removed.
    func watch(_ onChange: @escaping @Sendable () -> Void) {
        // An abstract class of Android, answered in Swift.
        let watcher: AudioDeviceCallback = callback { _ in onChange() }
        audio?.registerAudioDeviceCallback(watcher, nil)
        self.watcher = watcher
    }
}
```

Two things can close the app:

- **a missing permission**: declare those you need in `androidSettings`, no subject brings them;
- **a function that does not exist on an older Android**: nothing checks it, test `Build.VERSION.SDK_INT` first.

In the example: [`Speaker.swift`](Example/Sources/Android/Speaker.swift), which plays and follows the sound.

### What goes through

| From Kotlin or Java | In Swift |
| --- | --- |
| constructors, properties, functions, static ones | the same; a property of Kotlin is read with `getName()` |
| optional values, lists, arrays | yes |
| a lambda, an interface, most abstract classes of Android | answered by a Swift function, with `callback` |
| a `suspend` function | `awaitResult` |
| an exception | an error, if the Kotlin function has `@Throws`; without it, the app closes |
| the collections of Java | `import JavaUtil`: `ArrayList<JavaString>()`, `HashMap` |
| an enum of Kotlin | no |
| a function that mentions a class nobody imported | no: it is left out, and the build writes it in its journal |

A class imported by two modules is two different types for Swift, and the build warns about it. `uses: ["AndroidSDK"]`, in the second `.kotlin(…)`, takes the classes of the first one instead.

### One interface for all platforms

The screens of `Sources/Common` hold no `#if`. What a system does in its own way is behind one interface, written once and provided by each side, like `expect` and `actual` in Kotlin Multiplatform. If one side forgets it, that side does not build.

#### For a function: a protocol

The interface, shared:

```swift
// Sources/Common/Platform.swift
@MainActor protocol Platform {
    var system: String { get }
}
@MainActor let platform: any Platform = CurrentPlatform()
```

Apple's side:

```swift
// Sources/Apple/CurrentPlatform.swift
import Foundation

struct CurrentPlatform: Platform {
    var system: String { ProcessInfo.processInfo.operatingSystemVersionString }
}
```

Android's side:

```swift
// Sources/Android/CurrentPlatform.swift
import AndroidSDK
import SalanganeKotlin

struct CurrentPlatform: Platform {
    var system: String { "Android \((try? JavaClass<Build.VERSION>().RELEASE) ?? "")" }
}
```

In the example: [`Platform.swift`](Example/Sources/Common/Platform.swift).

#### For a view: the same name on each side

No protocol: write the view twice, with the same name and the same `init`, in `Sources/Apple` and in `Sources/Android`. The screens then use it as any other view:

```swift
// Sources/Android/PlatformBadge.swift
import SwiftUI

struct PlatformBadge: View {
    let name: String
    var body: some View { Text(verbatim: name).padding(8).background(.green, in: .capsule) }
}
```

In the example: `PlatformBadge.swift` for [Apple](Example/Sources/Apple/PlatformBadge.swift) and for [Android](Example/Sources/Android/PlatformBadge.swift).

### A view of Android in a screen

Any `View` of Android, of a library or of your Kotlin goes in the middle of a SwiftUI screen, as `UIViewRepresentable` does for UIKit. Here, Android's own stars, asked for with `.kotlin("AndroidSDK", "android.widget.RatingBar")`:

```swift
// Sources/Android/RatingStars.swift
import AndroidSDK
import SalanganeKotlin
import SwiftUI

struct RatingStars: AndroidViewRepresentable {
    @Binding var value: Int

    @MainActor final class Coordinator {
        var value: Binding<Int>
        init(_ value: Binding<Int>) { self.value = value }
    }
    func makeCoordinator() -> Coordinator { Coordinator($value) }

    func makeView(context: ViewContext) -> RatingBar {
        let bar = RatingBar(context.android())
        bar.setNumStars(5)
        bar.setStepSize(1)
        let coordinator = context.coordinator
        let listener: RatingBar.OnRatingBarChangeListener = callback { values in
            let stars = Int(values.first??.as(RatingBar.self)?.getRating() ?? 0)
            MainActor.assumeIsolated { if coordinator.value.wrappedValue != stars { coordinator.value.wrappedValue = stars } }
        }
        bar.setOnRatingBarChangeListener(listener)
        return bar
    }

    func updateView(_ bar: RatingBar, context: ViewContext) {
        context.coordinator.value = $value
        bar.setRating(Float(value))
    }
}
```

Write a view with the same name in `Sources/Apple`, and the screens you share use `RatingStars(value: $stars)` on every platform.

| | |
| --- | --- |
| `makeView` | makes the view, once. `context.android()` is the `Context` Android's views ask for |
| `updateView` | called after it, then each time a value it reads changes |
| `dismantleView` | the view has left the screen, or Android closes the page |
| `makeCoordinator` | an object that lives as long as the view, for its listeners. Do not let a listener hold the view itself: use the one it receives, or neither would be released |
| `sizeThatFits` | the size, when the one Android measures is not the right one |
| `interaction` | who gets the fingers, see below |

`ViewContext` is what Apple calls `Context`: here, that name is Android's.

The view behaves as any other of the screen. `frame`, `padding`, stacks, `clipShape`, `opacity`, `rotationEffect`, `overlay`, sheets and transitions apply to it, in the same frame as the rest. In an `if` or a `ForEach`, it is made when it arrives, released when it goes, and stays the same when its row moves. When it changes size by itself, what is around it moves.

**Fingers.** The view gets those put on it, and the page takes them back as soon as it scrolls. A view that keeps them, as a slider does, is listened to. For what moves in every direction, such as a map, write `var interaction: AndroidViewInteraction { .nonCooperative }`: the page then never scrolls from there.

**Life.** When the phone turns or the page changes size, the view stays and is measured again. When Android makes a new page, the view is released and made again, and your `@State` stays. A component that has to know when the app leaves the screen reads `context.environment.scenePhase` in `updateView`, as the map of the example does.

What to know:

- a view drawn on a surface of its own (`SurfaceView`, for some videos and maps) cannot always be cut, turned or see-through: ask for its `TextureView` version, as `textureMode(true)` does for MapLibre;
- a file that imports a module holding `android.view.View` has two types named `View`: write `SwiftUI.View` there;
- the theme, the text size and the language of SwiftUI are not passed on to the view, and the keyboard does not go from a field of SwiftUI to one of Android;
- a function of Compose has to be put in a `ComposeView` by your Kotlin: nothing does it for you yet.

In the example: [`RatingStars`](Example/Sources/Android/RatingStars.swift) among the rows of a list, and [`CityMap`](Example/Sources/Android/CityMap.swift), a map of OpenStreetMap drawn by [MapLibre](https://maplibre.org), without a key, on Android as on the iPhone.

## What works

This is what Android has. On Apple's platforms, everything is Apple's. Each line was compiled for Android, and the [example](Example/Sources/Common) shows a good part of it:

| Screen of the example | What it shows |
| --- | --- |
| [`ControlsDemo`](Example/Sources/Common/ControlsDemo.swift) | buttons and a style of your own, switch, slider, stepper, picker, menu, text field, focus |
| [`LayoutDemo`](Example/Sources/Common/LayoutDemo.swift) | `Grid`, `LazyVGrid`, `ViewThatFits`, a `Layout` of your own |
| [`Drawing`](Example/Sources/Common/Drawing.swift), [`ChartDemo`](Example/Sources/Common/ChartDemo.swift) | `Canvas`, Swift Charts |
| [`Motion`](Example/Sources/Common/Motion.swift), [`GestureDemo`](Example/Sources/Common/GestureDemo.swift), [`Scrolling`](Example/Sources/Common/Scrolling.swift) | a spring, a finger that drags, a transition, a long page |
| [`WindowsDemo`](Example/Sources/Common/WindowsDemo.swift) | sheet, whole screen, popover, alert |
| [`StateDemo`](Example/Sources/Common/StateDemo.swift) | `@Observable`, `@Bindable`, `@Environment`, `@Entry`, `task`, `onChange` |
| [`Home`](Example/Sources/Common/Home.swift) | images, fonts, plurals, light and dark, navigation |
| [`NativeViewDemo`](Example/Sources/Common/NativeViewDemo.swift), [`MapDemo`](Example/Sources/Common/MapDemo.swift) | components of each system in a SwiftUI screen: stars in a list, a map |
| [`SoundDemo`](Example/Sources/Common/SoundDemo.swift), [`FirestoreDemo`](Example/Sources/Common/FirestoreDemo.swift) | what each platform does in its own way |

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

### State and data

- `@State`, `@Binding`, `@Bindable`, `@Observable`: only the views that read a value are built again.
- `@Environment`, with your own keys, `@Entry`, and `@Observable` objects.
- `@AppStorage` for enumerations stored as text, `@FocusState` for a `Bool`, `@GestureState`, `@ScaledMetric`.
- `PreferenceKey`, only with `anchorPreference` and `overlayPreferenceValue`.
- `onAppear`, `onDisappear`, `task`, `task(id:)`, `onChange`, `onSubmit`, `onGeometryChange`.

### Layout

- `frame`, `padding`, `fixedSize`, `aspectRatio`, `scaledToFit`, `scaledToFill`, `position`, `offset`, `layoutPriority`.
- `alignmentGuide`, and alignment on the first or last line of a text.
- `safeAreaInset` at the top and the bottom, `ignoresSafeArea`, `contentMargins`.
- `background`, `overlay`.

### Look

- Text: `font`, `fontWeight`, `bold`, `italic` on a `Text`, `monospacedDigit`, `lineLimit`, `minimumScaleFactor`, `multilineTextAlignment`, `dynamicTypeSize`.
- Colors: the system's (`red`, `orange`, `yellow`, `green`, `blue`, `purple`, `pink`, `brown`, `gray`…) in light and dark, `primary` to `quaternary`, `opacity`, `mix`, `resolve`, `LinearGradient`, `RadialGradient`.
- Effects: `opacity`, `scaleEffect`, `rotationEffect`, `clipped`, `clipShape`, `hidden`, `blendMode(.multiply)`.
- Light and dark, from the device or with `preferredColorScheme`, while the app runs.
- A page that scrolls goes up to the edges of the screen, blurred under the title bar and the clock (Android 12 and later).
- The colors of iOS 18 instead of those of Liquid Glass, if you choose them: `liquidGlass` in `SwiftUIPage`.

### Movement and touch

- `withAnimation`, `animation(_:value:)`, `Binding.animation`, `Animatable` (a `Shape` has to say it too). Curves `linear`, `easeIn`, `easeOut`, `easeInOut`, springs `spring`, `smooth`, `snappy`, `bouncy`, and `delay`.
- `transition` when a view arrives: `opacity`, `scale`, `move`, `combined`.
- `symbolEffect`: an approximate `.pulse` and `.bounce`.
- `onTapGesture`, `SpatialTapGesture`, `DragGesture`, `simultaneousGesture` with a tap, several fingers at once, `contentShape`, `allowsHitTesting`.
- Scrolling with a throw, `scrollTo`, animated or not.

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

- `android` builds, installs and opens the app; `setup` finds or installs what it needs.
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

Sizes and colors were measured on an iPhone. The same tests run against Apple's SwiftUI and against this one, and pictures of the screens are compared between iOS and Android.

## Work on Salangane

```bash
swift package --disable-sandbox test-salangane
```

This runs every test, at the root of the repository, on an Android emulator and in the iPhone simulator. [`CLAUDE.md`](CLAUDE.md) holds the rules of the project, how each part works and how to test a change; [`Plugin/PLAN.md`](Plugin/PLAN.md), what is left to do.

## License

[MIT](LICENSE)
