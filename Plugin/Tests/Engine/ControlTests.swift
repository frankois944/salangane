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
        // The thumb goes from 15 to 385.
        bench.tap(200, 400)
        #expect(abs(seen.value! - 5) < 0.001)
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: 900, y: 400))
        #expect(seen.value == 10)
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: -90, y: 400))
        #expect(seen.value == 0)
    }
    @Test func sliderWithSteps() {
        let seen = Seen<Double>(), bench = holding(1.0, seen) { Slider(value: $0, in: 1...10, step: 3) }
        bench.tap(15 + 370 * 0.4, 400)
        #expect(seen.value == 4)
        bench.tap(15 + 370 * 0.6, 400)
        #expect(seen.value == 7)
    }
    @Test func stepper() {
        let seen = Seen<Int>(), bench = holding(3, seen) { Stepper(value: $0, in: 0...4) { Text(verbatim: "Count") } }
        // Two halves of 50 points at the end of the row.
        bench.tap(375, 400)
        #expect(seen.value == 4)
        bench.tap(375, 400)
        #expect(seen.value == 4)
        for _ in 0..<6 { bench.tap(325, 400) }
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
