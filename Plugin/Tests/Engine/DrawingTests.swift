import CoreGraphics
import Foundation
import Testing
@testable import SwiftUI

@MainActor @Suite struct AnimationTests {
    /// Values given by Apple's `UnitCurve`.
    @Test(arguments: [(Animation.easeIn(duration: 1), [0.0935, 0.3154, 0.6219]), (.easeOut(duration: 1), [0.3781, 0.6846, 0.9065]), (.easeInOut(duration: 1), [0.1292, 0.5, 0.8708]), (.linear(duration: 1), [0.25, 0.5, 0.75])])
    func curves(_ animation: Animation, _ expected: [Double]) {
        for (time, value) in zip([0.25, 0.5, 0.75], expected) { #expect(abs((animation.progress(time) ?? 1) - value) < 0.002) }
        #expect(animation.progress(1.01) == nil)
    }
    /// Values given by Apple's `Spring(duration: 0.5, bounce:)`.
    @Test(arguments: [(0.0, [0.1313, 0.3577, 0.7154, 0.89, 0.9605, 0.9864, 0.9985]), (0.15, [0.1382, 0.3881, 0.7864, 0.9564, 1.0016, 1.006, 1.001]), (0.3, [0.1457, 0.4233, 0.8737, 1.0339, 1.0393, 1.0145, 0.9979])])
    func springs(_ bounce: Double, _ expected: [Double]) {
        let spring = Animation.spring(duration: 0.5, bounce: bounce)
        for (time, value) in zip([0.05, 0.1, 0.2, 0.3, 0.4, 0.5, 0.7], expected) { #expect(abs((spring.progress(time) ?? 1) - value) < 0.002, "at \(time)") }
    }
    @Test func delay() { #expect(Animation.linear(duration: 1).delay(0.5).progress(0.4) == 0 && Animation.linear(duration: 1).delay(0.5).progress(1) == 0.5) }

    private struct Sliding: View {
        let animation: Animation?
        @State private var x: CGFloat = 0
        var body: some View { Color.red.frame(width: 100, height: 100).offset(x: x).onTapGesture { withAnimation(animation) { x = x == 0 ? 100 : 0 } } }
    }
    private func x(_ bench: Bench) -> CGFloat { bench.shapes(.red)[0].minX }
    @Test func withoutAnimation() {
        let bench = Bench { Sliding(animation: nil) }
        bench.down(200, 400); bench.up(200, 400)
        #expect(x(bench) == 250 && !bench.goesOn)
    }
    @Test func movesThenRests() {
        let bench = Bench { Sliding(animation: .linear(duration: 1)) }
        bench.down(200, 400); bench.up(200, 400)
        #expect(x(bench) == 150 && bench.goesOn)
        bench.frame(after: 0.5)
        #expect(abs(x(bench) - 200) < 0.1)
        bench.frame(after: 0.6); bench.frame()
        #expect(x(bench) == 250 && !bench.goesOn)
    }
    @Test func aChangeOnTheWayStartsFromThere() {
        let bench = Bench { Sliding(animation: .linear(duration: 1)) }
        bench.down(200, 400); bench.up(200, 400); bench.frame(after: 0.5)
        let middle = x(bench)
        bench.down(200, 400); bench.up(200, 400)
        #expect(abs(x(bench) - middle) < 4)
        bench.frame(after: 0.5)
        #expect(abs(x(bench) - 175) < 4)
    }
    private struct Arriving: View { @State var isOn = false; var body: some View { VStack { Color.blue.frame(width: 50, height: 50).onTapGesture { withAnimation(.linear(duration: 1)) { isOn = true } }; if isOn { Color.red.frame(width: 50, height: 50).transition(.opacity) } } } }
    @Test func transitionWhenArriving() {
        let bench = Bench { Arriving() }
        bench.down(200, 400); bench.up(200, 400); bench.frame(after: 0.5)
        let red = bench.drawings.first { if case .fill(let color) = $0.kind { color == Color.red.argb } else { false } }
        #expect(abs((red?.opacity ?? 0) - 0.5) < 0.05)
    }
    private struct Growing: View, Animatable {
        var width: CGFloat
        var animatableData: CGFloat { get { width } set { width = newValue } }
        var body: some View { Color.red.frame(width: width, height: 100) }
    }
    private struct GrowingPage: View { @State var width: CGFloat = 100; var body: some View { Growing(width: width).animation(.linear(duration: 1), value: width).onTapGesture { width = 200 } } }
    @Test func animatableView() {
        let bench = Bench { GrowingPage() }
        bench.down(200, 400); bench.up(200, 400); bench.frame(after: 0.5)
        #expect(abs(bench.shapes(.red)[0].width - 150) < 0.5)
        bench.rest()
        #expect(bench.shapes(.red)[0].width == 200)
    }
}

@MainActor @Suite struct DrawingTests {
    @Test func nothingMovesNothingIsDrawn() {
        let bench = Bench { Text(verbatim: "still") }
        let (drawing, goesOn) = bench.host.frame(at: bench.time + 1)
        #expect(drawing == nil && !goesOn)
        // A new Android page has received nothing yet.
        bench.host.redraw()
        #expect(bench.host.frame(at: bench.time + 2).drawing != nil)
    }
    /// Every command and every kind of path: `Drawing.read` reports what Kotlin would not understand.
    @Test func everyCommandCanBeRead() {
        let box = Path(CGRect(x: 0, y: 0, width: 10, height: 10)), circle = Path(ellipseIn: CGRect(x: 5, y: 5, width: 10, height: 10)), r = Renderer()
        let free = Path { $0.move(to: .zero); $0.addLine(to: CGPoint(x: 9, y: 0)); $0.addQuadCurve(to: CGPoint(x: 9, y: 9), control: .zero); $0.addCurve(to: CGPoint(x: 0, y: 9), control1: .zero, control2: .zero); $0.closeSubpath() }
        let colors = Gradient(colors: [.red, .blue, .green])
        r.save(); r.matrix(CGAffineTransform(rotationAngle: 1)); r.translate(1, 2)
        for path in [box, circle, Path(roundedRect: CGRect(x: 0, y: 0, width: 10, height: 10), cornerRadius: 3), free, box.union(circle), box.subtracting(circle), box.union(free).subtracting(circle)] {
            r.clip(path); r.clip(path, isInverse: true)
            for paint in [Paint.color(.red), .linear(colors, .zero, CGPoint(x: 1, y: 1)), .radial(colors, .zero, 5)] {
                r.fill(path, paint, evenOdd: true, blur: 2)
                r.stroke(path, paint, StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .bevel, dash: [1, 2, 3], dashPhase: 1))
            }
        }
        r.layer(opacity: 0.5, multiplies: true); r.text(1, 2, 3, opacity: 1); r.restore(); r.restore()
        #expect(Drawing.read(r.words).count == 7 * 6 + 1)
    }
    /// A limit also counts the lines written as such, in a text that needs no cut.
    @Test func linesOfAText() {
        func height(_ limit: Int?, _ space: CGFloat? = nil) -> CGFloat? {
            var height: CGFloat?
            // In a stack, a text is also measured without a limit to its width.
            _ = Bench { HStack { Text(verbatim: "a\nb\nc").font(.system(size: 10)).lineLimit(limit).onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }; Color.red }.frame(height: space) }
            return height
        }
        #expect(height(nil) == 36 && height(3) == 36 && height(2) == 24 && height(1) == 12)
        // As many as the height allows, and always one.
        #expect(height(nil, 30) == 24 && height(1, 30) == 12 && height(nil, 5) == 12 && height(nil, 36) == 36)
    }
    @Test func opacityIsMultiplied() {
        let bench = Bench { Color.red.frame(width: 10, height: 10).opacity(0.5).padding().opacity(0.5) }
        #expect(bench.drawings.last?.opacity == 0.25)
    }
    @Test func canvas() {
        let bench = Bench { Canvas { pen, size in
            pen.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.blue))
            var turned = pen
            turned.translateBy(x: 50, y: 0); turned.scaleBy(x: 2, y: 2)
            turned.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.red))
            // The copy does not change the original.
            pen.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(.green))
        }.frame(width: 100, height: 100) }
        #expect(bench.shapes(.blue) == [CGRect(x: 150, y: 350, width: 100, height: 100)])
        #expect(bench.shapes(.red) == [CGRect(x: 200, y: 350, width: 20, height: 20)])
        #expect(bench.shapes(.green) == [CGRect(x: 150, y: 350, width: 10, height: 10)])
    }
    @Test func colorsFollowTheTheme() {
        #expect(!Bench { Color.primary }.shapes(.black).isEmpty)
        #expect(!Bench(isDark: true) { Color.primary }.shapes(.white).isEmpty)
        #expect(!Bench { Color.primary.environment(\.colorScheme, .dark) }.shapes(.white).filter { $0.width == 400 }.isEmpty)
        #expect(Color(red: 1, green: 0.5, blue: 0, opacity: 0.5).argb == Int32(bitPattern: 0x80FF8000))
        #expect(Color.red.mix(with: .blue, by: 0) == .red)
        let hue = Color(hue: 1.0 / 3, saturation: 1, brightness: 1)
        #expect(abs(hue.red) < 1e-9 && hue.green == 1 && abs(hue.blue) < 1e-9)
    }
    @Test func theSystemThemeChanges() {
        let bench = Bench { Color.primary }
        bench.host.follow(SystemLook(isDark: true, reducesMotion: false, textScale: 1)); bench.rest()
        #expect(bench.shapes(.white).count == 1)
    }
}

