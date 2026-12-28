import CoreGraphics
import Testing
@testable import SwiftUI

/// A view of Android as an app writes one, but for Java: what `AndroidViewRepresentable` adds is tested in the app.
private struct Native: SystemViewRepresentable {
    final class Coordinator { let number: Int; init(_ number: Int) { self.number = number } }
    @MainActor static var coordinators = 0
    var size: CGSize?
    var note = ""
    var log = Log()
    var interaction = AndroidViewInteraction.cooperative
    var chosen: CGSize?
    func makeCoordinator() -> Coordinator { Self.coordinators += 1; return Coordinator(Self.coordinators) }
    func makeView(context: ViewContext) -> FakeAndroid.View { log("made"); return FakeAndroid.View(size) }
    func updateView(_ view: FakeAndroid.View, context: ViewContext) { view.size = size; log("updated \(note)\(context.environment.colorScheme == .dark ? " dark" : "")") }
    static func dismantleView(_ view: FakeAndroid.View, coordinator: Coordinator) { gone(coordinator.number) }
    func sizeThatFits(_ proposal: ProposedViewSize, view: FakeAndroid.View, context: ViewContext) -> CGSize? { chosen }
    static func _add(_ view: FakeAndroid.View) -> Int32 { FakeAndroid.add(view) }
    @MainActor static var gone: (Int) -> Void = { _ in }
}
/// With nothing but what is required.
private struct Plain: SystemViewRepresentable {
    func makeView(context: ViewContext) -> FakeAndroid.View { FakeAndroid.View(CGSize(width: 40, height: 20)) }
    func updateView(_ view: FakeAndroid.View, context: ViewContext) {}
    static func _add(_ view: FakeAndroid.View) -> Int32 { FakeAndroid.add(view) }
}
private let small = CGSize(width: 100, height: 50)

@MainActor @Suite(.serialized) struct SystemViewTests {
    init() { FakeAndroid.touched = []; FakeAndroid.views = [:]; Native.gone = { _ in } }
    private func views(_ bench: Bench) -> [Drawing] { bench.drawings.filter { if case .view = $0.kind { true } else { false } } }

    @Test func onlyWhatIsRequired() {
        let bench = Bench { VStack { if true { Plain() } } }
        #expect(views(bench).map(\.bounds) == [CGRect(x: 180, y: 390, width: 40, height: 20)])
        bench.host.root.setChild(0, EmptyView())
        #expect(bench.host.systemViews.isEmpty)
    }

    // Size and place

    @Test func sizeOfItsContent() {
        let bench = Bench { VStack(spacing: 0) { Native(size: small); Color.red.frame(width: 10, height: 10) } }
        #expect(views(bench).map(\.bounds) == [CGRect(x: 150, y: 370, width: 100, height: 50)])
        #expect(bench.shapes(.red) == [CGRect(x: 195, y: 420, width: 10, height: 10)])
        #expect(FakeAndroid.placed.map(\.size) == [small] && FakeAndroid.placed.first?.matrix == CGAffineTransform(translationX: 150, y: 370))
    }
    @Test func takesWhatIsLeft() {
        let bench = Bench { VStack(spacing: 0) { Native(); Color.red.frame(height: 100) }.padding(10) }
        #expect(views(bench).map(\.bounds) == [CGRect(x: 10, y: 10, width: 380, height: 680)])
    }
    @Test func frameAndItsOwnChoice() {
        #expect(views(Bench { Native().frame(width: 30, height: 40) }).first?.bounds == CGRect(x: 185, y: 380, width: 30, height: 40))
        #expect(views(Bench { Native(size: small, chosen: CGSize(width: 20, height: 20)) }).first?.bounds == CGRect(x: 190, y: 390, width: 20, height: 20))
    }
    @Test func changesSizeByItself() {
        let log = Log(), bench = Bench { VStack(spacing: 0) { Native(size: small, log: log); Color.red.frame(width: 10, height: 10) } }
        let id = bench.host.systemViews.keys.first!
        FakeAndroid.views[id]!.size = CGSize(width: 100, height: 150)
        bench.host.viewResized(id); bench.rest()
        #expect(views(bench).first?.bounds.height == 150 && bench.shapes(.red).first?.minY == 470)
        // `updateView` would write the same text again, and Android would ask for a new layout, without end.
        #expect(log.words == ["made", "updated "])
        bench.host.viewResized(-1)
    }

    // The drawing around it

