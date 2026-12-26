import CoreGraphics
import Testing
@testable import SwiftUI

/// What the theme changes in the drawings. What an app sees is in `Common/ThemeTests.swift`.
@MainActor @Suite struct ThemeDrawingTests {
    // MARK: The device

    @Test func everythingIsDrawnAgain() {
        let bench = Bench { VStack(spacing: 0) { Color.red; Color.primary; Text(verbatim: "ink") } }
        // The first drawing is the background of the page.
        #expect(bench.shapes(.white).first == CGRect(x: 0, y: 0, width: 400, height: 800) && bench.shapes(.red).count == 1)
        bench.setDevice(.dark)
        #expect(bench.shapes(.black) == [CGRect(x: 0, y: 0, width: 400, height: 800)] && bench.shapes(.white).count == 1)
        #expect(bench.shapes(.red).isEmpty && bench.shapes(.red, in: .dark).count == 1)
        #expect(ink(of: "ink", bench) == Color.white.argb)
        bench.setDevice(.light)
        #expect(bench.shapes(.red).count == 1 && ink(of: "ink", bench) == Color.black.argb)
    }
    private func ink(of text: String, _ bench: Bench) -> Int32? {
        for drawing in bench.drawings { if case .text(let id, _, _) = drawing.kind, FakeAndroid.texts[id]?.text == text { return FakeAndroid.texts[id]?.runs[0].color } }
        return nil
    }
    /// The state of the page stays, and so does what is open.
    @Test func nothingElseChanges() {
        struct Page: View {
            @State private var count = 0
            @State private var isOpen = false
            var body: some View {
                VStack { Button { count += 1; isOpen = true } label: { Text(verbatim: "count \(count)") }; ForEach(0..<2) { Text(verbatim: "row \($0)") } }
                    .sheet(isPresented: $isOpen) { Text(verbatim: "sheet") }
            }
        }
        let bench = Bench { Page() }
        bench.tap("count 0")
        #expect(bench.texts == ["count 1", "row 0", "row 1", "sheet"])
        bench.setDevice(.dark)
        #expect(bench.texts == ["count 1", "row 0", "row 1", "sheet"] && ink(of: "sheet", bench) == Color.white.argb)
    }
    @Test func aPartKeepsWhatItChose() {
        let bench = Bench { VStack { Text(verbatim: "page"); Text(verbatim: "part").environment(\.colorScheme, .light); Text(verbatim: "small").dynamicTypeSize(.large) } }
        bench.host.follow(SystemLook(isDark: true, reducesMotion: false, textScale: 2)); bench.rest()
        #expect(ink(of: "page", bench) == Color.white.argb && ink(of: "part", bench) == Color.black.argb)
        #expect(bench.place("page")!.height > bench.place("small")!.height * 1.9)
    }
    @Test func theFieldBeingTyped() {
        let bench = Bench { TextField(String("Name"), text: .constant("abc")).frame(width: 200) }
        bench.tap(200, 400)
        #expect(FakeAndroid.edited?.text == "abc" && FakeAndroid.ink == Color.black.argb)
        bench.setDevice(.dark)
        #expect(FakeAndroid.edited?.text == "abc" && FakeAndroid.ink == Color.white.argb)
        _ = bench.host.goBack()
    }

    // MARK: Forced

    @Observable @MainActor final class Choice { var scheme: ColorScheme?; init(_ scheme: ColorScheme?) { self.scheme = scheme } }
    private struct Forced: View { let choice: Choice; var body: some View { Text(verbatim: "ink").preferredColorScheme(choice.scheme) } }

