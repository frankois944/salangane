import CoreGraphics
import Testing
@testable import SwiftUI

private struct Pages: View {
    let log: Log
    @State private var path: [Int] = []
    var body: some View {
        NavigationStack(path: $path) {
            VStack {
                Text(verbatim: "root")
                NavigationLink(value: 1) { Text(verbatim: "open 1") }
                Button { path = [1, 2, 3] } label: { Text(verbatim: "deep") }
            }
            .navigationTitle(Text(verbatim: "Home"))
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { log("add") } label: { Text(verbatim: "Add") } } }
            .navigationDestination(for: Int.self) { Page2(log: log, number: $0, path: $path) }
            .onAppear { log("+root") }.onDisappear { log("-root") }
        }
        .onChange(of: path) { log("\(path)") }
    }
}
private struct Page2: View {
    let log: Log, number: Int
    @Binding var path: [Int]
    @State private var count = 0
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        VStack {
            Text(verbatim: "page \(number)")
            Button { count += 1 } label: { Text(verbatim: "count \(count)") }
            Button { path.append(number + 1) } label: { Text(verbatim: "next") }
            Button { dismiss() } label: { Text(verbatim: "leave") }
        }
        .navigationTitle(Text(verbatim: "Title \(number)"))
        .onAppear { log("+\(number)") }.onDisappear { log("-\(number)") }
    }
}

@MainActor @Suite struct NavigationTests {
    @Test func openAndGoBack() {
        let log = Log(), bench = Bench { Pages(log: log) }
        #expect(bench.shows("root") && bench.shows("Home") && bench.shows("Add"))
        #expect(!bench.host.goBack())
        bench.tap("open 1")
        #expect(bench.shows("page 1") && bench.shows("Title 1") && !bench.shows("root") && !bench.shows("Home") && !bench.shows("Add"))
        #expect(bench.host.goBack())
        bench.rest()
        #expect(bench.shows("root") && !bench.shows("page 1"))
        #expect(log.words.filter { $0.hasPrefix("[") } == ["[1]", "[]"])
        #expect(log.words.filter { !$0.hasPrefix("[") }.sorted() == ["+1", "+root", "+root", "-1", "-root"])
    }
    @Test func backButton() {
        let bench = Bench { Pages(log: Log()) }
        bench.tap("open 1")
        // On the left of the bar, 44 points wide.
        bench.tap(18 + 22, 32)
        #expect(bench.shows("root"))
    }
    @Test func pathWrittenByTheCode() {
        let bench = Bench { Pages(log: Log()) }
        bench.tap("deep")
        #expect(bench.shows("page 3"))
        bench.tap("leave")
        #expect(bench.shows("page 2"))
    }
    @Test func aCoveredPageKeepsItsState() {
        let bench = Bench { Pages(log: Log()) }
        bench.tap("open 1"); bench.tap("count 0"); bench.tap("count 1"); bench.tap("next")
        #expect(bench.shows("page 2") && bench.shows("count 0"))
        _ = bench.host.goBack(); bench.rest()
        #expect(bench.shows("page 1") && bench.shows("count 2"))
        // Closed, it starts again.
        _ = bench.host.goBack(); bench.rest()
        bench.tap("open 1")
        #expect(bench.shows("count 0"))
    }
    @Test func toolbar() {
        let log = Log(), bench = Bench { Pages(log: log) }
        bench.tap("Add")
        #expect(log.words.contains("add"))
        let title = bench.place("Home")!, add = bench.place("Add")!
        #expect(abs(title.midX - 200) < 1 && title.midY == 22)
        #expect(add.maxX == 380 && add.midY == 22)
    }
    @Test func linkInAList() {
        let bench = Bench { NavigationStack { List { NavigationLink(value: 7) { Text(verbatim: "row") } }.navigationDestination(for: Int.self) { Text(verbatim: "page \($0)") } } }
        // Anywhere on the row.
        bench.tap(300, bench.place("row")!.midY)
        #expect(bench.shows("page 7"))
    }
    @Test func theContentIsUnderTheBar() {
        let bench = Bench(safeArea: EdgeInsets(top: 30)) { NavigationStack { Color.red.navigationTitle(Text(verbatim: "Title")) } }
        #expect(bench.shapes(.red).first?.minY == 84)
        let hidden = Bench { NavigationStack { Color.red.navigationTitle(Text(verbatim: "Title")).toolbarVisibility(.hidden, for: .navigationBar) } }
        #expect(hidden.shapes(.red).first?.minY == 0 && !hidden.shows("Title"))
    }
}

