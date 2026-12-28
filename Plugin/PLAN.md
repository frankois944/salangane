# Development plan

What is planned for the plugin and not done yet. A finished step is checked here, and what it changes is described in `CLAUDE.md`, in the same commit.

Goal: any usual SwiftUI screen builds on Android without a change, looks as close as possible to iOS, and is as smooth as a native app.

## Order

1. **Tests first** (section 1): unit tests for what already exists, then compared screenshots and measured speed. Nothing big starts before that.
2. **Speed of the engine** (section 2): lists and drawing. The components built afterwards rely on it.
3. **What is ignored today** (section 3): it builds, but does nothing, so nobody is warned.
4. **Components and modifiers** (sections 4 and 5), by priority: **P1** almost every app needs it, **P2** common, **P3** rare.
5. **Accessibility** (section 6): its first step comes right after the speed of the engine, then every new component arrives with its own.
6. **Android views inside SwiftUI** (4.8): among the first P1, since they give access to everything the plugin does not have yet.

A feature is done when:

- [ ] it has unit tests, and a screen in the gallery (1.2), in `Common`, that builds on every Apple platform and on Android;
- [ ] its screenshots pass on both sides, light and dark, with normal and large text;
- [ ] it can be read and used with TalkBack;
- [ ] it does not slow down the measurements of 1.4;
- [ ] what it does not support is written here.

These boxes are a reminder for each feature: they are never checked here.

## 1. Tests (first)

iOS is always the reference: when both sides differ, Android changes.

### 1.1 Unit tests: catch up on what exists

The plugin was written without any. `swift package --disable-sandbox test-salangane` now runs them. What already works is covered first, before anything is added or rewritten: section 2 changes the layout and the lists in depth, and only these tests will tell whether something broke.

Where they run, to be settled first:

- [x] Our `SwiftUI` and `CoreGraphics` modules have the same names as Apple's: find out whether they can be tested on a Mac. Otherwise, the tests run on the emulator. They cannot: they run on the emulator, and those of `Common` in the iPhone simulator too, against Apple's SwiftUI.
- [x] One `swift package` command starts them all, Swift and Kotlin. Kotlin needs no library: an app tests itself with Android's `Instrumentation`.
- [x] A fake `Platform`, with texts of a known size, so that the layout can be tested without Android.
- [x] Expected values come from the real SwiftUI whenever possible, not from what our code returns today: a test must not freeze a mistake.

To catch up, in this order:

- [x] **P1** Layout (`Boxes.swift`): stacks, spacers, priorities, frames, padding, alignments and baselines, `Grid`, `LazyVGrid`, `ViewThatFits`, `Layout`, safe areas.
- [x] **P1** State (`View.swift`): `@State`, `@Binding`, `@Observable`, environment, `ForEach` identities. A changed value rebuilds what reads it, and nothing else, including inside `node.tracking`.
- [x] **P1** Lists and scrolling (`Lists.swift`, `Gestures.swift`): places of rows and sections, limits of the scrolling, fling, `scrollTo`.
- [x] **P1** Gestures (`Gestures.swift`): tap, drag, scroll, several fingers, cancelled by the system, played from a recorded list of fingers.
- [ ] **P1** Texts (`SalanganeTexts`): catalogs, languages, missing translations, typed keys, plurals in several languages, `zero`, compared with Apple's Foundation. Done, except the typed keys.
- [x] **P1** Bridge: `Bridge.swift` and `Bridge.kt` have the same functions, and `Renderer` and `Drawings.kt` agree on every command. The app that tests itself reads the pixels Kotlin draws.
- [x] **P1** Navigation and windows (`Windows.swift`): path, back button, sheets, popovers, alerts, menus, and what closes them.
- [x] **P2** Controls (`Controls.swift`): `Button`, `Toggle`, `Picker`, `Slider` with its steps and limits, `Stepper`, `TextField` and its focus.
- [x] **P2** Lifecycle: order of `onAppear`, `onDisappear`, `task` and `onChange`, compared with iOS.
- [ ] **P2** Animation (`Host.swift`): curves, springs, a change in the middle of a movement, transitions, reduced motion. Done, except the reduced motion and `transition` when leaving.
- [x] **P2** Shapes and colors (`Paths.swift`, `Colors.swift`): operations on paths, trimming, gradients, light and dark.
- [x] **P2** Kotlin: measured texts (`Texts.kt`), replayed drawings (`Drawings.kt`), the text field (`Screen.kt`).
- [x] **P2** Life of the page: rotation, language change, background, page recreated by Android with the same `Host`.
- [x] **P2** `SavedDefaults`, `Overrides`, `@Entry`, callbacks from Kotlin (`Callbacks.swift`).
- [x] **P2** The tool: `AndroidProject.swift`, `ManifestBlock.swift`, reading the Xcode project, `ImportKotlin.kt`.
- [x] **P3** `Charts`, and the views written for UIKit.
- [ ] One test for each pitfall listed in `CLAUDE.md` that can be reproduced.

From then on: a new feature comes with its tests, and a fixed bug with the test that shows it.

- [x] Measure the coverage, to find what was forgotten. It must be as high as possible and never go down. `test-salangane --coverage`, on 2026-12-27: 96.9 % of our Swift on Android, 97.7 % of the Kotlin and of the Gradle tasks, 98.3 % of what the `android` and `setup` commands do.

### 1.2 A gallery of screens

- [ ] A gallery in `Example/Sources/Common`: one small screen per component, showing all its states (normal, pressed, disabled, selected, empty, long text). `Gallery.swift` has seventeen screens; pressed and very long texts are missing.
- [x] Open a given screen directly at launch, on both sides, without going through the menu. The `gallery` setting is enough.
- [x] Fixed content: no current date, no random value, no network.
- [ ] A fixed clock: `Host.frame(at:)` already receives the time, so an animation can be stopped at a chosen moment on Android. Find the equivalent for iOS, or only compare its start and end.
- [ ] A few complete screens as well (settings, form, long list, chat, detail page): components can each be right and still be wrong together.

### 1.3 Screenshots: iOS against Android

- [x] One `swift package` command that builds both apps, opens every screen, takes the pictures and compares them. No script to run by hand.
- [x] Pictures from `simctl` and `adb`, which need no new library.
- [x] The same size in points on both sides, and the same safe areas. The system bars are left out of the comparison.
- [x] Three comparisons, because fonts and symbols can never be identical:
  - **Places**: the frame of each named element, on both sides. The limit is a tenth of a point for most screens, a little more for images and fonts, and 2 and 8 points for the symbols and the letters of the system. This is the most reliable one.
  - **Picture**: the part of what is drawn that differs, flat colors without tolerance and edges with half a point, with a limit per screen, written next to it with its reason.
  - **Android against its previous picture**: almost no tolerance. It catches what breaks without anyone noticing.
- [x] A screen with the same free font on both sides (`Font.custom`), so that a difference in layout is not hidden by a difference in letters: all of them now, and the same icons, except `system` and `symbols`.
- [x] A report in HTML: iOS, Android, the difference, sorted from worst to best.
- [x] Decide where the reference pictures live: in the repository, `Plugin/Tests/References`. They are light.

Variants, on a chosen set of screens and not on all of them:

- [x] light and dark: every screen;
- [ ] small, normal and largest accessibility text;
- [ ] phone and tablet, portrait and landscape;
- [ ] a long language (German), a right-to-left one (Arabic), one without spaces (Japanese);
- [ ] Android 7, the oldest supported, and the latest.
- [x] with and without Liquid Glass: the newest iOS, and iOS 18, the last one before it. Android is asked for the same design (`liquidGlass`).

### 1.4 Speed