    @Test func orderAndClip() {
        let bench = Bench { ZStack { Color.red; Native(size: small).clipShape(Circle()).opacity(0.5); Color.blue.frame(width: 10, height: 10) } }
        let kinds = bench.drawings.dropFirst().map { drawing -> String in switch drawing.kind { case .view: "view"; case .fill(let c): c == Color.red.argb ? "red" : "blue"; default: "?" } }
        #expect(kinds == ["red", "view", "blue"])
        #expect(views(bench).first?.opacity == 0.5 && views(bench).first?.clip == CGRect(x: 175, y: 375, width: 50, height: 50))
    }
    @Test func turnedAndLarger() {
        let bench = Bench { Native(size: small).rotationEffect(.degrees(90)).scaleEffect(2) }
        let m = FakeAndroid.placed[0].matrix
        // Its corner went to the top on the right, twice as far from the middle.
        #expect(abs(m.tx - 250) < 0.01 && abs(m.ty - 300) < 0.01 && abs(m.a) < 0.01 && abs(m.b - 2) < 0.01 && abs(m.c + 2) < 0.01)
        #expect(FakeAndroid.placed[0].size == small && views(bench).count == 1)
    }
    @Test func hiddenOnesAreNotPlaced() {
        let bench = Bench { VStack { Native(size: small).hidden(); Native(size: small).opacity(0) } }
        #expect(views(bench).isEmpty && FakeAndroid.placed.isEmpty && bench.host.systemViews.count == 2)
    }
    @Test func followsThePage() {
        let bench = Bench { ScrollView { Native(size: small); Color.red.frame(height: 2_000) } }
        let count = FakeAndroid.placings
        bench.host.redraw(); bench.rest()
        #expect(FakeAndroid.placings == count + 1, "a new page is told again")
        bench.host.repaint(); bench.rest()
        #expect(FakeAndroid.placings == count + 1, "nothing moved")
        bench.drag(from: CGPoint(x: 200, y: 700), to: CGPoint(x: 200, y: 600), lifts: false)
        #expect(FakeAndroid.placed.first?.matrix.ty == views(bench).first?.bounds.minY && FakeAndroid.placed.first!.matrix.ty < -50)
    }

    // Its life

    @Observable final class Model { var note = "a"; var shows = true }
    private struct Page: View {
        let model: Model, log: Log
        var body: some View { if model.shows { Reading(model: model, log: log) } }
    }
    /// The value is only read in `updateView`.
    private struct Reading: SystemViewRepresentable {
        let model: Model, log: Log
        @State private var count = 7
        func makeView(context: ViewContext) -> FakeAndroid.View { log("made"); return FakeAndroid.View(small) }
        func updateView(_ view: FakeAndroid.View, context: ViewContext) { log("\(model.note) \(count)") }
        static func _add(_ view: FakeAndroid.View) -> Int32 { FakeAndroid.add(view) }
    }
    @Test func updatedWhenWhatItReadsChanges() async {
        let model = Model(), log = Log(), bench = Bench { Page(model: model, log: log) }
        #expect(log.words == ["made", "a 7"])
        model.note = "b"; await bench.settle()
        #expect(log.words == ["made", "a 7", "b 7"])
        bench.setDevice(.dark)
        #expect(log.words.first == "made" && log.words.filter { $0 == "made" }.count == 1)
        model.shows = false; await bench.settle()
        #expect(bench.host.systemViews.isEmpty && views(bench).isEmpty && FakeAndroid.placed.isEmpty)
    }
    @Test func environment() {
        let log = Log(), bench = Bench { Native(size: small, log: log) }
        bench.setDevice(.dark)
        #expect(log.words == ["made", "updated ", "updated  dark"])
    }
    @Test func madeAgainInANewPage() {
        var gone: [Int] = []
        Native.gone = { gone.append($0) }
        let log = Log(), bench = Bench { Native(size: small, note: "x", log: log) }, first = Native.coordinators, old = bench.host.systemViews.keys.first!
        bench.host.remakeViews(); bench.rest()
        #expect(log.words == ["made", "updated x", "made", "updated x"])
        #expect(gone == [first] && Native.coordinators == first + 1)
        #expect(FakeAndroid.views[old] == nil && bench.host.systemViews.count == 1 && bench.host.systemViews[old] == nil)
        #expect(FakeAndroid.placed.map(\.id) == Array(bench.host.systemViews.keys))
    }
    @Test func theAppGoesOnWithoutAPage() async {
        let content = Content(), log = Log(), bench = Bench { Rows(content: content, log: log) }
        bench.host.releaseViews(); bench.rest()
        #expect(bench.host.systemViews.isEmpty && FakeAndroid.views.isEmpty)
        // What changes in the meantime makes nothing, and is there in the next page.
        content.rows = ["c", "d"]; await bench.settle()
        #expect(bench.host.systemViews.isEmpty && log.words.filter { $0 == "made" }.count == 3)
        bench.host.remakeViews(); bench.rest()
        #expect(shown(bench).count == 2 && log.words.suffix(4).sorted() == ["made", "made", "updated c", "updated d"])
        #expect(FakeAndroid.placed.count == 2 && bench.host.waitingViews.isEmpty)
    }

