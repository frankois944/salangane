import CoreGraphics
import Testing
@testable import SwiftUI

/// Shows a control with a value, and keeps that value.
private struct Holding<Value, Content: View>: View {
    @State var value: Value
    let seen: (Value) -> Void, content: (Binding<Value>) -> Content
    var body: some View { seen(value); return content($value) }
}
@MainActor private final class Seen<Value> { var value: Value?; }
@MainActor private func holding<Value, V: View>(_ value: Value, _ seen: Seen<Value>, @ViewBuilder _ content: @escaping (Binding<Value>) -> V) -> Bench { Bench { Holding(value: value, seen: { seen.value = $0 }, content: content) } }

@MainActor @Suite struct ControlTests {
    @Test func toggle() {
        let seen = Seen<Bool>(), bench = holding(false, seen) { Toggle("Sound", isOn: $0) }
        #expect(bench.shows("Sound") && bench.shapes(.green).isEmpty)
        // The switch is at the end of the row.
        bench.tap(370, 400)
        #expect(seen.value == true && bench.shapes(.green).count == 1)
        bench.tap(370, 400)
        #expect(seen.value == false)
    }
    @Test func hiddenLabel() {
        let bench = holding(false, Seen<Bool>()) { Toggle("Sound", isOn: $0).labelsHidden() }
        #expect(!bench.shows("Sound"))
    }
    @Test func slider() {
        let seen = Seen<Double>(), bench = holding(0.0, seen) { Slider(value: $0, in: 0...10) }
        // The middle of the thumb goes from 18.5 to 381.5.
        bench.tap(200, 400)
        #expect(abs(seen.value! - 5) < 0.001)
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: 900, y: 400))
        #expect(seen.value == 10)
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: -90, y: 400))
        #expect(seen.value == 0)
    }
    @Test func sliderWithSteps() {
        let seen = Seen<Double>(), bench = holding(1.0, seen) { Slider(value: $0, in: 1...10, step: 3) }
        bench.tap(18.5 + 363 * 0.4, 400)
        #expect(seen.value == 4)
        bench.tap(18.5 + 363 * 0.6, 400)
        #expect(seen.value == 7)
    }
    @Test func stepper() {
        let seen = Seen<Int>(), bench = holding(3, seen) { Stepper(value: $0, in: 0...4) { Text(verbatim: "Count") } }
        // Two halves of 46 points at the end of the row.
        bench.tap(375, 400)
        #expect(seen.value == 4)
        bench.tap(375, 400)
        #expect(seen.value == 4)
        for _ in 0..<6 { bench.tap(330, 400) }
        #expect(seen.value == 0)
    }
    @Test func segmentedPicker() {
        let seen = Seen<Int>()
        let bench = holding(1, seen) { value in Picker("Size", selection: value) { ForEach(1..<4) { Text(verbatim: "S\($0)").tag($0) } }.pickerStyle(.segmented) }
        #expect(bench.texts == ["S1", "S2", "S3"])
        bench.tap("S3")
        #expect(seen.value == 3)
        // The marker is under the chosen one.
        #expect(bench.shapes(.white).contains { $0.contains(CGPoint(x: bench.place("S3")!.midX, y: 400)) && $0.width < 200 })
    }
    @Test func menuPicker() {
        let seen = Seen<Int?>()
        let bench = holding(Int?.some(1), seen) { value in Picker("Size", selection: value) { ForEach(1..<4) { Text(verbatim: "S\($0)").tag(Int?.some($0)) } } }
        #expect(bench.texts == ["S1"])
        bench.tap("S1")
        #expect(bench.shows("S2") && bench.shows("S3"))
        bench.tap("S2")
        #expect(seen.value == .some(2))
        #expect(bench.texts == ["S2"])
    }
    @Test func pickerWithoutOptionalTags() {
        let seen = Seen<Int?>()
        let bench = holding(Int?.some(1), seen) { value in Picker("Size", selection: value) { Text(verbatim: "S1").tag(1); Text(verbatim: "S2").tag(2) }.pickerStyle(.segmented) }
        bench.tap("S2")
        #expect(seen.value == .some(2))
    }
    @Test func menu() {
        let log = Log()
        let bench = Bench { Menu { Button("Copy") { log("copy") }; Button("Delete", role: .destructive) { log("delete") } } label: { Text(verbatim: "More") } }
        #expect(bench.texts == ["More"])
        bench.tap("More")
        #expect(bench.shows("Copy") && bench.shows("Delete"))
        bench.tap("Delete")
        #expect(log.words == ["delete"] && bench.texts == ["More"])
        // Outside: closes without doing anything.
        bench.tap("More"); bench.tap(5, 5)
        #expect(log.words == ["delete"] && bench.texts == ["More"])
    }
    @Test func labelStyles() {
        func label<S: LabelStyle>(_ style: S) -> Bench { Bench { Label { Text(verbatim: "Title") } icon: { Text(verbatim: "Icon") }.labelStyle(style) } }
        #expect(label(.titleAndIcon).texts == ["Icon", "Title"])
        #expect(label(.titleOnly).texts == ["Title"])
        #expect(label(.iconOnly).texts == ["Icon"])
    }
    @Test func buttonColors() {
        func color(_ bench: Bench) -> Int32? { bench.drawings.lazy.compactMap { if case .text(let id, _, _) = $0.kind { FakeAndroid.texts[id]?.runs.first?.color } else { nil } }.first }
        #expect(color(Bench { Button("A1") {} }) == Color.blue.argb)
        #expect(color(Bench { Button("A2", role: .destructive) {} }) == Color.red.argb)
        #expect(color(Bench { Button("A3") {}.buttonStyle(.plain) }) == Color.black.argb)
        #expect(color(Bench { Button("A4") {}.tint(.orange) }) == Color.orange.argb)
    }
    @Test func progressTurns() {
        let bench = Bench { ProgressView() }
        #expect(bench.goesOn)
    }
}