Measured on a real device, with an app in `release`: an emulator says little about speed. The comparison is the same screen written in Compose, on the same device.

- [ ] Choose two devices: a recent one at 120 Hz, and a slow one.
- [ ] Measure separately, for each frame: Swift (update, layout, drawing list), the passage through JNI, the replay in Kotlin, the graphics card.
- [ ] Tools: `dumpsys gfxinfo`, Perfetto, and markers in the code that cost nothing when off.
- [ ] Results kept from one version to the next, with a warning when one gets worse by more than 10 %.

| What | Proposed goal |
| --- | --- |
| Frame while scrolling | under 16.6 ms at 60 Hz, 8.3 ms at 120 Hz, for 99 % of frames |
| List of 10 000 rows, opening | close to a list of 100 rows |
| List of 10 000 rows, memory | does not grow with the number of rows |
| Late frames | no more than the Compose version |
| Finger to screen | no more than one frame behind the Compose version |
| Nothing moves | no frame computed, processor at rest |
| Cold start | measured first, goal set afterwards |
| Size of the app | measured first, goal set afterwards |

Screens to measure:

- [ ] lists of 100, 1 000 and 10 000 rows, with rows of varying heights, then with images;
- [ ] a grid of images;
- [ ] a value that changes 60 times a second in a large screen;
- [ ] a hundred views animated together;
- [ ] a `Canvas` with thousands of strokes;
- [ ] opening a page and a sheet;
- [ ] typing in a long form;
- [ ] ten minutes of use, to find memory that is never given back.

### 1.5 Running them automatically

- [ ] Prepare the GitHub Actions workflows (`.github/workflows`) that run the unit tests. They call the same `swift package` command as on a developer's machine (1.1), with no logic of their own.
- [ ] On every pull request: builds of all platforms, unit tests, screenshots of a small set.
- [ ] Every night: all the screenshots, all the variants.
- [ ] Before a release: speed, on real devices.
- [ ] Every week: a scheduled workflow checks whether a newer `swift-java` than the one in `Package.swift` exists. If so, it makes a new release of the binaries as done by hand today, with `swift-java.sh` on an Apple silicon Mac: build, try them with a local `path:` (the example, `FirestoreDemo` and `@Entry`), then `./swift-java.sh --publish --no-build`, and open a pull request with the updated `Package.swift`. Nothing is published if the build or the try fails, and nothing is done if the release already exists (its pull request is still open).

### 1.6 Faster tests on Android

On 2026-12-27, a whole `test-salangane` went from 7 min 27 to between 2 min 45 and 3 min 30, on the same Mac, with every test kept. The builds went from 291 seconds to between 160 and 200, at the same time as the rest; the app that tests itself from 62 to 29, the pictures from 90 to 73. The first run after a cleaning takes about a minute and a half more: the app and the builds each fill their own Swift folder. No test is removed or weakened to go faster, and the coverage does not go down.

- [x] Measure each scenario of `Build.swift`, with and without `--coverage`, before changing anything. `Plugin/Tests/.build/times.txt` now says it after every run.
- [x] Builds: 40 seconds were spent waiting between two tries of a build that fails on purpose, and as much building everything again for another folder of the same SDK. With `--coverage`, they share one Gradle.
- [x] Run at the same time what does not share the device or a build folder.
- [x] Builds, still the longest part: those of the release app, of Xcode and of the device were tried next to the others, in a copy of their own, and not kept. On a Mac with 16 GB, three runs of each, in turn: 146, 170 and 142 seconds instead of 169, 175 and 165. 17 seconds on average, not every time, for two to three times more memory written to the disk. To be tried again on a Mac with more memory.
- [ ] Pictures: show several screens in one launch, instead of starting the app again for each. The builds end long after them: it would only make `--pictures` faster.
- [x] Say the result of each part as soon as it is known. In a terminal only: SwiftPM keeps everything until the end when it writes to a file.
- [x] An option for the app that tests itself only, `--app`, as `--engine`, `--build` and `--pictures` do for the rest.
- [x] Two runs on the same device give false failures: the second one waits, and says so.

New libraries or tools (test runner, benchmark) must be agreed on before they are downloaded.

## 2. Speed of the engine

Known today, from reading the code. To be measured (1.4) before and after each change.

- [ ] **P1** Real lazy containers: `LazyVStack` and `LazyHStack` are other names for `VStack` and `HStack`, and `List` and `LazyVGrid` build every row in advance. Only build what is visible, plus a margin, with estimated heights corrected as they become known.
- [ ] **P1** Keep the state of a row that leaves the screen, as SwiftUI does, and keep the scroll position steady when a height is corrected.
- [ ] **P1** `scrollTo` towards a row that is not built yet.
- [ ] **P1** Do not draw what is outside the screen: `ScrollBox` clips, but still sends all its content to Kotlin.
- [ ] **P1** Do not rebuild the whole drawing when only the scrolling moves: keep the drawing of each part (`RenderNode` from Android 10, another solution before).
- [ ] **P2** Only send through JNI what changed, in a buffer that is reused: a new `IntArray` is created for each drawing.
- [ ] **P2** `Drawings.kt` computes a fingerprint of every path and gradient on every frame: give them a stable number instead.
- [ ] **P2** Animate offset, scale, rotation and opacity without going through the views again.
- [ ] **P2** `saveLayer` without bounds takes the whole screen: give it a size, and avoid it for the opacity of a single shape.
- [ ] **P2** `Card` and `ListBox` add up the height of all rows, several times per pass: keep the positions.
- [ ] **P2** Rebuild less: skip a view whose values have not changed.
- [ ] **P3** Measure texts ahead of time, outside the main thread.
- [ ] **P3** Ask for the screen's highest refresh rate while something moves.

## 3. Accepted, but without effect today

These build and silently do nothing, or only part of it. The most misleading ones first.

- [ ] **P1** `shadow`.
- [ ] **P1** `onTapGesture(count:)`: the count is ignored, a double tap reacts to the first one.
- [ ] **P1** `submitLabel`, `autocorrectionDisabled`, `textInputAutocapitalization`: `Screen.edit` always asks for the same keyboard.
- [x] **P1** A page that scrolls up to the edges of the screen, blurred behind the title bar and under the clock.
- [ ] **P1** `navigationBarTitleDisplayMode`: large titles that shrink while scrolling.
- [ ] **P2** The glass of the buttons of a bar: a light circle with a thin border and a shadow on an iPhone, a gray one here.
- [ ] **P2** A button of the app in the title bar (`ToolbarItem`): black, in the same circle of glass, on an iPhone; blue and without any circle here. Seen in `WindowsDemo.swift`.
- [ ] **P2** A tap on the empty part of the title bar brings the page back to its top.
- [ ] **P3** The blur of a bar before Android 12: only its veil is there, and what is under it stays sharp.
- [ ] **P1** `Font` designs `rounded` and `monospaced`: only `serif` is known.
- [ ] **P2** `scrollDismissesKeyboard`, `scrollBounceBehavior`.
- [ ] **P2** `contentTransition`, `toolbarBackground`, `presentationCompactAdaptation`.
- [ ] **P2** `blendMode`: always multiplies, whatever the mode.
- [ ] **P2** `lineLimit(_:reservesSpace:)`, the lower bound of `lineLimit(_:)` with a range, and `TextField(axis:)`.
- [ ] **P2** `foregroundStyle` with two styles: the second one is ignored.
- [x] **P2** `RadialGradient`: `startRadius`.
- [ ] **P3** `RoundedCornerStyle.continuous`: corners are plain arcs, visible on large shapes.
- [ ] **P3** `Color` spaces: `displayP3` and `sRGBLinear` are treated as `sRGB`.
- [ ] **P1** Every `accessibility…` modifier: see section 6.
- [ ] **P2** `simultaneousGesture` with a `DragGesture`: only a tap works.
- [ ] **P2** `coordinateSpace:` of `DragGesture` and `SpatialTapGesture`, always local, and `SpatialTapGesture(count:)`.
- [ ] **P2** A `Shape` with `animatableData` only moves if it also says `Animatable`: Apple's `Shape` already is.
- [ ] **P2** `pickerStyle(.inline)`: opens a menu.
- [ ] A test that lists these functions, so that a new one cannot be added without being written here.