private struct Opening<Content: View>: View {
    @State private var isOpen = false
    let content: (AnyView, Binding<Bool>) -> Content
    var body: some View { content(AnyView(VStack { Text(verbatim: "open \(isOpen)"); Button { isOpen = true } label: { Text(verbatim: "Go") } }), $isOpen) }
}
private struct Inside: View {
    @Environment(\.dismiss) private var dismiss
    @State private var count = 0
    var body: some View { VStack { Button { count += 1 } label: { Text(verbatim: "count \(count)") }; Button { dismiss() } label: { Text(verbatim: "Close") } } }
}
private struct Thing: Identifiable { let id: Int }
private struct Items: View {
    @State private var item: Thing?
    var body: some View { VStack { Button { item = Thing(id: 1) } label: { Text(verbatim: "Go") } }.sheet(item: $item) { thing in VStack { Text(verbatim: "item \(thing.id)"); Inside(); Button { item = Thing(id: thing.id + 1) } label: { Text(verbatim: "Other") } } } }
}

@MainActor @Suite struct WindowTests {
    @Test func sheetOpensAndCloses() {
        let log = Log(), bench = Bench { Opening { page, isOpen in page.sheet(isPresented: isOpen, onDismiss: { log("dismissed") }) { Inside().onAppear { log("+") }.onDisappear { log("-") } } } }
        #expect(!bench.shows("Close"))
        bench.tap("Go")
        #expect(bench.shows("Close") && bench.shows("open true") && log.words == ["+"])
        // Its content lives: a tap changes it.
        bench.tap("count 0")
        #expect(bench.shows("count 1"))
        bench.tap("Close")
        #expect(!bench.shows("Close") && bench.shows("open false") && log.words.sorted() == ["+", "-", "dismissed"])
        bench.tap("Go")
        #expect(bench.shows("count 0"))
    }
    @Test func thePageBelowIsOutOfReach() {
        let log = Log(), bench = Bench { Opening { page, isOpen in VStack { page; Button { log("below") } label: { Color.red.frame(width: 100, height: 100) } }.fullScreenCover(isPresented: isOpen) { Text(verbatim: "cover") } } }
        let place = bench.shapes(.red)[0]
        bench.tap("Go")
        bench.tap(place.midX, place.midY)
        #expect(log.words == [] && bench.shows("cover"))
    }
    @Test func waysToCloseASheet() {
        func sheet(_ isLocked: Bool) -> Bench { let bench = Bench(safeArea: EdgeInsets(top: 30)) { Opening { page, isOpen in page.sheet(isPresented: isOpen) { Inside().interactiveDismissDisabled(isLocked) } } }; bench.tap("Go"); return bench }
        let outside = sheet(false)
        outside.tap(200, 2)
        #expect(!outside.shows("Close"))
        let locked = sheet(true)
        locked.tap(200, 2)
        #expect(locked.shows("Close"))
        let back = sheet(false)
        #expect(back.host.goBack())
        back.rest()
        #expect(!back.shows("Close"))
    }
    @Test func sheetForAnItem() {
        let bench = Bench { Items() }
        bench.tap("Go"); bench.tap("count 0")
        #expect(bench.shows("item 1") && bench.shows("count 1"))
        // Another item is another sheet.
        bench.tap("Other")
        #expect(bench.shows("item 2") && bench.shows("count 0") && !bench.shows("item 1"))
        bench.tap("Close")
        #expect(bench.texts == ["Go"])
    }
    @Test func alert() {
        let log = Log()
        let bench = Bench { Opening { page, isOpen in page.alert("Sure?", isPresented: isOpen) { Button("Yes") { log("yes") }; Button("No", role: .cancel) {} } message: { Text(verbatim: "No way back") } } }
        bench.tap("Go")
        #expect(bench.shows("Sure?") && bench.shows("No way back"))
        // Neither a tap outside nor the back button answers.
        bench.tap(5, 5)
        #expect(bench.host.goBack())
        bench.rest()
        #expect(bench.shows("Sure?"))
        bench.tap("Yes")
        #expect(log.words == ["yes"] && !bench.shows("Sure?") && bench.shows("open false"))
    }
    @Test func popoverIsNextToItsSource() {
        let bench = Bench { VStack { Opening { page, isOpen in page.popover(isPresented: isOpen) { Color.red.frame(width: 120, height: 80) } }; Spacer() } }
        let source = bench.place("Go")!
        bench.tap("Go")
        let place = bench.shapes(.red)[0]
        #expect(place.size == CGSize(width: 120, height: 80) && place.minY > source.maxY && abs(place.midX - 200) < 1)
        bench.tap(5, 700)
        #expect(bench.shapes(.red).isEmpty)
    }
    @Test func sheetSizes() {
        func frame(_ size: CGSize, _ safeArea: EdgeInsets = EdgeInsets()) -> CGRect { let bench = Bench(size, safeArea: safeArea) { Opening { page, isOpen in page.sheet(isPresented: isOpen) { Color.red.ignoresSafeArea() } } }; bench.tap("Go"); return bench.host.layers[0].frame }
        // A phone: from the bottom, over the whole width. A tablet: in the middle.
        #expect(frame(CGSize(width: 400, height: 800), EdgeInsets(top: 30)) == CGRect(x: 0, y: 30, width: 400, height: 770))
        #expect(frame(CGSize(width: 1000, height: 1200)) == CGRect(x: 148, y: 170, width: 704, height: 860))
    }
    @Test func environmentIsNotInherited() {
        let bench = Bench { Opening { page, isOpen in page.sheet(isPresented: isOpen) { Button { } label: { Text(verbatim: "inside") } }.font(.system(size: 40)) } }
        bench.tap("Go")
        #expect(bench.place("open true")!.height == 48 && bench.place("inside")!.height == 20.4)
    }
}