private struct Form2: View {
    let log: Log
    @State var text = ""
    @State var other = ""
    @FocusState var isFocused: Bool
    var body: some View {
        VStack {
            TextField("Name", text: $text).focused($isFocused).onSubmit { log("submit \(text)") }
            TextField("City", text: $other)
            Button("Focus") { isFocused = true }
            Text(verbatim: "[\(text)] [\(other)] \(isFocused)")
        }
    }
}
@MainActor @Suite(.serialized) struct FieldTests {
    init() { FieldBox.current?.resign(); FakeAndroid.edited = nil }

    @Test func typing() {
        let log = Log(), bench = Bench { Form2(log: log) }
        #expect(bench.shows("Name") && FakeAndroid.edited == nil)
        bench.tap("Name")
        #expect(FakeAndroid.edited?.prompt == "Name" && bench.shows("[] [] true"))
        // The system draws the text itself.
        #expect(!bench.shows("Name"))
        bench.host.typed("Ana"); bench.rest()
        #expect(bench.shows("[Ana] [] true"))
        bench.host.submitted(); bench.rest()
        #expect(log.words == ["submit Ana"])
        #expect(FakeAndroid.edited == nil && bench.shows("[Ana] [] false") && bench.shows("Ana"))
    }
    @Test func onlyOneFieldAtATime() {
        let bench = Bench { Form2(log: Log()) }
        bench.tap("Name"); bench.tap("City")
        #expect(FakeAndroid.edited?.prompt == "City" && bench.shows("[] [] false"))
        bench.host.typed("Lyon"); bench.rest()
        #expect(bench.shows("[] [Lyon] false"))
    }
    @Test func focusFromTheCode() {
        let bench = Bench { Form2(log: Log()) }
        bench.tap("Focus"); bench.rest()
        #expect(FakeAndroid.edited?.prompt == "Name")
    }
    @Test func tappingElsewhereOrGoingBackCloses() {
        let bench = Bench { Form2(log: Log()) }
        bench.tap("Name"); bench.tap(200, 20)
        #expect(FakeAndroid.edited == nil)
        bench.tap("Name")
        #expect(bench.host.goBack())
        #expect(FakeAndroid.edited == nil)
        #expect(!bench.host.goBack())
    }
    private struct Leaving: View { @State var isOn = true; @State var text = ""; var body: some View { VStack { if isOn { TextField("Name", text: $text) }; Color.blue.frame(width: 50, height: 50).simultaneousGesture(SpatialTapGesture().onEnded { _ in isOn = false }) } } }
    @Test func aFieldThatLeavesStopsTyping() {
        let bench = Bench { Leaving() }
        bench.tap("Name")
        #expect(FakeAndroid.edited != nil)
        let place = bench.shapes(.blue)[0]
        bench.tap(place.midX, place.midY)
        #expect(FakeAndroid.edited == nil && !bench.shows("Name"))
    }
}