## 4. Components

Goal: every view and every modifier SwiftUI has on the iPhone and the iPad. What is common comes first, subject by subject (4.1 to 4.10); 4.11 holds everything else.

Already there: `Text`, `Image(systemName:)`, `Label`, `Button`, `Toggle`, `Picker`, `Menu`, `Slider`, `Stepper`, `ProgressView` (spinning), `TextField`, `LabeledContent`, `List`, `Section`, `Form`, stacks, `Grid`, `LazyVGrid`, `ScrollView`, `ViewThatFits`, `NavigationStack`, sheets, popovers, alerts, toolbars, shapes, `Canvas`, `TimelineView`, line charts.

### 4.1 Texts and typing

- [ ] **P1** `TextField` on several lines, with a value and a format, and a keyboard type (`keyboardType`).
- [ ] **P1** `SecureField`.
- [ ] **P1** `TextEditor`.
- [ ] **P1** Move the content above the keyboard: `Screen` does not follow the keyboard's size today.
- [ ] **P1** `AttributedString`, Markdown and links in `Text`.
- [ ] **P1** `underline`, `strikethrough`, `kerning`, `tracking`, `lineSpacing`, `baselineOffset`, `textCase`, `truncationMode`.
- [ ] **P2** `textSelection`, copy and paste.
- [ ] **P2** `textContentType`, connected to Android's autofill.
- [ ] **P2** `Text` with dates (`relative`, `offset`, `date`, `time`): only `timer` exists.
- [x] **P2** The height of a line to a fraction of a point, and the space where a line is cut, as on the iPhone.
- [ ] **P2** The letters of the system: Android's are more or less wide than Apple's, up to 8 points at the end of a line of the `system` screen. Space them as Apple's are.
- [ ] **P2** Images inside a `Text`.
- [ ] **P3** `TextRenderer`, selection inside a `TextField`.

### 4.2 Images and media

- [x] **P1** `Image("name")` and `Image(.name)` from the asset catalogs of `Common`, with their scales, dark and iPad versions: PNG and JPEG as they are, SVG as Android's vector images. What Android cannot show gives a warning in the build.
- [x] **P1** Fonts of `Common`, found by the names written in them, with their weights and variable ones.
- [x] **P1** `renderingMode`, `Image(decorative:)`, `scaledToFill`, `Label` and `Button` with an image.
- [ ] **P1** Colors from the asset catalog, `Color("name")` and generated names (`Color(.brand)`).
- [ ] **P1** `AsyncImage`, with a cache and decoding outside the main thread.
- [ ] **P1** `interpolation`, `resizable(capInsets:)`, and the parts to stretch written in a catalog.
- [ ] **P1** More symbols, `symbolRenderingMode`, `symbolVariant`, `imageScale`. A missing symbol must be reported at build time.
- [ ] **P2** `Image` in a `Canvas`, `Image(uiImage:)`.
- [ ] **P2** Images outside a catalog, and the versions of an image for one language.
- [ ] **P2** The font of the app in a `TextField` while it is edited.
- [ ] **P2** `PhotosPicker`, `fileImporter`, `fileExporter`.
- [ ] **P2** `VideoPlayer`, `Map`, `WebView`: through Android's own views (4.8).

### 4.3 Choosing and showing a value

- [ ] **P1** `DatePicker`, all its styles.
- [ ] **P1** `ProgressView` with a value, and its styles.
- [ ] **P1** Other styles: `pickerStyle(.wheel)`, `.navigationLink`, `.palette`, `toggleStyle(.button)`.
- [ ] **P1** `Slider`: `onEditingChanged`, labels at both ends. `Stepper`: any number, and custom actions.
- [ ] **P2** `ColorPicker`, `Gauge`, `ShareLink`, `Link`, `EditButton`, `RenameButton`, `PasteButton`.
- [ ] **P2** `ControlGroup`, `GroupBox`, `DisclosureGroup`, `OutlineGroup`, and their styles.
- [ ] **P2** `ContentUnavailableView`, `badge`, `redacted` (loading placeholders).
- [ ] **P2** `Menu`: submenus, sections, a primary action. `contextMenu`, with its preview.
- [ ] **P1** The look of an open `Menu`, or `Picker`: 250 points wide, rows of 42, glass and a shadow on an iPhone, where it covers what opened it. Ours is 219 points wide, with rows of 46, has no shadow, so its edge is lost on a white card, opens below, and sticks out of the card by 4 points. Seen in `ControlsDemo.swift`.
- [ ] **P3** `MultiDatePicker`, `SignInWithAppleButton` (to be decided: no equivalent on Android).

### 4.4 Lists and scrolling

- [ ] **P1** `List` with a selection, `onDelete`, `onMove`, `swipeActions`, `editMode`.
- [ ] **P1** `refreshable`.
- [ ] **P1** `searchable`, with suggestions and scopes.
- [ ] **P1** `listStyle`: `plain`, `grouped`, `insetGrouped`, `sidebar`. Only the iPad's `insetGrouped` exists.
- [ ] **P1** `listRowInsets`, `listRowBackground`, `listRowSeparator`, `listRowSpacing`, `listSectionSpacing`.
- [ ] **P1** `Form` with its own look: it is another name for `List` today.
- [ ] **P1** Headers that stay at the top (`pinnedViews`), collapsible sections.
- [ ] **P1** `LazyHGrid`.
- [ ] **P1** The physics of scrolling: same slowing down as iOS, bounce at the ends.
- [ ] **P2** `ScrollView` in both directions at once: only one works today.
- [ ] **P2** `scrollPosition`, `scrollTargetBehavior` (paging), `scrollTargetLayout`, `scrollTransition`, `containerRelativeFrame`, `onScrollGeometryChange`, `scrollClipDisabled`, `scrollDisabled`.
- [ ] **P3** `Table`, for tablets.

### 4.5 Navigation and windows

- [ ] **P1** `TabView`: tabs with badges, and pages to swipe (`.page`).
- [ ] **P1** `NavigationLink` with a direct destination, `NavigationPath`, `navigationDestination(isPresented:)` and `(item:)`. The path is only an array of one type today.
- [ ] **P1** Animated page changes, and going back by swiping from the edge, together with Android's predictive back.
- [ ] **P1** `NavigationSplitView`, for tablets and foldables.
- [ ] **P1** `presentationDetents`, `presentationDragIndicator`, and dragging a sheet down to close it.
- [ ] **P1** `popover` on a phone: an iPhone shows a sheet. Ours stays a small white bubble, without a shadow nor an arrow, hard to see on a white card. `presentationCompactAdaptation` then chooses (section 3).
- [ ] **P1** `alert`: on an iPhone, 320 points wide, its texts are on the left, the message in gray, and two buttons are side by side, "Cancel" first and in black. Ours is 339 points wide, with centered texts, the message in black, and the buttons one below the other, "Cancel" last and in blue.
- [ ] **P1** The page behind a sheet or an alert: 20 % darker on an iPhone, 42 % here.
- [ ] **P2** The bottom of a sheet: it goes down to the edge of the screen on an iPhone. Ours has round corners there too, with the dark page showing behind them.
- [ ] **P1** `confirmationDialog`.
- [ ] **P2** `toolbar`: bottom bar, `ToolbarItemGroup`, buttons above the keyboard, title menu.
- [ ] **P2** `inspector`, `TextField` inside an `alert`, `presentationCornerRadius`, `presentationBackgroundInteraction`.
- [ ] **P2** `onOpenURL`, connected to Android's links, and `handlesExternalEvents`.
- [ ] **P3** Several windows, `Settings`, `openWindow`, `DocumentGroup`.