@MainActor @Suite struct TextLayoutTests {
    // Ten letters of size 20 are 100 points wide, and a line 24 high.
    private let ten = "abcd efghi"
    @Test func sizeAndWrapping() {
        let bench = Bench { VStack(spacing: 0) { Text(verbatim: ten); Text(verbatim: ten + "!").frame(width: 60) }.font(.system(size: 20)) }
        #expect(bench.place(ten)?.size == CGSize(width: 100, height: 24))
        #expect(bench.place(ten + "!")?.height == 48)
    }
    @Test func lineLimit() {
        let bench = Bench { Text(verbatim: ten + "?").font(.system(size: 20)).lineLimit(1).frame(width: 60) }
        #expect(bench.place(ten + "?")?.height == 24)
    }
    @Test func shrinksToFit() {
        let bench = Bench { Text(verbatim: "abcdefghij").font(.system(size: 20)).lineLimit(1).minimumScaleFactor(0.5).frame(width: 80) }
        let width = bench.place("abcdefghij")?.width ?? 0
        #expect(width <= 80.5 && width > 74)
    }
    @Test func baselines() {
        let bench = Bench { HStack(alignment: .firstTextBaseline, spacing: 0) { Text(verbatim: "big").font(.system(size: 40)); Text(verbatim: "small").font(.system(size: 10)) } }
        #expect(abs((bench.place("big")!.minY + 40) - (bench.place("small")!.minY + 10)) < 0.05)
    }
    @Test func systemTextSize() {
        let bench = Bench(textScale: 2) { VStack { Text(verbatim: "body"); Text(verbatim: "fixed").font(.system(size: 17)); Text(verbatim: "limited").dynamicTypeSize(...DynamicTypeSize.large) } }
        #expect(bench.place("body")?.height == 40.8 && bench.place("fixed")?.height == 20.4 && bench.place("limited")?.height == 20.4)
    }
    @Test func theNearestFontWins() {
        let bench = Bench { VStack { Text(verbatim: "outer"); Text(verbatim: "own").font(.system(size: 10)); Text(verbatim: "a").font(.system(size: 30)).bold() + Text(verbatim: "b") }.font(.system(size: 20)) }
        #expect(bench.place("outer")?.height == 24 && bench.place("own")?.height == 12)
        let runs = FakeAndroid.texts.values.first { $0.text == "ab" && $0.runs.count == 2 }?.runs
        #expect(runs?.map(\.size) == [30, 20] && runs?.map(\.weight) == [700, 400])
    }
}