@MainActor @Suite struct ListTests {
    @Test func rowsShareACard() {
        let bench = Bench { List { ForEach(0..<3) { Text(verbatim: "row \($0)") } } }
        // 16 points around the card, 35 above, 20 inside, rows of 52.
        for index in 0..<3 { #expect(bench.place("row \(index)")?.minX == 36 && abs(bench.place("row \(index)")!.midY - 61 - 52 * CGFloat(index)) < 0.01) }
        #expect(bench.shapes(.white).contains(CGRect(x: 16, y: 35, width: 368, height: 156)))
        // A line under each row but the last, inside the height of the row.
        #expect(bench.shapes(.rowDivider) == [CGRect(x: 36, y: 86, width: 328, height: 1), CGRect(x: 36, y: 138, width: 328, height: 1)])
    }
    /// A font chosen around the list wins over the ones of its titles.
    @Test func fontOfTheTitles() {
        func titles() -> some View { Form { Section { Text(verbatim: "row") } header: { Text(verbatim: "Head") } footer: { Text(verbatim: "Foot") } } }
        let usual = Bench { titles() }
        #expect(usual.place("Head")!.height > usual.place("Foot")!.height)
        let large = Bench { titles().font(.system(size: 40)) }
        #expect(large.place("Head")!.height == 48 && large.place("Foot")!.height == 48)
    }
    @Test func linesUnderSegments() {
        // A single block: the line under it does not start with its first word.
        let bench = Bench { List { Picker("Choice", selection: .constant(1)) { Text(verbatim: "One").tag(1); Text(verbatim: "Two").tag(2) }.pickerStyle(.segmented); Text(verbatim: "last") } }
        #expect(bench.shapes(.rowDivider).map(\.minX) == [36])
    }
    @Test func linesStartWithTheText() {
        let bench = Bench { List { Label { Text(verbatim: "star") } icon: { Image(systemName: "star.fill") }; Color.red.frame(height: 10); Text(verbatim: "last") } }
        #expect(bench.place("star")?.minX == 76 && bench.shapes(.rowDivider).map(\.minX) == [76, 36])
        // The icon is larger, in the color of the app, and does not make the row higher.
        #expect(bench.shapes(.accentColor).count == 1 && bench.shapes(.card).contains(CGRect(x: 16, y: 35, width: 368, height: 156)))
        #expect(abs(bench.shapes(.accentColor)[0].midX - 48) < 0.3)
    }
    @Test func tallRowsGrow() {
        let bench = Bench { List { Color.red.frame(height: 100); Text(verbatim: "after") } }
        #expect(bench.shapes(.red) == [CGRect(x: 36, y: 50, width: 328, height: 100)])
        #expect(bench.place("after")?.midY == 191)
    }
    @Test func sections() {
        let bench = Bench { List {
            Section { Text(verbatim: "a") } header: { Text(verbatim: "Head") } footer: { Text(verbatim: "Foot") }
            Section { Text(verbatim: "b") }
        } }
        let order = ["Head", "a", "Foot", "b"].map { bench.place($0)!.midY }
        #expect(order == order.sorted())
        // Each has its own card.
        #expect(bench.shapes(.white).filter { $0.height == 52 }.count == 2)
    }
    @Test func wholeRowIsAButton() {
        let log = Log(), bench = Bench { List { ForEach(0..<3) { index in Button { log("\(index)") } label: { Text(verbatim: "row \(index)") } } } }
        for index in 0..<3 { bench.tap(350, 61 + 52 * CGFloat(index)) }
        #expect(log.words == ["0", "1", "2"])
    }
    private struct Changing: View { @State var rows = [1, 2, 3]; var body: some View { List(rows, id: \.self) { row in Button { rows.removeAll { $0 == row } } label: { Text(verbatim: "row \(row)") } } } }
    @Test func removingARow() {
        let bench = Bench { Changing() }
        bench.tap("row 2")
        #expect(bench.texts == ["row 1", "row 3"])
        #expect(bench.place("row 3")?.midY == 113)
    }
    @Test func longListReachesItsEnd() {
        let bench = Bench { List(0..<200, id: \.self) { Text(verbatim: "row \($0)") } }
        for _ in 0..<40 { bench.drag(from: CGPoint(x: 200, y: 700), to: CGPoint(x: 200, y: 100)) }
        for _ in 0..<600 where bench.goesOn { bench.frame() }
        #expect(bench.place("row 199")?.midY == 754)
    }
}