### 4.6 Shapes, colors and effects

- [ ] **P1** Materials (`.ultraThinMaterial`…): real blur from Android 12, a translucent color before. `Glass.kt` already does it for the bars.
- [ ] **P1** `blur` on a view, `mask`, `cornerRadius`, `border`, `clipShape` with a style.
- [ ] **P1** `foregroundStyle(.tint)`.
- [ ] **P1** The missing system colors (`teal`, `mint`, `cyan`, `indigo`) and the level after `quaternary`.
- [ ] **P2** `AngularGradient`, `EllipticalGradient`, `MeshGradient`, `Color.gradient`, `ImagePaint`.
- [ ] **P2** All the blend modes, `compositingGroup`, `drawingGroup`.
- [ ] **P2** `brightness`, `contrast`, `saturation`, `grayscale`, `hueRotation`, `colorInvert`, `colorMultiply`.
- [ ] **P2** `rotation3DEffect`, `projectionEffect`, `transformEffect`, `visualEffect`.
- [ ] **P2** `ContainerRelativeShape`, `Shape` operations (`intersection`, `offset`, `scale`), `Path` from a text.
- [ ] **P2** `glassEffect`: an approximation, to be decided from the screenshots. See 4.10.
- [ ] **P3** `colorEffect`, `distortionEffect`, `layerEffect`: Metal has no equivalent, only Android 13 has shaders, written in another language.

### 4.7 Charts

- [ ] **P1** `PointMark` without `symbol`: nothing is drawn, Apple draws a dot. Seen in `ChartDemo.swift`.
- [ ] **P1** The texts of the axes: white unless the app gives them a color, so nobody sees them on a light page. Seen in `ChartDemo.swift`.
- [ ] **P2** `RuleMark`: 2.4 points thick on an iPhone, 1.1 here. And 40 points stay empty on the right of the chart, kept for an axis that is not there: an iPhone uses the whole width.
- [ ] **P2** `BarMark`, `AreaMark`, `RectangleMark`, `SectorMark`, `RuleMark` on both axes.
- [ ] **P2** Dates and texts on the axes, colors by series, legends, scales, scrolling, selection.

### 4.8 Android views inside a SwiftUI screen

Put a real Android component, a `View` or a Compose function, in the middle of a SwiftUI screen. Compose Multiplatform does the same on iOS with `UIKitView`; here it is the other way round. Maps, videos, web pages, the camera and advertising depend on it.

**How it is written.** A protocol made like `UIViewRepresentable`, so that there is nothing new to learn. The chapter "A view of Android in a screen" of `README.md` explains it, and `CLAUDE.md` says how it works.

```swift
struct MapView: AndroidViewRepresentable {
    let city: String
    func makeView(context: ViewContext) -> MapCard { MapCard(context.android()) }   // The app's Kotlin, imported by swift-java.
    func updateView(_ view: MapCard, context: ViewContext) { view.show(city) }
}
```

It lives in the app's `Android` folder. A view with the same name and the same `init` in `Apple`, a `UIViewRepresentable` for example, lets the screens of `Common` use it: still no `#if` in them.

First version:

- [x] **P1** The protocol: `makeView`, `updateView`, `dismantleView`, `sizeThatFits`, `Coordinator`. `updateView` is called when a value it reads changes.
- [x] **P1** Pass an Android view from Kotlin to Swift and back through swift-java, and give Swift the page's `Context`.
- [x] **P1** Size: Android measures the view, SwiftUI decides. `frame`, `padding` and stacks work as with any other view, and a view that changes size by itself asks for a new layout.
- [x] **P1** Place: the view follows its box in the same frame as the drawing, without lagging behind while scrolling.
- [x] **P1** Order: a sheet or an `overlay` goes over the Android view. No layers after all: the view is one more command in the list of drawings.
- [x] **P1** Clipping: a view that leaves a `ScrollView`, or sits in a rounded shape, is cut like the rest.
- [x] **P1** Fingers: the view receives its own, and gives them back when the page has to scroll. A map keeps them, a button does not prevent scrolling. `disabled` and `allowsHitTesting` are respected.
- [x] **P1** Life: created when it appears, released when it goes away. When Android recreates the page, the views are created again with the new `Context`, while the Swift state stays.
- [x] **P1** Events from the view to Swift, through the existing callbacks (`SwiftCallback.kt`), and `@Binding` in both directions.

Then:

- [ ] **P2** Abstract classes of the libraries answered from Swift, as those of Android are (`WriteCallbacks`).
- [ ] **P2** Compose: a composable function used in the same way, placed in a `ComposeView`. Compose is only added to the apps that ask for it, and the app still writes nothing from Gradle.
- [x] **P2** `opacity`, `offset`, `scaleEffect`, `rotationEffect` and transitions applied to the Android view.
- [ ] **P2** Theme, text size, language and direction of the SwiftUI environment passed on to the view.
- [ ] **P2** Focus and keyboard, going from SwiftUI fields to Android ones and back.
- [ ] **P2** Accessibility: the view's own elements appear at the right place in the tree of section 6.
- [ ] **P2** In a lazy list: reuse the views of the rows that left the screen.
- [ ] **P2** Ready-made views, the same on both sides: web page, video, map.
- [ ] **P2** The opposite: a SwiftUI screen inside an existing Android app. Only a whole page is possible today.
- [ ] **P3** A whole Android page (`Activity`) opened from SwiftUI, with its result.

To try, on both sides:

- [x] A gallery screen (`views`) with a native view in a stack, in a scrolling page and in a rounded shape. Under a sheet, in the app that tests itself.
- [x] Unit tests: size, place, creation and release, a page recreated by Android, turned, of another size or density, in the background, closed.
- [ ] Speed: a list with an Android view in each row, compared with the same one in Compose.

What will remain different: a view drawn on its own surface (`SurfaceView`, used by some videos and maps) cannot always be clipped, rotated or made translucent. Use its `TextureView` version when there is one.

### 4.9 Light and dark

- [x] **P1** Follow the theme of the device, while the app runs: colors of the system, gradients, the text being typed. A part of the page with its own theme (`environment(\.colorScheme, …)`) keeps it.
- [x] **P1** `preferredColorScheme`: for the whole window, given back to the device with `nil`, with the system bars. Not copied from iOS: there, a sheet that is already open stays dark when its page stops asking for it.
- [ ] **P2** An app forced from the Xcode project (`INFOPLIST_KEY_UIUserInterfaceStyle`), from its opening screen on. Today this screen, which Android draws before Swift starts, follows the device.

### 4.10 Controls that move, and Liquid Glass

On an iPhone, a switch, a slider and a button move under the finger, and turn into glass. Ours change at once, or fade. What Apple does was measured: `MEASUREMENTS.md`.

**Liquid Glass on Android.** Decided: it will be done, as close to Apple's as Android allows, but later. The steps marked "Glass" below are that work.

**When the glass is not there.** Decided: under some version of Android, or on a device too slow for it, Liquid Glass stays off, and the controls take Apple's design from before it (iOS 18), not a glass that is only see-through.