@Suite(.serialized) struct SavedDefaultsTests {
    private let defaults: SavedDefaults
    init() { Folders.files = URL(filePath: FileManager.default.currentDirectoryPath); defaults = .standard }
    @Test func types() {
        defaults.set(true, forKey: "bool"); defaults.set(1, forKey: "int"); defaults.set(1.5, forKey: "double"); defaults.set("a", forKey: "text"); defaults.set(["a", "b"], forKey: "list")
        #expect(defaults.bool(forKey: "bool") && defaults.integer(forKey: "int") == 1 && defaults.double(forKey: "double") == 1.5 && defaults.string(forKey: "text") == "a" && defaults.stringArray(forKey: "list") == ["a", "b"])
        #expect(defaults.string(forKey: "int") == nil && !defaults.bool(forKey: "nothing") && defaults.integer(forKey: "nothing") == 0)
    }
    @Test func registeredValuesComeLast() {
        defaults.register(defaults: ["volume": 5])
        #expect(defaults.integer(forKey: "volume") == 5)
        defaults.set(8, forKey: "volume")
        #expect(defaults.integer(forKey: "volume") == 8)
        defaults.removeObject(forKey: "volume")
        #expect(defaults.integer(forKey: "volume") == 5)
    }
    /// The list that made Android's `UserDefaults` crash.
    @Test func writtenToTheFile() async throws {
        defaults.set([["name": "a", "on": true], ["name": "b", "count": 2]], forKey: "rows")
        try await Task.sleep(for: .milliseconds(300))
        let text = try String(contentsOf: Folders.files.appending(path: "settings.json"), encoding: .utf8)
        #expect(text.contains("\"rows\"") && text.contains("\"count\""))
    }
}