    // What changes around it, as around any view of SwiftUI

    @Observable final class Content {
        var rows = ["a", "b", "c"]
        var isOther = false
        var identity = 1
        var width: CGFloat = 100
        var value = 0
    }
    /// The numbers of the views, from the top to the bottom.
    private func shown(_ bench: Bench) -> [Int32] { views(bench).sorted { $0.bounds.minY < $1.bounds.minY }.compactMap { if case .view(let id) = $0.kind { id } else { nil } } }
    private struct Rows: View {
        let content: Content, log: Log
        var body: some View { VStack(spacing: 0) { ForEach(content.rows, id: \.self) { Native(size: small, note: $0, log: log) } } }
    }
    @Test func rowsThatComeGoAndMove() async {
        var gone: [Int] = []
        Native.gone = { gone.append($0) }
        let content = Content(), log = Log(), bench = Bench { Rows(content: content, log: log) }, first = shown(bench), last = Native.coordinators
        #expect(first.count == 3 && Set(first).count == 3)
        // Those that move are the same views: what the user did in them stays.
        content.rows = ["c", "a", "b"]; await bench.settle()
        #expect(shown(bench) == [first[2], first[0], first[1]] && gone.isEmpty)
        content.rows = ["c", "new", "b"]; await bench.settle()
        let now = shown(bench)
        #expect(now.count == 3 && now[0] == first[2] && now[2] == first[1] && !first.contains(now[1]))
        #expect(gone == [last - 2] && FakeAndroid.views[first[0]] == nil)
        #expect(log.words.filter { $0 == "made" }.count == 4 && Native.coordinators == last + 1)
        content.rows = []; await bench.settle()
        #expect(bench.host.systemViews.isEmpty && FakeAndroid.placed.isEmpty && gone.count == 4)
    }
    private struct LongList: View {
        let content: Content, log: Log
        var body: some View { ScrollView { LazyVStack(spacing: 0) { ForEach(content.rows, id: \.self) { Native(size: small, note: $0, log: log) } } } }
    }
    @Test func rowsOfALongList() async {
        let content = Content(), log = Log()
        content.rows = (0..<40).map { "\($0)" }
        let bench = Bench { LongList(content: content, log: log) }, all = shown(bench)
        bench.drag(from: CGPoint(x: 200, y: 700), to: CGPoint(x: 200, y: 100)); bench.rest()
        #expect(shown(bench) == all && all.count == 40 && FakeAndroid.placed.first!.matrix.ty < -500, "scrolling makes no view again")
        content.rows.removeLast(39); await bench.settle(); bench.rest()
        #expect(bench.host.systemViews.count == 1 && shown(bench) == [all[0]] && FakeAndroid.placed.first?.matrix.ty == 0)
    }
    private struct Choice: View {
        let content: Content, log: Log
        var body: some View { if content.isOther { Native(size: small, note: "else", log: log) } else { Native(size: small, note: "if", log: log) } }
    }
    @Test func eachBranchHasItsOwn() async {
        let content = Content(), log = Log(), bench = Bench { Choice(content: content, log: log) }, first = shown(bench)
        content.isOther = true; await bench.settle()
        #expect(log.words == ["made", "updated if", "made", "updated else"] && shown(bench).count == 1 && shown(bench) != first)
    }
    private struct Named: View {
        let content: Content, log: Log
        var body: some View { Native(size: CGSize(width: content.width, height: 50), note: "\(content.value)", log: log).id(content.identity) }
    }
    @Test func anotherIdentityIsAnotherView() async {
        let content = Content(), log = Log(), bench = Bench { Named(content: content, log: log) }, first = shown(bench)
        content.value = 1; await bench.settle()
        #expect(shown(bench) == first && log.words == ["made", "updated 0", "updated 1"])
        content.identity = 2; await bench.settle()
        #expect(shown(bench).count == 1 && shown(bench) != first && log.words.suffix(2) == ["made", "updated 1"])
    }
    /// What the new value changes in its size moves what is around, in the same frame.
    @Test func newValueNewSize() async {
        let content = Content(), log = Log(), bench = Bench { HStack(spacing: 0) { Named(content: content, log: log); Color.red.frame(width: 10, height: 10) } }
        #expect(bench.shapes(.red).first?.minX == 245)
        content.width = 200; await bench.settle()
        #expect(views(bench).first?.bounds.width == 200 && bench.shapes(.red).first?.minX == 295)
    }
    /// The page gives a value, the view gives it back.
    private struct Counter: SystemViewRepresentable {
        @Binding var value: Int
        let log: Log, tapped: Tapped
        final class Tapped { var action: () -> Void = {} }
        func makeView(context: ViewContext) -> FakeAndroid.View { FakeAndroid.View(small) }
        func updateView(_ view: FakeAndroid.View, context: ViewContext) { log("\(value)"); tapped.action = { value += 1 } }
        static func _add(_ view: FakeAndroid.View) -> Int32 { FakeAndroid.add(view) }
    }
    private struct Holder: View {
        let log: Log, tapped: Counter.Tapped
        @State private var value = 5
        var body: some View { VStack(spacing: 0) { Counter(value: $value, log: log, tapped: tapped); Color.red.frame(width: CGFloat(value), height: 10) } }
    }
    @Test func bindingBothWays() {
        let log = Log(), tapped = Counter.Tapped(), bench = Bench { Holder(log: log, tapped: tapped) }
        tapped.action(); bench.rest(); tapped.action(); bench.rest()
        #expect(log.words == ["5", "6", "7"] && bench.shapes(.red).first?.width == 7)
    }
    private struct Arriving: View {
        @State private var isThere = false
        var body: some View { VStack(spacing: 0) { Color.red.frame(width: 50, height: 50).onTapGesture { withAnimation(.linear(duration: 1)) { isThere = true } }; if isThere { Native(size: small).transition(.opacity) } } }
    }
    @Test func arrivesLittleByLittle() {
        let bench = Bench { Arriving() }
        bench.down(200, 400); bench.up(200, 400); bench.frame(after: 0.5)
        #expect(abs((views(bench).first?.opacity ?? 0) - 0.5) < 0.1)
        bench.rest()
        #expect(views(bench).first?.opacity == 1)
    }