- Proposed: Liquid Glass from Android 13 (API 33). It is the first version with everything the glass needs: `RuntimeShader` bends what is behind, and `RenderEffect.createRuntimeShaderEffect` puts it on a drawing. Android 12 only blurs (`createBlurEffect`).
- No later version adds anything the glass needs, read in the list of functions of Android 17. Android 16 mixes colors with a shader (`RuntimeXfermode`), of use for the light on the edge only; the blurred regions of Android 17 (`BlurRegion`) are for a `SurfaceView`, which we do not use. How fast each version is cannot be read there: it has to be measured.
- A recent device can be slow too: the version alone does not decide. The limit comes from measurements on real phones, never from an emulator.
- The springs cost almost nothing: they stay everywhere.
- The old design has other sizes and other colors, not only another look: lower rows, wider margins, a lower title bar, another blue, red, orange, purple and brown. Advice: take them all, as they are in iOS 18. A screen then has another layout without the glass, as on two iPhones, and an iPhone can still say what is right.

In this order:

- [ ] **P1** A spring stopped in the middle of its way keeps its speed: `Motion` (`Host.swift`) starts again from zero today. Everything below needs it.
- [ ] **P1** The buttons pressed: the opacities of iOS, and the way back with its spring. Ours are 0.7 and 0.5; an iPhone has 0.75, and 0.2 for `.borderless`.
- [ ] **P1** The slider: a tap on its bar must change nothing (the thumb jumps to the finger today), the first 10 points do not count, and it goes on when the finger leaves with some speed.
- [ ] **P1** The switch follows the finger: only a tap works today.
- [ ] **P1** The thumb of both grows, stretches and shrinks, white for now.
- [x] A setting chooses the design (`liquidGlass`, in `SwiftUIPage`), and the colors of the system follow it, those of the switch, the slider and the stepper included.
- [ ] **P2** The rest of the old design, for the devices without glass: switch, slider, stepper, segments, buttons, lists (the line between two rows included: thinner and darker), forms and title bar. Each part that is drawn lowers its limits (`oldLimits`, in `Pictures.swift`).
- [ ] **P2** Compare movements, not only pictures: the same finger on both sides, and the place of the thumb at each frame. The fixed clock of 1.2 comes first.
- [ ] **P2** Glass: the thumb of the switch and of the slider as a lens, from Android 13. It does not blur: the cheapest glass, and the one to measure first on real phones.
- [ ] **P2** Glass: the title bar and its buttons, the back button first. Only the blur under the bar is there today.
- [ ] **P2** Glass: `.buttonStyle(.glass)`, `.glassProminent` and `glassEffect`, with blur, then two pieces of glass that join.
- [ ] **P2** Glass: what chooses between it and the old design: the version of Android, then how smooth the device really is.

### 4.11 The rest of SwiftUI

Read in the interface of SwiftUI for iOS 27.3: about 420 modifiers of `View`, less than a hundred of which exist here. Below is what neither the code nor the rest of this plan had. Each line is to be cut into steps when its turn comes; those that make no sense on Android are then moved to "Not planned", with the reason.

- [ ] **P1** The old names still found in most apps: `foregroundColor`, `accentColor`, `edgesIgnoringSafeArea`, `navigationBarTitle`, `navigationBarItems`, `navigationBarHidden`, `statusBarHidden`, `autocapitalization`, `disableAutocorrection`, `tabItem`, `actionSheet`, `NavigationView`.
- [ ] **P1** Styles: `textFieldStyle`, `progressViewStyle`, `formStyle`, `labeledContentStyle`, `menuStyle`, `datePickerStyle`, `tabViewStyle`, `textEditorStyle`, `gaugeStyle`, `groupBoxStyle`, `controlGroupStyle`, `disclosureGroupStyle`, `indexViewStyle`, `tableStyle`, `navigationSplitViewStyle`.
- [ ] **P1** Values that go up and down the tree: `preference`, `transformPreference`, `transformAnchorPreference`, `backgroundPreferenceValue`, `coordinateSpace`, `environmentObject`, `containerValue`.
- [ ] **P1** Navigation bar: `navigationBarBackButtonHidden`, `toolbarBackgroundVisibility`, `toolbarColorScheme`, `toolbarTitleDisplayMode`, `toolbarTitleMenu`, `toolbarRole`, `navigationSubtitle`, `navigationDocument`, `navigationLinkIndicatorVisibility`, `navigationSplitViewColumnWidth`, `ToolbarSpacer`, `DefaultToolbarItem`.
- [ ] **P1** Lists: `scrollContentBackground`, `deleteDisabled`, `moveDisabled`, `selectionDisabled`, `headerProminence`, `listItemTint`, `listRowSeparatorTint`, `listSectionSeparator`, `listSectionSeparatorTint`, `listSectionMargins`, `listSectionIndexVisibility`, `sectionIndexLabel`, `sectionActions`, `swipeActionsContainer`, `reorderContainer`.
- [ ] **P2** Tabs: `Tab`, `TabSection`, `tabViewCustomization`, `tabViewBottomAccessory`, `tabBarMinimizeBehavior`, `defaultAdaptableTabBarPlacement`, `tabViewSearchActivation`, and the header, the footer and the bottom bar of the sidebar.
- [ ] **P2** Texts: `fontDesign`, `fontWidth`, `textScale`, `allowsTightening`, `lineHeight`, `writingDirection`, `typesettingLanguage`, `textRenderer`, `attributedTextFormattingDefinition`.
- [ ] **P2** Typing: `submitScope`, `textInputBorderShape`, `textInputFormattingControlVisibility`, `textSelectionAffinity`, `findNavigator`, `findDisabled`, `replaceDisabled`, `writingToolsBehavior`.
- [ ] **P2** Buttons and menus: `buttonBorderShape`, `buttonSizing`, `buttonRepeatBehavior`, `menuOrder`, `menuIndicator`, `menuActionDismissBehavior`, `paletteSelectionEffect`, `labelsVisibility`, `labelIconToTitleSpacing`, `labelReservedIconWidth`, `sliderThumbVisibility`, `badgeProminence`, `renameAction`.
- [ ] **P2** Scrolling: `defaultScrollAnchor`, `onScrollPhaseChange`, `onScrollVisibilityChange`, `onScrollTargetVisibilityChange`, `scrollIndicatorsFlash`, `scrollEdgeEffectStyle`, `scrollEdgeEffectHidden`, `scrollInputBehavior`, `scrollGestureAxisLock`, `safeAreaBar`.
- [ ] **P2** Search: `searchFocused`, `searchCompletion`, `searchSelection`, `searchToolbarBehavior`, `searchPresentationToolbarBehavior`, `searchDictationBehavior`.
- [ ] **P2** Layout: `ForEach(subviews:)`, `Group(subviews:)`, `gridCellAnchor`, `gridColumnAlignment`, `gridCellUnsizedAxes`, `scenePadding`, `geometryGroup`, `containerShape`, `containerBackground`, `containerCornerOffset`, `layoutDirectionBehavior`, `ArrangementView`, `onHingeChange`.
- [ ] **P2** Animation: `phaseAnimator`, `keyframeAnimator`, `matchedTransitionSource`, `symbolEffectsRemoved`.
- [ ] **P2** Look: `backgroundStyle`, `backgroundExtensionEffect`, `luminanceToAlpha`, `allowedDynamicRange`, `materialActiveAppearance`, `symbolColorRenderingMode`, `symbolVariableValueMode`, `privacySensitive`, `unredacted`, `invalidatableContent`, `GlassEffectContainer`, `glassEffectID`, `glassEffectUnion`, `glassEffectTransition`.
- [ ] **P2** Windows: `dialogIcon`, `dialogSuppressionToggle`, `dismissalConfirmationDialog`, `presentationContentInteraction`, `inspectorColumnWidth`, `persistentSystemOverlays`, `defersSystemGestures`.
- [ ] **P2** Focus: `focusable`, `focusedValue`, `focusedSceneValue`, `focusedObject`, `focusEffectDisabled`.
- [ ] **P2** Accessibility, once 6.2 is done: `accessibilityActions`, `accessibilityFocused`, `accessibilityIdentifier`, `accessibilityHeading`, `accessibilityRepresentation`, `accessibilityChildren`, `accessibilityRotor`, `accessibilityInputLabels`, `accessibilityCustomContent`, `accessibilityScrollAction`, `accessibilityZoomAction`, `accessibilityShowsLargeContentViewer`, `accessibilityChartDescriptor`, the `speech…` ones.
- [ ] **P3** Copy, paste, drag: `copyable`, `cuttable`, `pasteDestination`, `itemProvider`, `dragContainer`, `dragConfiguration`, `dropConfiguration`, `onDragSessionUpdated`, `onDropSessionUpdated`, `springLoadingBehavior`.
- [ ] **P3** Files and documents: `fileMover`, the `fileDialog…` ones, `DocumentGroupLaunchScene`, `NewDocumentButton`, `userActivity`, `onContinueUserActivity`.
- [ ] **P3** Pointer and pencil: `hoverEffect`, `defaultHoverEffect`, `onContinuousHover`, `onPencilDoubleTap`, `onPencilSqueeze`.
- [ ] **P3** `Chart3D`, `UIHostingConfiguration`, `EquatableView`, `defaultAppStorage`, `asyncImageURLSession`, and the columns of `Table`.