    @Test func theBackgroundAndTheBarsFollow() async {
        // `FakeAndroid.bars` is shared by every test, and this one lets others run: only what the host last asked for.
        let choice = Choice(.dark), bench = Bench { Forced(choice: choice) }
        #expect(bench.shapes(.black).count == 1 && ink(of: "ink", bench) == Color.white.argb && bench.host.barsScheme == .dark)
        // The device changes, not the page; then it is free again.
        bench.setDevice(.dark); bench.setDevice(.light)
        #expect(bench.shapes(.black).count == 1 && bench.host.barsScheme == .dark)
        choice.scheme = nil; await bench.settle()
        #expect(bench.shapes(.white).count == 1 && ink(of: "ink", bench) == Color.black.argb && bench.host.barsScheme == nil)
        choice.scheme = .light; await bench.settle()
        #expect(bench.host.barsScheme == .light)
    }
    /// The first picture already has the right theme: no flash.
    @Test func fromTheFirstFrame() {
        FakeAndroid.install()
        let host = SwiftUI.Host(Color.primary.preferredColorScheme(.dark), size: CGSize(width: 10, height: 10), safeArea: EdgeInsets(), look: SystemLook(isDark: false, reducesMotion: false, textScale: 1)) { _ in }
        let first = Drawing.read(host.frame(at: 0).drawing ?? [])
        #expect(first.count == 2)
        if case .fill(let argb)? = first.first?.kind { #expect(argb == Color.black.argb) } else { Issue.record("no background") }
        withExtendedLifetime(host) {}
    }
    /// Android recreated the page: the new bars know nothing yet.
    @Test func aNewScreenIsTold() {
        let bench = Bench { Text(verbatim: "ink").preferredColorScheme(.dark) }
        FakeAndroid.bars = []
        bench.host.redraw()
        #expect(FakeAndroid.bars == [.dark])
    }
    @Test func onlyACoverChangesTheBars() {
        func bars(_ open: (AnyView) -> some View) -> [ColorScheme?] { FakeAndroid.bars = []; _ = Bench { open(AnyView(Color.red)) }; return FakeAndroid.bars }
        #expect(bars { $0.sheet(isPresented: .constant(true)) { Color.blue.preferredColorScheme(.dark) } } == [])
        #expect(bars { $0.fullScreenCover(isPresented: .constant(true)) { Color.blue.preferredColorScheme(.dark) } } == [.dark])
        #expect(bars { $0.fullScreenCover(isPresented: .constant(true)) { Color.blue }.preferredColorScheme(.dark) } == [.dark])
    }
    /// Read in a real app on an iPhone: the window of `Stage` cannot open a sheet there.
    @Test func whatOpensFollowsThePageUnlessItAsks() {
        func inks(_ page: ColorScheme?, _ inside: ColorScheme?, isCover: Bool) -> [Color] {
            let page = Text(verbatim: "page").preferredColorScheme(page), content = Text(verbatim: "inside").preferredColorScheme(inside)
            let bench = Bench { if isCover { page.fullScreenCover(isPresented: .constant(true)) { content } } else { page.sheet(isPresented: .constant(true)) { content } } }
            return ["page", "inside"].map { ink(of: $0, bench) == Color.white.argb ? .white : .black }
        }
        for isCover in [false, true] {
            #expect(inks(nil, nil, isCover: isCover) == [.black, .black])
            #expect(inks(.dark, nil, isCover: isCover) == [.white, .white])
            #expect(inks(nil, .dark, isCover: isCover) == [.black, .white])
            #expect(inks(.dark, .light, isCover: isCover) == [.white, .black])
        }
    }
    /// Its theme can change while it is open.
    @Test func aSheetChanges() async {
        let choice = Choice(nil), bench = Bench { Color.red.sheet(isPresented: .constant(true)) { Forced(choice: choice) } }
        #expect(ink(of: "ink", bench) == Color.black.argb)
        choice.scheme = .dark; await bench.settle()
        #expect(ink(of: "ink", bench) == Color.white.argb && bench.shapes(Color(red: 0.11, green: 0.11, blue: 0.13)).count == 1 && bench.shapes(.red).count == 1)
        choice.scheme = nil; await bench.settle()
        #expect(ink(of: "ink", bench) == Color.black.argb)
    }
    @Observable @MainActor final class Road { var path: [Int] = [] }
    /// A page of a `NavigationStack` no longer asks for anything once another one hides it.
    @Test func onlyVisiblePagesDecide() async {
        struct Pages: View {
            @Bindable var road: Road
            var body: some View { NavigationStack(path: $road.path) { Text(verbatim: "first").preferredColorScheme(.dark).navigationDestination(for: Int.self) { _ in Text(verbatim: "second") } } }
        }
        let road = Road(), bench = Bench { Pages(road: road) }
        #expect(ink(of: "first", bench) == Color.white.argb)
        road.path = [1]; await bench.settle()
        #expect(ink(of: "second", bench) == Color.black.argb)
        road.path = []; await bench.settle()
        #expect(ink(of: "first", bench) == Color.white.argb)
    }

    // MARK: Colors

    private func dark(_ change: (inout EnvironmentValues) -> Void = { _ in }) -> EnvironmentValues { var env = EnvironmentValues(); env.colorScheme = .dark; change(&env); return env }

    @Test func accentColor() {
        #expect(Color.accentColor.resolved(in: dark()) == Color.blue.resolved(in: dark()))
        #expect(Color.accentColor.opacity(0.5).resolved(in: dark { $0.tint = .red }) == Color.red.opacity(0.5).resolved(in: dark()))
        // A tint that is itself the accent color does not go round in circles.
        #expect(Color.accentColor.resolved(in: dark { $0.tint = .accentColor }) == Color.blue.resolved(in: dark()))
    }
    @Test func mixedColors() {
        #expect(Color.red.mix(with: .blue, by: 0).resolved(in: dark()) == Color.red.resolved(in: dark()))
        #expect(Color.primary.mix(with: .black, by: 0.5).resolved(in: dark()) == Color(white: 0.5))
        #expect(Color.black.mix(with: .white, by: 0.5).resolved(in: dark()) == Color(white: 0.5))
    }
    @Test func gradients() {
        func colors(_ paint: Paint) -> [Color] { switch paint { case .color(let color): [color]; case .linear(let g, _, _), .radial(let g, _, _): g.stops.map(\.color) } }
        let env = dark(), wanted = [Color.red.resolved(in: env), .white], rect = CGRect(x: 0, y: 0, width: 10, height: 10)
        #expect(colors(LinearGradient(colors: [.red, .primary], startPoint: .top, endPoint: .bottom)._paint(env, rect).paint) == wanted)
        #expect(colors(RadialGradient(colors: [.red, .primary], center: .center, startRadius: 0, endRadius: 5)._paint(env, rect).paint) == wanted)
        #expect(colors(HierarchicalShapeStyle.tertiary._paint(env, rect).paint) == [Color.white.opacity(0.3)])
    }
    /// The numbers sent to Kotlin, for a gradient drawn by hand.
    @Test func gradientsOfACanvas() {
        for shading in [GraphicsContext.Shading.linearGradient(Gradient(colors: [.red, .blue]), startPoint: .zero, endPoint: CGPoint(x: 9, y: 0)), .radialGradient(Gradient(colors: [.red, .blue]), center: .zero, startRadius: 0, endRadius: 9)] {
            let bench = Bench(isDark: true) { Canvas { pen, size in pen.fill(Path(CGRect(origin: .zero, size: size)), with: shading) } }
            #expect(bench.host.renderer.words.contains(Color.red.resolved(in: dark()).argb) && !bench.host.renderer.words.contains(Color.red.argb))
        }
    }
    @Test func numbersOfAColor() {
        #expect(Color(red: 1, green: 0.5, blue: 0, opacity: 0.25).resolve(in: dark()) == Color.Resolved(red: 1, green: 0.5, blue: 0, opacity: 0.25))
    }
}