    // Fingers

    private func page(_ native: Native) -> Bench { Bench { ScrollView { native; Color.red.frame(height: 2_000) } } }
    @Test func keepsATap() {
        let bench = page(Native(size: small))
        bench.tap(200, 25)
        #expect(FakeAndroid.touched == ["give 0"])
    }
    @Test func givesThemBackToThePage() {
        let bench = page(Native(size: CGSize(width: 100, height: 300)))
        bench.drag(from: CGPoint(x: 200, y: 250), to: CGPoint(x: 200, y: 150), lifts: false)
        #expect(FakeAndroid.touched == ["give 0", "take"] && FakeAndroid.placed.first!.matrix.ty < -50)
    }
    /// The page only goes up and down.
    @Test func keepsWhatGoesAcross() {
        let bench = page(Native(size: CGSize(width: 300, height: 300)))
        bench.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 250, y: 100))
        #expect(FakeAndroid.touched == ["give 0"])
    }
    @Test func keepsThemAll() {
        let bench = page(Native(size: CGSize(width: 100, height: 300), interaction: .nonCooperative))
        bench.drag(from: CGPoint(x: 200, y: 250), to: CGPoint(x: 200, y: 150))
        #expect(FakeAndroid.touched == ["give 0"] && FakeAndroid.placed.first?.matrix.ty == 0)
    }
    @Test func asksToKeepThem() {
        let bench = page(Native(size: CGSize(width: 100, height: 300)))
        bench.down(200, 250); bench.host.fingers.keep(true)
        bench.move(200, 150); bench.up(200, 150)
        #expect(FakeAndroid.touched == ["give 0"] && FakeAndroid.placed.first?.matrix.ty == 0)
        // Only until the next finger.
        bench.drag(from: CGPoint(x: 200, y: 250), to: CGPoint(x: 200, y: 150))
        #expect(FakeAndroid.touched == ["give 0", "give 0", "take"])
    }
    @Test func takenBackWithTwoFingers() {
        let bench = page(Native(size: CGSize(width: 100, height: 300)))
        bench.down(180, 250); bench.down(220, 250, id: 1)
        bench.move(180, 200)
        #expect(FakeAndroid.touched == ["give 0", "give 1", "take"])
        bench.move(220, 200, id: 1); bench.host.fingers.cancel()
        #expect(FakeAndroid.touched == ["give 0", "give 1", "take"])
    }
    @Test func takenBackByTheSystem() {
        let bench = page(Native(size: small))
        bench.down(200, 25); bench.host.fingers.cancel()
        #expect(FakeAndroid.touched == ["give 0", "take"])
    }
    @Test func refused() {
        let log = Log(), bench = Bench { Button { log("tap") } label: { Native(size: small) }.buttonStyle(.plain) }
        bench.tap(200, 400)
        #expect(log.words.isEmpty && FakeAndroid.touched == ["give 0"], "the view answers before the button around it")
        FakeAndroid.views[bench.host.systemViews.keys.first!]!.takesFingers = false
        bench.tap(200, 400)
        #expect(log.words == ["tap"])
    }
    @Test func disabledOrCovered() {
        for bench in [Bench { Native(size: small).disabled(true) }, Bench { Native(size: small).allowsHitTesting(false) }, Bench { Native(size: small).overlay { Color.red } }] { bench.tap(200, 400) }
        #expect(FakeAndroid.touched.isEmpty)
    }
}