### 4.12 The screens of the example

`Example/Sources/Common` shows what Salangane can do, one screen per subject. They are sketches: they build everywhere and open on Android.

- [x] Sketches of the controls, the layouts, a chart, the gestures, the windows and the state.
- [ ] A screen of texts: styles, formats, a counter, fonts, symbols. Its sketch was taken out: `foregroundStyle` on a `Text` that is joined to another needs iOS 17, and the example starts at iOS 16. Android built it: our `Text` does not say from which iOS its functions exist.
- [ ] The chart, complete on Android: its points and the texts of its axes are missing (4.7).
- [x] Compare each of them with an iPhone, in light: iPhone 18 Pro with iOS 27.3, against Android 17. The controls at rest, the layouts, the gestures and the state look the same. What differs is in section 3 (title bar), 4.3 (menus), 4.5 (windows) and 4.7 (chart).
- [ ] The same comparison in dark, with the design from before Liquid Glass, and for the movements.
- [ ] Look at them on a watch, a Mac and Apple TV.
- [ ] A new component gets its place in one of these screens, as in `Gallery.swift`.

## 5. Everything around the components

### 5.1 State and data

- [ ] **P1** `@AppStorage` for `Bool`, `Int`, `Double`, `String`, `Data`, `URL` and optionals: only text enumerations work today.
- [ ] **P1** `@FocusState` with several fields: only `Bool` works today. `focused(_:equals:)`, `defaultFocus`.
- [ ] **P1** `ObservableObject`, `@Published`, `@StateObject`, `@ObservedObject`, `@EnvironmentObject`: still found in most apps. To be decided: they come from Combine, which Android does not have.
- [ ] **P1** `ForEach($items)`, which gives a binding to each element.
- [ ] **P2** `@SceneStorage`, `@Namespace`, `onPreferenceChange`, `onReceive`, `transformEnvironment`.
- [ ] **P2** The missing environment values: size classes, `layoutDirection`, `displayScale`, `calendar`, `timeZone`, `isPresented`, `refresh`, `colorSchemeContrast`.
- [ ] **P3** SwiftData (`@Query`): outside the plugin's scope for now.

### 5.2 Layout

- [ ] **P1** Right to left: leading is always on the left today. `layoutDirection`, `flipsForRightToLeftLayoutDirection`.
- [ ] **P1** Size classes, foldables and split screen.
- [ ] **P2** `safeAreaInset` on the sides, `safeAreaPadding`, `zIndex`, `gridCellColumns` and the other cell modifiers, custom alignments, `layoutValue`.
- [x] Guides of `alignmentGuide` kept through what surrounds a view, and a `ZStack` as large as what they push apart.
- [ ] **P3** A stack of a single view that comes from a `ForEach` or an `if`: Apple stops its guides there, we let them through.

### 5.3 Gestures and input

- [ ] **P1** `LongPressGesture`, `onLongPressGesture`, `TapGesture`.
- [ ] **P1** `MagnifyGesture`, `RotateGesture`.
- [ ] **P1** `sequenced`, `exclusively`, `simultaneously`, `highPriorityGesture`.
- [ ] **P2** `sensoryFeedback`: vibrations.
- [ ] **P2** `draggable`, `dropDestination`, `onDrag`, `onDrop`.
- [ ] **P2** Mouse, trackpad and keyboard: `onHover`, `keyboardShortcut`, `onKeyPress`.

### 5.4 Animation

- [ ] **P1** `animation` as `repeatForever`, `repeatCount`, `speed`, `timingCurve`, `interactiveSpring`.
- [ ] **P1** Animate a view that leaves: a transition only plays when it arrives today. `transition(.asymmetric)`, `.slide`, `.push`.
- [ ] **P1** `matchedGeometryEffect`.
- [ ] **P2** `withAnimation` with a completion, `withTransaction`, `transaction`, `Transition`, `CustomAnimation`.
- [ ] **P2** `PhaseAnimator`, `KeyframeAnimator`.
- [ ] **P2** `navigationTransition(.zoom)`.
- [ ] **P2** All the `symbolEffect`: only an approximate pulse and bounce exist.
- [ ] **P2** Compare the curves with iOS, frame by frame: springs above all.

### 5.5 System

- [x] Import Android's own packages and classes, by name, in `.kotlin(…)`.
- [x] Import them by subject too: `.bluetooth`, `.wifi`, `.audio`, `.video`, and those an app adds to `AndroidAPI`.
- [x] Several modules without classes in double: a warning, and `uses:` to share them.
- [x] Answer Android's abstract classes (`ScanCallback`, `BluetoothGattCallback`, `BroadcastReceiver`) in Swift, with `callback`: the build writes a subclass for each one asked for.
- [ ] **P2** The same for the abstract classes of the libraries (`LocationCallback`), and for those made with a value (`ContentObserver`).
- [ ] **P1** Deep links, permissions, and notifications: decide what belongs to the plugin and what stays in the app's Kotlin.
- [ ] **P2** `URLSession`: anything but reading an address (`data(from:)`, `data(for:)`).
- [ ] **P2** `Settings` of the system: bold text, high contrast, 12 or 24 hours.
- [ ] **P2** Emulators and devices other than 64-bit ARM: only `arm64-v8a` is built.
- [ ] **P3** Android widgets, Wear OS, Android TV, ChromeOS.

### 5.6 For the developer

