import CoreGraphics
import Testing
@testable import SwiftUI

/// What a page that scrolls draws up to the edges of the screen, under the clock, the bars and the line of the system.
@MainActor @Suite struct EdgeDrawingTests {
    private let safe = EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0)
    /// Rows of 100 points: 0 is red, the others blue.
    private struct Rows: View {
        var log = Log()
        var body: some View { VStack(spacing: 0) { ForEach(0..<30) { row in Button { log("\(row)") } label: { (row == 0 ? Color.red : .blue).frame(height: 100) }.buttonStyle(.plain) } } }
    }
    private func scroll(_ bench: Bench, by y: CGFloat = 200) { bench.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 600 - y)); bench.rest() }
    private func clip(_ bench: Bench) -> CGRect? { bench.drawings.first { if case .fill(let argb) = $0.kind { argb == Color.blue.argb } else { false } }?.clip }
    private let screen = CGRect(x: 0, y: 0, width: 400, height: 800)

    // MARK: How far it goes

    @Test func aPageGoesToTheEdges() {
        let log = Log(), bench = Bench(safeArea: safe) { ScrollView { Rows(log: log) } }
        #expect(clip(bench) == screen && bench.shapes(.red) == [CGRect(x: 0, y: 50, width: 400, height: 100)])
        // Under the line of the system too, a row can be touched.
        bench.tap(200, 790)
        #expect(log.words == ["7"])
    }
    @Test func onlyIfItTouchesThem() {
        #expect(clip(Bench(safeArea: safe) { ScrollView { Rows() }.padding(10) }) == CGRect(x: 10, y: 60, width: 380, height: 700))
        #expect(clip(Bench(safeArea: safe) { ScrollView { Rows() }.frame(height: 300) }) == CGRect(x: 0, y: 260, width: 400, height: 300))
        #expect(clip(Bench(safeArea: safe) { VStack(spacing: 0) { Color.green.frame(height: 60); ScrollView { Rows() } } }) == CGRect(x: 0, y: 110, width: 400, height: 690))
        // Below what is cut, nothing answers.
        let log = Log(), bench = Bench(safeArea: safe) { ScrollView { Rows(log: log) }.frame(height: 300) }
        bench.tap(200, 700)
        #expect(log.words == [])
    }
    /// A small page inside a large one has no edge of the screen above or below it, wherever it is.
    @Test func inAnotherPage() {
        let bench = Bench(safeArea: safe) { ScrollView { VStack(spacing: 0) { Color.green.frame(height: 420); ScrollView { Rows() }.frame(height: 300); Color.green.frame(height: 900) } } }
        #expect(clip(bench) == CGRect(x: 0, y: 470, width: 400, height: 300))
    }
    @Test func inASheet() {
        let bench = Bench(safeArea: safe) { Color.green.sheet(isPresented: .constant(true)) { ScrollView { Rows() } } }
        #expect(clip(bench) == CGRect(x: 0, y: 50, width: 400, height: 750) && bench.glasses.isEmpty)
        scroll(bench)
        #expect(bench.glasses.isEmpty)
    }
    @Test func underAnInset() {
        let log = Log()
        let bench = Bench(safeArea: safe) { ScrollView { Rows(log: log) }.safeAreaInset(edge: .bottom) { Button { log("bar") } label: { Color.yellow.frame(height: 60) }.buttonStyle(.plain) } }
        #expect(clip(bench) == screen && bench.shapes(.yellow) == [CGRect(x: 0, y: 710, width: 400, height: 60)])
        // The bar is above the rows, to look at and to touch.
        bench.tap(200, 740)
        #expect(log.words == ["bar"])
        #expect(Bench { Color.red.safeAreaInset(edge: .top) { EmptyView() } }.shapes(.red) == [screen])
        #expect(Bench { VStack { EmptyView().safeAreaInset(edge: .top) { Color.red } } }.shapes(.red).isEmpty)
    }

    // MARK: Behind the bar

    private func titled(_ isDark: Bool = false) -> Bench { Bench(safeArea: safe, isDark: isDark) { NavigationStack { ScrollView { Rows() }.navigationTitle(Text(verbatim: "Title")) } } }

    @Test(arguments: [false, true]) func theBarBlursWhatGoesUnderIt(isDark: Bool) {
        let bench = titled(isDark), bar = CGRect(x: 0, y: 0, width: 400, height: 104), line = (isDark ? Color.white : .black).opacity(0.1)
        // Nothing at rest.
        #expect(bench.glasses.isEmpty && bench.shapes(line).isEmpty && bench.place("Title")!.midY == 72)
        scroll(bench)
        #expect(bench.glasses.count == 1 && bench.glasses[0].place == bar && bench.glasses[0].kind == (isDark ? .dark : .light) && bench.glasses[0].page == (isDark ? Color.black : .white).argb)
        #expect(bench.shapes(line) == [CGRect(x: 0, y: 103.67, width: 400, height: 0.33)])
        // The page, blurred, then the line and the title.
        func rank(_ isIt: (Drawing) -> Bool) -> Int { bench.drawings.lastIndex(where: isIt) ?? -1 }
        let glass = rank { if case .glass = $0.kind { true } else { false } }, rows = rank { $0.bounds.height == 100 }, end = rank { $0.bounds.height == 0.33 }, title = rank { if case .text = $0.kind { true } else { false } }
        #expect(glass > 0 && glass < rows && rows < end && end < title)
        // Back to the top.
        bench.drag(from: CGPoint(x: 200, y: 300), to: CGPoint(x: 200, y: 700)); bench.rest()
        #expect(bench.glasses.isEmpty && bench.shapes(line).isEmpty)
    }
    /// The veil of the bar has the color behind the page, however it is written; not the one of what scrolls.
    @Test func colorOfTheVeil() {
        func veil<V: View>(@ViewBuilder _ page: () -> V) -> [Int32] { let bench = Bench(safeArea: safe) { NavigationStack { page().navigationTitle(Text(verbatim: "Title")) } }; scroll(bench); return bench.glasses.map(\.page) }
        let rows = ScrollView { Rows() }, yellow = [Color.yellow.argb]
        #expect(veil { rows.background(Color.yellow) } == yellow)
        #expect(veil { VStack { rows }.background(.yellow) } == yellow)
        #expect(veil { ZStack { Color.yellow.ignoresSafeArea(); rows } } == yellow)
        #expect(veil { List { ForEach(0..<40) { Text(verbatim: "row \($0)") } } } == [Color.listBackground.argb])
        // What does not fill the bar, or lets the page through, does not count.
        for other in [veil { ZStack { Color.yellow.frame(height: 200); rows } }, veil { rows.background(Color.yellow.opacity(0.5)) }, veil { ZStack { rows; Color.yellow.ignoresSafeArea().opacity(0.5).allowsHitTesting(false) } }] { #expect(other == [Color.white.argb]) }
    }
    /// On an iPhone, what is behind the bar cannot be touched, nor scrolled from there. Under the clock alone, it can.
    @Test func theBarStopsTheFingers() {
        let log = Log(), bench = Bench(safeArea: safe) { NavigationStack { ScrollView { Rows(log: log) }.navigationTitle(Text(verbatim: "Title")) } }
        scroll(bench)
        for y in [20, 72, 102] as [CGFloat] { bench.tap(60, y) }
        let rows = bench.shapes(.blue)
        bench.drag(from: CGPoint(x: 60, y: 72), to: CGPoint(x: 60, y: 272)); bench.rest()
        #expect(log.words == [] && bench.shapes(.blue) == rows)
        bench.tap(60, 110)
        #expect(log.words.count == 1)
        let bare = Log(), clock = Bench(safeArea: safe) { ScrollView { Rows(log: bare) } }
        scroll(clock)
        clock.tap(60, 40)
        #expect(bare.words.count == 1)
    }
    @Test func aFirstPointIsEnough() {
        let bench = titled()
        bench.down(200, 600); for y in [588, 587, 586] as [CGFloat] { bench.move(200, y) }
        #expect(bench.glasses.count == 1)
    }
    @Test func theBarOfASheet() {
        func open(_ color: Color?) -> Bench {
            Bench(safeArea: safe, isDark: true) { Color.green.sheet(isPresented: .constant(true)) { NavigationStack {
                let page = ScrollView { Rows() }.navigationTitle(Text(verbatim: "Title"))
                if let color { page.presentationBackground(color) } else { page }
            } } }
        }
        let bench = open(nil)
        // Its corners are round: there is more room above the title.
        #expect(bench.place("Title")!.midY == 88 && bench.shapes(Color.red, in: .dark) == [CGRect(x: 0, y: 120, width: 400, height: 100)])
        scroll(bench)
        #expect(bench.glasses.map(\.place) == [CGRect(x: 0, y: 50, width: 400, height: 70)] && bench.glasses[0].page == Color(red: 28 / 255, green: 28 / 255, blue: 30 / 255).argb)
        let colored = open(.purple)
        scroll(colored)
        var env = EnvironmentValues(); env.colorScheme = .dark
        #expect(colored.glasses.map(\.page) == [Color.purple.resolved(in: env).argb])
    }
    @Test func placesInTheBar() {
        struct Road: View { @State var path = [1]
            var body: some View { NavigationStack(path: $path) { Color.red.navigationDestination(for: Int.self) { _ in Color.blue.toolbar { ToolbarItem(placement: .topBarLeading) { Color.yellow.frame(width: 40, height: 20) } } } } } }
        let bench = Bench(safeArea: safe) { Road() }
        #expect(bench.drawings.contains { $0.bounds == CGRect(x: 16, y: 50, width: 44, height: 44) } && bench.shapes(.yellow) == [CGRect(x: 70, y: 62, width: 40, height: 20)])
    }

    // MARK: Under the clock

    @Test func theClockBlursWhatGoesUnderIt() {
        let bench = Bench(safeArea: safe) { ScrollView { Rows() } }
        #expect(bench.glasses.isEmpty)
        scroll(bench)
        #expect(bench.glasses.count == 1 && bench.glasses[0].place == CGRect(x: 0, y: 0, width: 400, height: 50) && bench.glasses[0].kind == .clock && bench.drawings.allSatisfy { $0.bounds.height != 0.33 })
        let cover = Bench(safeArea: safe) { Color.green.fullScreenCover(isPresented: .constant(true)) { ScrollView { Rows() } } }
        scroll(cover)
        #expect(cover.glasses.map(\.kind) == [.clock])
        // The bar is not there: the clock takes its place.
        let hidden = Bench(safeArea: safe) { NavigationStack { ScrollView { Rows() }.navigationTitle(Text(verbatim: "Title")).toolbarVisibility(.hidden, for: .navigationBar) } }
        scroll(hidden)
        #expect(hidden.glasses.map(\.kind) == [.clock])
        let under = Bench(safeArea: safe) { ScrollView { Rows() }.safeAreaInset(edge: .top) { Color.yellow.frame(height: 40) } }
        scroll(under)
        #expect(under.glasses.map(\.place) == [CGRect(x: 0, y: 0, width: 400, height: 50)])
    }
    @Test func nothingGoesUnderTheClock() {
        func glasses<V: View>(_ safe: EdgeInsets? = nil, across: Bool = false, @ViewBuilder _ view: () -> V) -> Int {
            let bench = Bench(safeArea: safe ?? self.safe, view)
            if across { bench.drag(from: CGPoint(x: 300, y: 100), to: CGPoint(x: 100, y: 100)); bench.rest() } else { scroll(bench) }
            return bench.glasses.count
        }
        #expect(glasses(EdgeInsets()) { ScrollView { Rows() } } == 0)
        #expect(glasses { ScrollView { Rows() }.padding(.top, 20) } == 0)
        #expect(glasses { ScrollView { Rows() }.ignoresSafeArea() } == 0)
        #expect(glasses(across: true) { ScrollView(.horizontal) { HStack(spacing: 0) { ForEach(0..<9) { _ in Color.blue.frame(width: 200) } } } } == 0)
        // Another page is above: what this one has scrolled no longer counts.
        #expect(glasses { NavigationStack(path: .constant([1])) { ScrollView { Rows() }.navigationDestination(for: Int.self) { _ in Color.blue.toolbarVisibility(.hidden, for: .navigationBar) } } } == 0)
    }
}