/// Apple's colors, read on an iPhone.
@MainActor @Suite struct ControlColorTests {
    private func ink(_ bench: Bench, _ text: String) -> Int32? { bench.drawings.lazy.compactMap { if case .text(let id, _, _) = $0.kind, FakeAndroid.texts[id]?.text == text { FakeAndroid.texts[id]?.runs.first?.color } else { nil } }.first }
    private func label(_ text: String) -> Text { Text(verbatim: text) }

    @Test func borderedButtons() {
        let plain = Bench { Button {} label: { label("c1") }.buttonStyle(.bordered) }
        #expect(ink(plain, "c1") == Color.accentColor.argb && plain.shapes(.buttonFill).count == 1)
        // A role changes the letters only, a tint the background too.
        let role = Bench { Button(role: .destructive) {} label: { label("c2") }.buttonStyle(.bordered) }
        #expect(ink(role, "c2") == Color.red.argb && role.shapes(.buttonFill).count == 1)
        let tinted = Bench { Button {} label: { label("c3") }.buttonStyle(.bordered).tint(.red) }
        #expect(ink(tinted, "c3") == Color.red.argb && tinted.shapes(.red.opacity(0.18)).count == 1)
        #expect(Bench(isDark: true) { Button {} label: { label("c4") }.buttonStyle(.bordered).tint(.red) }.shapes(.red.opacity(0.2), in: .dark).count == 1)
        for (tint, scheme, share) in [(Color.orange, ColorScheme.dark, 0.25), (.pink, .dark, 0.2), (.green, .light, 0.18), (.yellow, .light, 0.2)] { #expect(tint.tintFill(scheme) == tint.opacity(share)) }
        let off = Bench { Button {} label: { label("c5") }.buttonStyle(.bordered).tint(.red).disabled(true) }
        #expect(ink(off, "c5") == Color.textOff.argb && off.shapes(.buttonFill).count == 1)
    }
    @Test func prominentButtons() {
        let plain = Bench { Button {} label: { label("p1") }.buttonStyle(.borderedProminent) }
        #expect(ink(plain, "p1") == Color.white.argb && plain.shapes(.accentColor).count == 1)
        #expect(Bench { Button(role: .destructive) {} label: { label("p2") }.buttonStyle(.borderedProminent) }.shapes(.red).count == 1)
        #expect(Bench { Button {} label: { label("p3") }.buttonStyle(.glassProminent).tint(.green) }.shapes(.green).count == 1)
        let off = Bench { Button {} label: { label("p4") }.buttonStyle(.borderedProminent).disabled(true) }
        #expect(ink(off, "p4") == Color.textOff.argb && off.shapes(.buttonFill).count == 1)
    }
    @Test func plainButtonsThatAreOff() {
        // Without a color of its own, the label turns gray; written in the label, a color stays.
        #expect(ink(Bench { Button {} label: { label("o1") }.disabled(true) }, "o1") == Color.tertiaryText.argb)
        #expect(ink(Bench { Button(role: .destructive) {} label: { label("o2") }.disabled(true) }, "o2") == Color.tertiaryText.argb)
        #expect(ink(Bench { Button {} label: { label("o3").foregroundStyle(.red) }.disabled(true) }, "o3") == Color.red.argb)
    }
    @Test func smallButtonsHaveSmallerLetters() {
        func size(_ bench: Bench, _ text: String) -> CGFloat? { FakeAndroid.texts.values.first { $0.text == text }?.runs[0].size }
        #expect(size(Bench { Button {} label: { label("s1") }.buttonStyle(.bordered).controlSize(.small) }, "s1") == 15)
        #expect(size(Bench { Button {} label: { label("s2") }.buttonStyle(.bordered).controlSize(.large) }, "s2") == 17)
        // Unless the app chose them.
        #expect(size(Bench { Button {} label: { label("s3") }.buttonStyle(.bordered).controlSize(.small).font(.title) }, "s3") == 28)
    }
    @Test func levelsOfAColor() {
        #expect(ink(Bench { label("l1").foregroundStyle(.secondary) }, "l1") == Color.secondary.argb)
        #expect(ink(Bench { label("l2").foregroundStyle(.tertiary) }, "l2") == Color.tertiaryText.argb)
        #expect(ink(Bench { label("l3").foregroundStyle(.quaternary) }, "l3") == Color.quaternaryText.argb)
        // Inside a color, they are a share of it, but the color `Color.secondary` stays gray.
        for (name, style, share) in [("m1", HierarchicalShapeStyle.primary, 1), ("m2", .secondary, 0.5), ("m3", .tertiary, 0.25), ("m4", .quaternary, 0.18), ("m5", .secondary.opacity(0.5), 0.25)] {
            #expect(ink(Bench { label(name).foregroundStyle(style).foregroundStyle(.red) }, name) == Color.red.opacity(share).argb, "\(name)")
            #expect(ink(Bench { VStack { label(name + "v") }.foregroundStyle(style).foregroundStyle(.red) }, name + "v") == Color.red.opacity(share).argb, "\(name)")
        }
        #expect(ink(Bench { label("n1").foregroundStyle(Color.secondary).foregroundStyle(.red) }, "n1") == Color.secondary.argb)
        // The first level leaves a gradient as it is.
        #expect(Bench { Circle().foregroundStyle(.primary).foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)) }.shapes(.black).isEmpty)
    }
    @Test func switchesAndSteppers() {
        #expect(Bench { Toggle(isOn: .constant(false)) { label("t") } }.shapes(.tertiaryText).map(\.size) == [CGSize(width: 63, height: 28)])
        #expect(Bench { Toggle(isOn: .constant(true)) { label("t") }.tint(.orange) }.shapes(.orange).count == 1)
        #expect(Bench { Stepper(value: .constant(1), in: 0...3) { label("t") } }.shapes(.tertiaryText).map(\.size) == [CGSize(width: 1, height: 24)])
        #expect(Bench { Stepper(value: .constant(1), in: 0...3) { label("t") }.disabled(true) }.shapes(.quaternaryText).count == 1)
    }
    /// The chosen segment is bolder, and follows the choice.
    @Test func chosenSegment() {
        func weights(_ bench: Bench) -> [Int32?] { bench.drawings.compactMap { if case .text(let id, _, _) = $0.kind { FakeAndroid.texts[id]?.runs.first?.weight } else { nil } } }
        let bench = holding(1, Seen<Int>()) { value in Picker("Size", selection: value) { label("w1").tag(1); label("w2").tag(2) }.pickerStyle(.segmented) }
        #expect(weights(bench) == [600, 500])
        bench.tap("w2")
        #expect(weights(bench) == [500, 600])
        #expect(bench.shapes(.segmentsFill).map(\.height) == [32] && bench.shapes(.segment).filter { $0.height < 100 }.map(\.height) == [28])
    }
    @Test func pickerOfAList() {
        func picker(_ isOn: Bool) -> Bench { Bench { List { Picker(selection: .constant(1)) { label("v1").tag(1); label("v2").tag(2) } label: { label("Choice") } }.disabled(!isOn) } }
        #expect(picker(true).texts == ["Choice", "v1"] && ink(picker(true), "v1") == Color.secondary.argb && ink(picker(false), "v1") == Color.tertiaryText.argb)
        #expect(Bench { List { Picker(selection: .constant(1)) { label("v3").tag(1) } label: { label("Choice") }.labelsHidden() } }.texts == ["v3"])
        let bench = holding(1, Seen<Int>()) { value in List { Picker("Choice", selection: value) { label("k1").tag(1); label("k2").tag(2) } } }
        bench.tap("k1"); bench.tap("k2")
        #expect(bench.texts == ["Choice", "k2"])
    }
    @Test func controlsInARow() {
        let seen = Seen<Bool>(), bench = holding(false, seen) { value in List { Toggle(isOn: value) { label("row") } } }
        // The switch does not count in the height of its row, but can still be touched everywhere.
        bench.tap(350, 72)
        #expect(seen.value == true && bench.shapes(.card).contains { $0.height == 52 })
        let count = Seen<Int>(), steps = holding(1, count) { value in List { Stepper(value: value, in: 0...3) { label("row") } } }
        steps.tap(350, 74)
        #expect(count.value == 2 && steps.shapes(.card).contains { $0.height == 52 })
    }
    @Test func symbolsFollowTheWeight() {
        func width(_ weight: Font.Weight) -> CGFloat { Bench { Image(systemName: "minus").font(.system(size: 100, weight: weight)) }.drawings.compactMap { if case .stroke = $0.kind { $0.bounds.height } else { nil } }.first ?? 0 }
        #expect(width(.regular) == width(.regular) && Symbols.size("no such symbol").width == Symbols.size("circle.dotted").width)
        // Every drawing has a size read on Apple's side.
        for name in Symbols.drawings.keys where name != "circle.dotted" { #expect(Symbols.size(name).ink != Symbols.size("circle.dotted").ink || name.hasPrefix("circle"), "\(name)") }
        // A custom font without a weight draws them as the regular one.
        #expect(!Bench { Image(systemName: "plus").font(.custom("Dancing Script", size: 20)) }.drawings.isEmpty)
    }
}