- [ ] **P1** A list of what is supported, generated from the code and compared with Apple's SwiftUI. The one in `README.md` is written by hand.
- [x] **P1** An app that depends on Salangane by its address, without a clone: `setup` and `android` work that way, and `README.md` says how.
- [ ] **P1** A clear message when a function is missing, instead of the compiler's long error.
- [x] **P1** In Xcode, follow the imports of the `Android` folder (`JavaUtil`, `Firestore`, `KotlinImporter`, `SalanganeKotlin`): completion, quick help, and jumps to the Swift behind a type or a function. How it works is in `CLAUDE.md`, "The Android folder in the editor of Xcode".
- [ ] **P2** A shorter time between a change and the result on the device.
- [ ] **P2** Swift crashes that can be read (symbols kept aside).
- [ ] **P1** An Android app project that belongs to the app, next to its Swift (`Example/AndroidApp`), and is the base of the Android build. Done in debug; how it works is in `CLAUDE.md`, "The Android project".
  - [x] A basic Android project, with the place of the signing configuration. The developer changes what they want in it, and the build uses it as it is.
  - [x] Untouched, it builds: the logic stays in `Plugin/Android/Gradle/`, which the project only applies.
  - [x] `android` creates it from a template when it is missing, and never rewrites it afterwards.
  - [x] Decided: the Gradle plugin reads the values of `Package.swift` on every build and gives them as default values; the project wins. `AndroidProject.swift` checks the settings and creates the project.
  - [x] Decided: the app's Kotlin goes in the Android project, in `AndroidApp/src/main/kotlin/bridge`, unless `kotlin:` names another folder.
  - [x] What Gradle produces while building goes in `.build`, and existing apps build without a change.
  - [x] Keys and passwords stay outside the repository.
  - [x] Build it in release, signed.
  - [x] A `MainActivity.kt` in the project, which only starts the Swift, for the developer to change.
  - [ ] Open it in Android Studio or IntelliJ, and run the app from there. Its own `gradlew` builds the app, with the settings an IDE gives.
  - [x] Try the `Android` target in Xcode with this project: it builds, installs and prepares the debugger.
- [ ] **P1** A command that installs what the Android build needs: `swift package --disable-sandbox setup`. Today, the developer finds and places these tools alone.
  - [x] It downloads the Swift of swift.org, its Android SDK and the NDK, at the versions Salangane uses. What is already there is not downloaded again.
  - [x] Each file is checked (checksum or signature) before it is opened.
  - [x] Each tool goes where its own installer would put it: Swift and its Android SDK in Swiftly's folder, the NDK and the Android SDK in Google's. No folder of our own.
  - [x] It writes `sdk.dir` in `AndroidApp/local.properties`, and keeps the other lines.
  - [x] The tools already there are found by the usual variables and folders: `ANDROID_NDK_HOME`, `SWIFTLY_TOOLCHAINS_DIR`, the NDK of Android Studio.
  - [x] The versions are written in one place: `Plugin/dependencies.json`, which the commands, Gradle and `swift-java.sh` read.
  - [x] It first looks at the whole deployment environment, and says in one list what is ready, what is missing and how to get it. It looks at:
    - [x] the Swift tools: Swift, its Android SDK, the NDK;
    - [x] a Java for Gradle, at a version it accepts;
    - [x] the Android SDK (`sdk.dir`), with `platform-tools` (`adb`), the platform and the build tools of `compileSdk`, and its accepted licenses;
    - [x] a device ready to receive the app: a phone with USB debugging, or an arm64 emulator;
    - [x] Xcode, at the version the project needs, and an Apple silicon Mac;
    - [x] enough free space on the disk.
  - [x] In a terminal, it asks for each thing before installing it (yes, no, or another folder); `--install` installs everything without asking. Without a terminal and without that option, it only checks.
  - [ ] It works from a new clone and on a Mac without anything installed: try it on a new user account.
  - [x] `README.md` or a page it points to says which command to run first.
  - [x] `android` names this command when the tools are missing.
  - [x] Every command stops at once inside SwiftPM's sandbox, and says how to run it.
  - [x] Decided: it also installs Java and the Android SDK. The developer accepts the license, by answering or with `--accept-licenses`.
  - [x] Try the real downloads of Java and of the Android SDK, in a temporary home folder.
- [ ] **P1** Start an Android emulator from the plugin. Done for the emulators that already exist: `android --emulator`.
  - [x] Without a ready device, it starts one, waits until Android has really finished starting, then installs the app. A device already there is always used first.
  - [x] `--emulator [name]` and `--device [name]`: without a name, the first of the list.
  - [ ] When there is none, `setup` offers to create one: arm64 system image (its size said before downloading), a neutral name. The emulators of the developer are never changed.
  - [x] It stays open after the command, and is never stopped by it: another app may be using it.
  - [x] The `Android` target of Xcode asks for it.
  - [x] `test-salangane` uses the same code, and always the same device (`TestDevice.swift`).
  - [ ] Without a window for the tests on GitHub (`-no-window`).
  - [x] An emulator that does not start says why (no image, no space, no virtualization), instead of waiting forever.
- [ ] **P1** The tests on GitHub Actions, on an Apple silicon Mac. They install their tools with `setup`, like a developer: the command is then tried from nothing every time.
  - [ ] `setup` works without anyone to answer (done: `--install --accept-licenses`), and its folder can be kept from one run to the next (`actions/cache`).
  - [ ] First what needs no device: the tests of `android`, the example for every Apple platform, the common tests in the iPhone simulator, `android --build-only`.
  - [ ] To check first: where the Android tests run. The emulator needs virtualization, which GitHub's Apple silicon Macs did not offer, and only `arm64-v8a` is built, which the x86 emulators of its Linux machines do not take. Otherwise: a Mac of our own, a service with real devices, or an x86_64 build for the tests.
  - [ ] The workflow, in `.github/workflows`: choose Xcode 27, which GitHub offers, run `setup`, then `test-salangane`. No script of its own: what a test needs goes in these two commands, so that it runs the same way on a developer's Mac.
  - [ ] An option of `test-salangane` for what needs no device: today, `--apple` leaves out the tests of `android` and the builds, and `--build` asks for a device.
  - [ ] The compared pictures only fit the emulator they were taken on: left out, or with references of their own.
  - [ ] The coverage is sent to SonarQube Cloud, with `SONAR_TOKEN` in the secrets of the repository.
- [ ] **P1** Explicit settings for the Android build, and the build settings of Xcode followed.
  - [ ] New parameters of `androidSettings:`, relative to `path`, added without renaming anything: `kotlin:` (done: from the folder of `Package.swift`, `AndroidApp/src/main/kotlin/bridge` by default), `resources:` (`<kotlin>/res`), `manifest:` (`<kotlin>/AndroidManifest.xml`). `path:` (`Sources`) and `sources:` (`Common`, `Android`) already exist. They replace the paths written in `Extensions.swift`, `AndroidProject.swift`, `SalanganeApp.kt` and `CopyResources`. The Xcode project stays next to `Package.swift`, and what is generated stays in `.build`.
  - [x] Turn on `pass-build-settings-in-environment` on the `Android` target. `MARKETING_VERSION`, `CURRENT_PROJECT_VERSION` and `INFOPLIST_KEY_CFBundleDisplayName` give the version, the build number and the name. The identifier stays the one of `Package.swift`, unless `PRODUCT_BUNDLE_IDENTIFIER` is set on the `Android` target.
  - [x] Decided: from Xcode, its values win over `Package.swift`, as the Xcode project is already the reference; from the terminal, `Package.swift` applies. The two ways of building can then give different versions.
  - [x] Clean the environment before starting SwiftPM, Gradle and `adb`: Xcode also passes `SDKROOT`, `TOOLCHAINS` and `DEVELOPER_DIR`, which mislead the build. Tried: `swift package` receives them before the plugin can clean, and works, even on a new app.
  - [x] Debug or release. `CONFIGURATION` chooses: `Debug` does as `--debug`, `Release` builds the Swift and the app in release. From the terminal, a `--release` option does the same.
  - [x] Decided: the signature of the release app, which Android refuses to install without one. The debug key for trying it, and the app gives its own key to publish it, in the signing configurations of its Android project (above).
  - [ ] A short table of the default paths in `README.md`, and `CLAUDE.md` updated, including its line on Apple's settings.
  - [ ] Try the builds of the Apple platforms, `android --build-only`, the `Android` target in Xcode, and a Kotlin folder moved elsewhere.

