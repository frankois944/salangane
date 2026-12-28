import CoreGraphics
import Testing
@testable import SwiftUI

/// The design from before Liquid Glass. Its colors were asked of iOS 18.6 itself; those of the controls were read in its pictures.
@MainActor @Suite struct DesignTests {
    private func old(_ color: Color, _ scheme: ColorScheme = .light) -> Color { var env = EnvironmentValues(); (env.colorScheme, env.hasLiquidGlass) = (scheme, false); return color.resolved(in: env) }
    private func new(_ color: Color, _ scheme: ColorScheme = .light) -> Color { var env = EnvironmentValues(); env.colorScheme = scheme; return color.resolved(in: env) }
    private func hex(_ color: Color) -> Int { Int(UInt32(bitPattern: color.argb) & 0xFFFFFF) }
    private func label(_ text: String) -> Text { Text(verbatim: text) }
    private func ink(_ bench: Bench, _ text: String) -> Int32? { bench.drawings.lazy.compactMap { if case .text(let id, _, _) = $0.kind, FakeAndroid.texts[id]?.text == text { FakeAndroid.texts[id]?.runs[0].color } else { nil } }.first }

    // MARK: The colors

    @Test(arguments: [
        ("red", Color.red, 0xFF3B30, 0xFF453A), ("orange", .orange, 0xFF9500, 0xFF9F0A), ("yellow", .yellow, 0xFFCC00, 0xFFD60A), ("green", .green, 0x34C759, 0x30D158),
        ("blue", .blue, 0x007AFF, 0x0A84FF), ("accent", .accentColor, 0x007AFF, 0x0A84FF), ("purple", .purple, 0xAF52DE, 0xBF5AF2), ("pink", .pink, 0xFF2D55, 0xFF375F),
        ("brown", .brown, 0xA2845E, 0xAC8E68), ("gray", .gray, 0x8E8E93, 0x8E8E93), ("primary", .primary, 0x000000, 0xFFFFFF),
    ]) func palette(name: String, color: Color, light: Int, dark: Int) { #expect(hex(old(color)) == light && hex(old(color, .dark)) == dark, "\(name)") }

    /// The app may ask for these numbers.
    @Test func resolved() {
        var env = EnvironmentValues(); (env.colorScheme, env.hasLiquidGlass) = (.light, false)
        #expect(Color.blue.resolve(in: env) == Color.Resolved(red: 0, green: Float(122.0 / 255), blue: 1))
    }
    @Test func whatIsMadeOfAColorFollows() {
        #expect(old(.red.opacity(0.5)) == Color(red: 1, green: 59.0 / 255, blue: 48.0 / 255, opacity: 0.5) && old(.red.opacity(0.5), .dark).alpha == 0.5)
        // Mixed with a color that has only one version, and with one that has as many.
        for scheme in ColorScheme.allCases {
            for other in [Color.white, .blue, .green] {
                #expect(old(Color.red.mix(with: other, by: 0.3), scheme).argb == old(.red, scheme).mix(with: old(other, scheme), by: 0.3).argb && old(other.mix(with: .red, by: 0.3), scheme).argb == old(other, scheme).mix(with: old(.red, scheme), by: 0.3).argb)
                #expect(new(Color.red.mix(with: other, by: 0.3), scheme).argb == new(.red, scheme).mix(with: new(other, scheme), by: 0.3).argb)
            }
        }
        var env = EnvironmentValues(); (env.colorScheme, env.hasLiquidGlass) = (.light, false)
        #expect(Gradient(colors: [.red, .blue]).perceptual(in: env).stops.first?.color == old(.red) && Gradient(colors: [.red, .blue]).perceptual(in: env).stops.last?.color == old(.blue))
    }

    // MARK: The page

    /// The page is drawn again in the other design, with its state and what is open.
    @Test func changes() {
        struct Page: View {
            @State private var count = 0
            @State private var isOpen = false
            var body: some View {
                VStack { Color.red; Button { count += 1; isOpen = true } label: { Text(verbatim: "count \(count)") } }.sheet(isPresented: $isOpen) { Text(verbatim: "sheet").foregroundStyle(.orange) }
            }
        }
        let bench = Bench { Page() }
        bench.tap("count 0")
        #expect(bench.shapes(.red).count == 1 && ink(bench, "count 1") == Color.blue.argb && ink(bench, "sheet") == Color.orange.argb)
        bench.setDevice(.light, hasLiquidGlass: false)
        #expect(bench.shapes(.red).isEmpty && bench.shapes(old(.red)).count == 1 && ink(bench, "count 1") == old(.blue).argb && ink(bench, "sheet") == old(.orange).argb)
        bench.setDevice(.dark, hasLiquidGlass: false)
        #expect(bench.shapes(old(.red, .dark)).count == 1 && ink(bench, "sheet") == old(.orange, .dark).argb)
        bench.setDevice(.light)
        #expect(bench.shapes(.red).count == 1 && ink(bench, "count 1") == Color.blue.argb)
    }
    /// Only the colors follow for now.
    @Test func theSizesStay() {
        func places(_ hasLiquidGlass: Bool) -> [CGRect] {
            Bench(hasLiquidGlass: hasLiquidGlass) { List { Toggle(isOn: .constant(false)) { label("a") }; Stepper(value: .constant(1), in: 0...3) { label("b") }; Slider(value: .constant(0.5)); Button("c") {}.buttonStyle(.bordered) } }.drawings.map(\.bounds)
        }
        #expect(places(true) == places(false))
    }

    // MARK: The controls

    @Test func switches() {
        for scheme in ColorScheme.allCases {
            let bench = Bench(isDark: scheme == .dark, hasLiquidGlass: false) { Toggle(isOn: .constant(false)) { label("t") } }
            #expect(bench.shapes(Color(red: 120.0 / 255, green: 120.0 / 255, blue: 128.0 / 255, opacity: scheme == .dark ? 0.32 : 0.16)).map(\.size) == [CGSize(width: 63, height: 28)])
        }
    }
    @Test func sliders() {
        for scheme in ColorScheme.allCases {
            let bench = Bench(isDark: scheme == .dark, hasLiquidGlass: false) { Slider(value: .constant(0.5)) }
            #expect(bench.shapes(Color(red: 120.0 / 255, green: 120.0 / 255, blue: 128.0 / 255, opacity: scheme == .dark ? 0.36 : 0.2)).map(\.height) == [6] && bench.shapes(old(.blue, scheme)).count == 1)
        }
    }
    @Test func buttons() {
        let bench = Bench(hasLiquidGlass: false) { VStack { Button {} label: { label("b1") }.buttonStyle(.bordered); Button {} label: { label("b2") }.buttonStyle(.bordered).tint(.orange); Button(role: .destructive) {} label: { label("b3") }.buttonStyle(.borderedProminent) } }
        #expect(ink(bench, "b1") == old(.blue).argb && bench.shapes(old(.orange.opacity(0.18))).count == 1 && bench.shapes(old(.red)).count == 1)
    }
    /// Its signs in order: their color, and how much of it is seen.
    private func signs(_ bench: Bench) -> [String] { bench.drawings.compactMap { if case .stroke(let argb, _) = $0.kind { "\(String(UInt32(bitPattern: argb), radix: 16)) \($0.opacity)" } else { nil } } }
    @Test func steppers() {
        for scheme in ColorScheme.allCases {
            func stepper(_ isOn: Bool, _ hasLiquidGlass: Bool) -> Bench { Bench(isDark: scheme == .dark, hasLiquidGlass: hasLiquidGlass) { Stepper(value: .constant(0), in: 0...3) { label("t") }.disabled(!isOn) } }
            let on = stepper(true, false), off = stepper(false, false), fill = old(.stepperFill, scheme), line = old(.stepperDivider, scheme)
            #expect(fill == new(.segmentsFill, scheme) && on.shapes(fill).count == 1 && on.shapes(line).map(\.size) == [CGSize(width: 1, height: 24)])
            // A sign that cannot be used is half seen; the whole control when it is off.
            let half = String(UInt32(bitPattern: old(.primary.opacity(0.5), scheme).argb), radix: 16), whole = String(UInt32(bitPattern: old(.primary, scheme).argb), radix: 16)
            #expect(Set(signs(on)) == ["\(half) 1.0", "\(whole) 1.0"] && Set(signs(off)) == ["\(half) 0.5", "\(whole) 0.5"])
            #expect(off.shapes(fill).count == 1 && off.shapes(line).count == 1)
            // With Liquid Glass, both turn gray and nothing fades.
            let gray = String(UInt32(bitPattern: new(.tertiaryText, scheme).argb), radix: 16)
            #expect(Set(signs(stepper(false, true))) == ["\(gray) 1.0"] && stepper(false, true).shapes(new(.quaternaryText, scheme)).count == 1)
        }
    }
}
