import Foundation
import SwiftUI
import Testing

/// The place of the controls, which does not depend on the font: labels are blocks of a known size.
@MainActor @Suite struct ControlSizeTests {
    private func size(_ rect: CGRect?) -> CGSize { rect.map { CGSize(width: ($0.width * 100).rounded() / 100, height: ($0.height * 100).rounded() / 100) } ?? .zero }
    private var block: some View { Color.red.frame(width: 40, height: 20) }

    @Test func switches() {
        let stage = Stage { VStack {
            Toggle(isOn: .constant(true)) { block.named("label") }.named("row")
            Toggle(isOn: .constant(false)) { block }.labelsHidden().named("alone")
            Toggle(isOn: .constant(false)) { block }.fixedSize().named("tight")
            Toggle(isOn: .constant(false)) { block }.disabled(true).labelsHidden().named("off")
        } }
        #expect(size(stage["row"]) == CGSize(width: 300, height: 28) && size(stage["alone"]) == CGSize(width: 61, height: 28))
        #expect(size(stage["tight"]) == CGSize(width: 109, height: 28) && size(stage["off"]) == CGSize(width: 61, height: 28))
        #expect(stage["label"]!.midY == stage["row"]!.midY)
    }
    @Test func numbers() {
        let stage = Stage { VStack {
            Slider(value: .constant(0.5)).named("slider")
            Slider(value: .constant(2.0), in: 0...4, step: 1).frame(width: 100).named("short")
            Stepper(value: .constant(1), in: 0...3) { block }.named("stepper")
            Stepper(value: .constant(1), in: 0...3) { block }.labelsHidden().named("alone")
            Stepper(value: .constant(1), in: 0...3) { block }.fixedSize().named("tight")
        } }
        #expect(size(stage["slider"]) == CGSize(width: 300, height: 31) && size(stage["short"]) == CGSize(width: 100, height: 31))
        #expect(size(stage["stepper"]) == CGSize(width: 300, height: 32) && size(stage["alone"]) == CGSize(width: 93, height: 32))
        #expect(size(stage["tight"]) == CGSize(width: 141, height: 32))
    }
    @Test func segments() {
        func picker() -> some View { Picker(selection: .constant(1)) { Text(verbatim: "I").tag(1); Text(verbatim: "l").tag(2) } label: { block }.pickerStyle(.segmented) }
        let stage = Stage { VStack { picker().named("wide"); picker().font(.largeTitle).named("large"); picker().fixedSize().named("tight") } }
        #expect(size(stage["wide"]) == CGSize(width: 300, height: 31) && size(stage["large"]) == CGSize(width: 300, height: 31))
        #expect(size(stage["tight"]) == CGSize(width: 64, height: 31))
    }
    @Test func buttons() {
        let stage = Stage { VStack {
            Button {} label: { block }.named("plain")
            Button {} label: { block }.buttonStyle(.bordered).named("bordered")
            Button {} label: { block }.buttonStyle(.borderedProminent).named("prominent")
            Button {} label: { block }.buttonStyle(.bordered).controlSize(.mini).named("mini")
            Button {} label: { block }.buttonStyle(.bordered).controlSize(.small).named("small")
            Button {} label: { block }.buttonStyle(.borderedProminent).controlSize(.large).named("large")
            Button {} label: { block }.buttonStyle(.bordered).disabled(true).named("off")
        } }
        #expect(size(stage["plain"]) == CGSize(width: 40, height: 20))
        for name in ["bordered", "prominent", "off"] { #expect(size(stage[name]) == CGSize(width: 64, height: 34), "\(name)") }
        for name in ["mini", "small"] { #expect(size(stage[name]) == CGSize(width: 60, height: 30), "\(name)") }
        #expect(size(stage["large"]) == CGSize(width: 80, height: 50))
    }
    @Test func fields() {
        let sizes: [(String, Font, CGFloat)] = [("caption", .caption, 22), ("body", .body, 22), ("title3", .title3, 24), ("title2", .title2, 27), ("title", .title, 34), ("largeTitle", .largeTitle, 41), ("24", .system(size: 24), 29), ("40", .system(size: 40), 48)]
        let stage = Stage { VStack(spacing: 0) { ForEach(sizes, id: \.0) { name, font, _ in TextField(String("Name"), text: .constant("")).font(font).named(name) } } }
        for (name, _, height) in sizes { #expect(size(stage[name]) == CGSize(width: 300, height: height), "\(name)") }
    }
    @Test func waiting() {
        let stage = Stage { VStack {
            ProgressView().named("regular"); ProgressView().controlSize(.mini).named("mini"); ProgressView().controlSize(.small).named("small"); ProgressView().controlSize(.large).named("large")
            Divider().named("divider")
            HStack(spacing: 0) { Block("left", 20, 30); Divider(); Block("right", 20, 30) }.fixedSize().named("upright")
        } }
        #expect(size(stage["regular"]) == CGSize(width: 20, height: 20) && size(stage["large"]) == CGSize(width: 37, height: 37))
        #expect(size(stage["mini"]) == CGSize(width: 14, height: 14) && size(stage["small"]) == CGSize(width: 14, height: 14))
        #expect(size(stage["divider"]) == CGSize(width: 300, height: 0.33))
        // In a row, it stands between its neighbors.
        #expect(size(stage["upright"]) == CGSize(width: 40.33, height: 30) && stage["right"]!.minX - stage["left"]!.maxX < 0.5)
    }
    /// The icon is centered on the title, or on its first line. Alone in its line, a menu keeps the font of the system.
    @Test func labelsAndMenus() {
        func label(_ height: CGFloat) -> some View { Label { Block("title \(height)", 40, 20) } icon: { Block("icon \(height)", 10, height) } }
        func menu() -> some View { Picker(selection: .constant(1)) { Text(verbatim: "One").tag(1); Text(verbatim: "Two").tag(2) } label: { block }.pickerStyle(.menu) }
        let stage = Stage { VStack { label(6).named("low"); label(30).named("high"); menu().named("menu"); menu().font(.largeTitle).named("large menu") } }
        #expect(size(stage["low"]) == CGSize(width: 58, height: 20) && size(stage["high"]) == CGSize(width: 58, height: 30))
        for height in [CGFloat(6), 30] { #expect(abs(stage["icon \(height)"]!.midY - stage["title \(height)"]!.midY) < 0.4) }
        #expect(size(stage["menu"]) == size(stage["large menu"]))
    }
    /// The room a symbol takes, which moves everything next to it.
    @Test func symbols() {
        let sizes: [(String, CGSize)] = [
            ("star.fill", CGSize(width: 22.33, height: 20.67)), ("person.fill", CGSize(width: 18, height: 17.67)), ("gearshape.fill", CGSize(width: 20.33, height: 20.33)),
            ("plus", CGSize(width: 18, height: 17)), ("minus", CGSize(width: 18, height: 4.33)),
        ]
        let stage = Stage { VStack { ForEach(sizes, id: \.0) { name, _ in Image(systemName: name).named(name) }; HStack(alignment: .firstTextBaseline, spacing: 0) { Color.red.frame(width: 10, height: 10).named("base"); Image(systemName: "star.fill").named("star") } } }
        for (name, wanted) in sizes {
            let found = size(stage[name])
            #expect(abs(found.width - wanted.width) < 0.7 && abs(found.height - wanted.height) < 0.4, "\(name): \(found)")
        }
        #expect(abs(stage["base"]!.maxY - stage["star"]!.minY - 17.33) < 0.4)
    }
}

@MainActor @Suite struct CardTests {
    private func round(_ rect: CGRect?) -> [CGFloat] { rect.map { [$0.minX, $0.minY, $0.width, $0.height].map { ($0 * 3).rounded() / 3 } } ?? [] }
    private func row(_ height: CGFloat) -> some View { Color.red.frame(height: height) }

    @Test func rows() {
        let stage = Stage { Form { row(20).named("low"); row(40).named("high"); Toggle(isOn: .constant(true)) { row(20).named("label") }.named("toggle"); Slider(value: .constant(0.5)).named("slider"); row(20).named("last") } }
        // The card starts 35 points below the top, 16 from the sides, and keeps 20 points inside. A row is 52 points high, or 30 more than what it holds.
        #expect(round(stage["low"]) == [36, 51, 228, 20] && round(stage["high"]) == [36, 102, 228, 40])
        // A switch does not make its row higher.
        #expect(round(stage["toggle"]) == [36, 173, 228, 20] && round(stage["slider"]) == [36, 224, 228, 31] && round(stage["last"]) == [36, 286, 228, 20])
    }
    /// What has no height of its own takes the one of its row. A slider does too, but not in a form.
    @Test func rowsWithoutAHeight() {
        #expect(round(Stage { Form { Color.red.named("a"); row(20).named("b") } }["a"]) == [36, 50, 228, 22])
        let stage = Stage { List { Color.red.named("a"); Slider(value: .constant(0.5)).named("slider"); row(20).named("last") } }
        #expect(round(stage["a"]) == [36, 50, 228, 22] && round(stage["slider"]) == [36, 102, 228, 22] && round(stage["last"]) == [36, 155, 228, 20])
    }
    @Test func sections() {
        let stage = Stage(CGSize(width: 300, height: 900)) { Form {
            Section { row(20).named("a") } header: { row(20).named("a header") } footer: { row(16).named("a footer") }
            Section { row(20).named("b") }
            Section { row(20).named("c") }
            Section { row(20).named("d") } header: { row(20).named("d header") } footer: { row(16).named("d footer") }
            Section { row(20).named("e") } header: { row(20).named("e header") }
        } }
        #expect(round(stage["a header"]) == [36, 10, 228, 20] && round(stage["a"]) == [36, 56, 228, 20] && round(stage["a footer"]) == [36, 100, 228, 16])
        let b = stage["a footer"]!.maxY + 23.67 + 16, c = b + 20 + 16 + 35 + 16, d = c + 20 + 16 + 27.67
        for (name, top) in [("b", b), ("c", c), ("d header", d), ("d", d + 20 + 26), ("d footer", d + 20 + 10 + 52 + 8), ("e header", d + 20 + 10 + 52 + 8 + 16 + 16)] { #expect(abs(stage[name]!.minY - top) < 0.7, "\(name): \(stage[name]!.minY), not \(top)") }
    }
    /// Further than 16 points from the edges of the page, a card takes the whole width of its list.
    @Test func margins() {
        #expect(round(Stage { Form { row(20).named("a") }.frame(width: 240) }["a"])[0...2] == [50, 51, 200])
        #expect(round(Stage { Form { row(20).named("a") }.padding(.horizontal, 6) }["a"])[0...2] == [36, 51, 228])
    }
}