## 6. Accessibility on Android

Goal: a screen written once can be used with TalkBack, as it is with VoiceOver. Nothing to do on Apple's side, where it is the real SwiftUI.

The idea: Swift builds an accessibility tree from the boxes already placed (`Box`), and Kotlin shows it to Android as virtual views.

### Today

- Already works: the text size (`fontScale` becomes `dynamicTypeSize`) and reduced motion.
- Builds, but does nothing: every `accessibility…` modifier (`Modifiers.swift`) returns `self`, and `AccessibilityNotification.Announcement` (`Controls.swift`) is empty.
- So TalkBack sees nothing: `Screen` is a single drawn surface. Only the `EditText` exists for Android, while typing.

### 6.1 Read and activate

The base of everything else, to be done alone first: it proves the design.

- [ ] Swift, new file `Accessibility.swift`: goes through the boxes and returns elements, each with a stable number, a frame on screen, a text, a role, a state and actions.
- [ ] `Text`, `Image` and `Button` are covered without any modifier. A button merges its content into one element.
- [ ] Only the top window is read (`layers.last`), without the hidden pages.
- [ ] Kotlin: an `AccessibilityNodeProvider` in `Screen`, with no new library. It handles touch exploration, focus and activation.
- [ ] `Bridge.swift` and `Bridge.kt`: two functions, one to read the tree, one to run an action. The tree is only computed when an accessibility service is on.

Done when: the home screen of the example can be read and its buttons activated with TalkBack.

### 6.2 Modifiers

- [ ] `accessibilityLabel`, `accessibilityValue`, `accessibilityHint`, `accessibilityHidden`.
- [ ] `accessibilityElement(children:)`: `ignore`, `combine`, `contain`.
- [ ] Traits, added and removed, and `accessibilityRespondsToUserInteraction`.
- [ ] `accessibilityAction`, named or not, `accessibilityAdjustableAction`, `accessibilitySortPriority`.

Their signatures do not change.

Done when: each modifier has the same effect with VoiceOver and TalkBack.

### 6.3 Controls

- [ ] `Toggle`: on or off, merged with its label.
- [ ] `Slider` and `Stepper`: a value that can be adjusted. `Slider` is only a `DragGesture` today, which TalkBack cannot use.
- [ ] `Picker`: one element per choice, with the chosen one marked. Today a single `PressBox` covers them all.
- [ ] `TextField`: present even without the focus, when no `EditText` exists.
- [ ] `ProgressView`.

Done when: every control can be read and changed without seeing the screen.

### 6.4 Scrolling and navigation

- [ ] Scroll with TalkBack, and bring an element on screen when it receives the focus (`ScrollBox.show`).
- [ ] Tell Android when a page, a sheet, an alert or a menu opens or closes, and put the focus in the right place.
- [ ] Close a window with TalkBack, when it can be dismissed.
- [ ] Mark the titles of pages and sections as headings.
- [ ] Send the announcements (`AccessibilityNotification.Announcement`).

Done when: all the screens of the example can be visited, there and back.

### 6.5 Finishing touches

- [ ] Focus with a keyboard.
- [ ] `UIView`: `isAccessibilityElement`, `accessibilityLabel`, `accessibilityTraits`.
- [ ] `Canvas` and `Charts`.
- [ ] The system's high contrast and bold text.

### Watch out for

- The numbers must follow the `Node`: otherwise TalkBack loses the focus each time a view is rebuilt.
- During an animation, frames change on every image: notifications sent to Android must be limited.
- `Plugin/` contains no language, so no built-in text. Proposed: the back button reads the title of the previous page; a symbol without a label is skipped when alone, and a button that only holds one is announced as a button.

### Checking

- A new "Accessibility" screen in `Example/Sources/Common`, compared between VoiceOver and TalkBack.
- `adb shell uiautomator dump` shows the tree Android receives, without having to listen to it.

## Not planned

- Copying Material Design: the screens keep the look of iOS.
- Being identical to the pixel: Apple's font and symbols may not leave its devices.
- What only exists on a Mac, Apple TV, Apple Watch or Vision Pro, such as `MenuBarExtra` or `ImmersiveSpace`.

## Long lists on Android

Goal: a list of thousands of rows opens at once and scrolls smoothly. Nothing to do on Apple's side, where it is the real SwiftUI.

The idea: first draw only what is on screen, then rebuild only the rows that change, and finally build only the rows close to the screen.

### Today

Found by reading the code, not measured yet.

- On every frame, `ScrollBox.draw` draws all its content, even off screen. Swift writes the commands of every row, copies them to Java, and Kotlin replays them all.
- `ListBox.parts` copies the array of rows for each row outside a `Section`: the cost grows with the square of their number, on every frame.
- `Drawings.kt` keeps 3,000 paths. Beyond that, each frame pushes out those the next one needs, and the cache is useless.
- `LazyVStack` and `LazyHStack` are only other names for `VStack` and `HStack`, and `LazyVGrid` builds everything too. The `onAppear` and `task` of every row start right away.
- Each new text creates at least one `StaticLayout` through JNI. In an `HStack`, it is also measured with no width, so cut at almost every letter.
- `ForEach` tracks all its rows together: an observable value read in the content of one row rebuilds them all. A `@State` inside a row stays local.

### 0. Measure

- [ ] A "Long list" screen in `Example/Sources/Common`, with 1,000 and 10,000 rows, in a `List` and in a `LazyVStack`.
- [ ] The time spent building, placing, drawing (Swift) and replaying (Kotlin), and the number of commands per frame.
- [ ] The figures of today written here, to compare after each step.

Done when: the figures confirm the order of the next steps, or change it.

### 1. Draw only what is visible

- [ ] `Renderer` knows the visible rectangle, in the current coordinates: `ScrollBox` and `EffectBox` change it along with the matrix.
- [ ] Stacks, grids and the cards of a list skip the children outside it, with a margin for what goes beyond its frame (shadow, `offset`).
- [ ] `ListBox.parts` without copies, and computed only when its content changes.

Done when: the number of commands per frame no longer depends on the number of rows, and the screens of the example look the same as before.

### 2. Rebuild only the rows that change

- [ ] In `ForEach`, each row is tracked separately and has its own `refresh`.
- [ ] The smallest width of a text is found without creating a `StaticLayout`.

Done when: changing a value read by one row only rebuilds that row.

### 3. Build only the rows close to the screen

- [ ] `ForEach` gives its identifiers first, and builds a row on request.
- [ ] Real `LazyVStack` and `LazyHStack`, then `List` and its sections, then `LazyVGrid`.
- [ ] The height of the rows not built yet is estimated, and corrected without the scrolling jumping.
- [ ] `scrollTo` reaches a row that does not exist yet.
- [ ] `onAppear`, `onDisappear` and `task` follow the rows that come and go.
- [ ] The `@State` of a row that left the screen is kept as on Apple's side: to be compared before choosing.

Done when: opening 10,000 rows takes about as long as opening 100.

### Watch out for

- Without step 3, Swift still goes through every row to know which are visible: cheap, but not free.
- A text that is no longer drawn is forgotten by `TextCache` after a while: it must be measured again when it comes back, as `TextBox.draw` already does.
- A row can produce several views, or none: one identifier is not always one box.
- The accessibility tree above must also cover the rows not drawn or not built: TalkBack scrolls to reach them.

### Checking

- The "Long list" screen, compared between iOS and Android: scrolling, `scrollTo`, a row that changes, a row added or removed.
- The other screens with a shadow, an `offset` or an animation near the edge of a `ScrollView`.
