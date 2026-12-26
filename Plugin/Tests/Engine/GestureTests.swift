import CoreGraphics
import Testing
@testable import SwiftUI

@MainActor @Suite struct GestureTests {
    private func pad(_ width: CGFloat = 100, _ height: CGFloat = 100) -> some View { Color.red.frame(width: width, height: height) }

    @Test func buttonActsWhenTheFingerLeaves() {
        let log = Log(), bench = Bench { Button { log("tap") } label: { pad() } }
        bench.down(200, 400)
        #expect(log.words == [])
        bench.up(200, 400)
        #expect(log.words == ["tap"])
        bench.tap(20, 20)
        #expect(log.words == ["tap"])
    }
    @Test func pressIsShownAndCancelledFarAway() {
        let log = Log(), bench = Bench { Button { log("tap") } label: { pad() }.buttonStyle(Pressed(log: log)) }
        log.words = []
        bench.down(200, 400)
        #expect(log.words == ["true"])
        // Still close enough, then too far.
        bench.move(265, 400)
        #expect(log.words == ["true"])
        bench.move(330, 400)
        #expect(log.words == ["true", "false"])
        bench.up(330, 400)
        #expect(!log.words.contains("tap"))
    }
    private struct Pressed: ButtonStyle {
        let log: Log
        func makeBody(configuration: Configuration) -> some View { log("\(configuration.isPressed)"); return configuration.label }
    }
    @Test func disabledDoesNothing() {
        let log = Log(), bench = Bench { VStack { Button { log("tap") } label: { pad() }.disabled(true) } }
        bench.tap(200, 400)
        #expect(log.words == [])
    }
    @Test func theTopmostReceivesTheFinger() {
        let log = Log(), bench = Bench { ZStack { pad().onTapGesture { log("under") }; pad(50, 50).onTapGesture { log("over") } } }
        bench.tap(200, 400); bench.tap(160, 360)
        #expect(log.words == ["over", "under"])
    }
    @Test func whatLetsTheFingerThrough() {
        let log = Log()
        let bench = Bench { ZStack {
            pad().onTapGesture { log("under") }
            pad().onTapGesture { log("off") }.allowsHitTesting(false)
            pad().onTapGesture { log("invisible") }.opacity(0)
            pad().onTapGesture { log("hidden") }.hidden()
            Color.clear.frame(width: 100, height: 100).onTapGesture { log("clear") }
        } }
        bench.tap(200, 400)
        #expect(log.words == ["under"])
    }
    @Test func contentShapeFillsTheHoles() {
        let log = Log()
        let bench = Bench { VStack(spacing: 0) {
            HStack { pad(20, 20); Spacer(); pad(20, 20) }.frame(width: 300).onTapGesture { log("holes") }
            HStack { pad(20, 20); Spacer(); pad(20, 20) }.frame(width: 300).contentShape(.rect).onTapGesture { log("full") }
        } }
        bench.tap(200, 390); bench.tap(200, 410)
        #expect(log.words == ["full"])
    }
    @Test func tapFollowsTheTransformations() {
        let log = Log()
        let bench = Bench { pad(20, 20).onTapGesture { log("tap") }.scaleEffect(5).offset(x: 100) }
        bench.tap(200, 400)
        #expect(log.words == [])
        bench.tap(340, 440)
        #expect(log.words == ["tap"])
    }
    @Test func placeOfTheTap() {
        var place = CGPoint.zero
        let bench = Bench { pad().gesture(SpatialTapGesture().onEnded { place = $0.location }) }
        bench.tap(160, 370)
        #expect(place == CGPoint(x: 10, y: 20))
    }
    @Test func dragStartsAfterItsDistance() {
        var seen: [CGFloat] = [], ended: CGSize?
        let bench = Bench { pad().gesture(DragGesture(minimumDistance: 20).onChanged { seen.append($0.translation.width) }.onEnded { ended = $0.translation }) }
        bench.down(200, 400); bench.move(215, 400)
        #expect(seen == [])
        bench.move(225, 400); bench.move(300, 410)
        #expect(seen == [25, 100])
        bench.up(300, 410)
        #expect(ended == CGSize(width: 100, height: 10))
    }
    @Test func dragWithoutDistanceStartsRightAway() {
        var seen: [CGPoint] = []
        let bench = Bench { pad().gesture(DragGesture(minimumDistance: 0).onChanged { seen.append($0.location) }) }
        bench.down(160, 360)
        #expect(seen == [CGPoint(x: 10, y: 10)])
    }
    private struct Dragged: View {
        @GestureState var shift = CGSize.zero
        var body: some View { Color.red.frame(width: 100, height: 100).offset(shift).gesture(DragGesture().updating($shift) { value, state, _ in state = value.translation }) }
    }
    @Test func gestureStateGoesBack() {
        let bench = Bench { Dragged() }
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: 250, y: 400), lifts: false)
        #expect(bench.shapes(.red).first?.minX == 200)
        bench.up(250, 400); bench.rest()
        #expect(bench.shapes(.red).first?.minX == 150)
        // The same when Android takes the finger back.
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: 250, y: 400), lifts: false)
        bench.host.fingers.cancel(); bench.rest()
        #expect(bench.shapes(.red).first?.minX == 150)
    }
    @Test func twoFingersOnTwoButtons() {
        let log = Log(), bench = Bench { VStack(spacing: 0) { Button { log("a") } label: { pad() }; Button { log("b") } label: { pad() } } }
        bench.down(200, 350, id: 1); bench.down(200, 450, id: 2)
        bench.up(200, 450, id: 2); bench.up(200, 350, id: 1)
        #expect(log.words == ["b", "a"])
    }
    @Test func simultaneousTapDoesNotStopTheButton() {
        let log = Log(), bench = Bench { Button { log("button") } label: { pad() }.simultaneousGesture(SpatialTapGesture().onEnded { _ in log("tap") }) }
        bench.tap(200, 400)
        #expect(log.words.sorted() == ["button", "tap"])
    }
    @Test func cancelledFingerDoesNothing() {
        let log = Log(), bench = Bench { Button { log("tap") } label: { pad() } }
        bench.down(200, 400); bench.host.fingers.cancel(); bench.up(200, 400)
        #expect(log.words == [])
    }
}

@MainActor @Suite struct ScrollTests {
    private func column(_ log: Log) -> some View {
        ScrollView { VStack(spacing: 0) { ForEach(0..<50) { index in Button { log("\(index)") } label: { Text(verbatim: "row \(index)").frame(width: 400, height: 100) } } } }
    }
    private func top(_ bench: Bench) -> CGFloat? { bench.place("row 0").map { (($0.midY - 50) * 10).rounded() / 10 } }

    @Test func followsTheFinger() {
        let log = Log(), bench = Bench { column(log) }
        bench.down(200, 400); bench.move(200, 380); bench.move(200, 300)
        // The first movement only says that it scrolls.
        #expect(top(bench) == -80)
        bench.frame(after: 0.2); bench.up(200, 300); bench.rest()
        #expect(top(bench) == -80)
        #expect(log.words == [])
        // The buttons are where they are seen.
        bench.tap(200, 10)
        #expect(log.words == ["0"])
        bench.tap(200, 30)
        #expect(log.words == ["0", "1"])
    }
    @Test func keepsGoingThenStops() {
        let bench = Bench { column(Log()) }
        bench.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400))
        let released = top(bench)!
        bench.frame(); bench.frame()
        #expect(bench.goesOn && (top(bench) ?? -9999) < released)
        for _ in 0..<600 where bench.goesOn { bench.frame() }
        #expect(!bench.goesOn)
    }
    @Test func aFingerStopsTheMovement() {
        let log = Log(), bench = Bench { column(log) }
        bench.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 400))
        bench.frame(); bench.down(200, 400)
        let place = bench.place("row 5")
        bench.frame(); bench.frame()
        #expect(bench.place("row 5") == place)
    }
    @Test func staysWithinItsLimits() {
        let bench = Bench { column(Log()) }
        bench.drag(from: CGPoint(x: 200, y: 100), to: CGPoint(x: 200, y: 700)); bench.rest()
        #expect(top(bench) == 0)
        for _ in 0..<20 { bench.drag(from: CGPoint(x: 200, y: 700), to: CGPoint(x: 200, y: 100)) }
        for _ in 0..<600 where bench.goesOn { bench.frame() }
        #expect(bench.place("row 49")?.midY == 750)
    }
    @Test func shortContentDoesNotScroll() {
        let bench = Bench { ScrollView { Text(verbatim: "short") } }
        let place = bench.place("short")
        bench.drag(from: CGPoint(x: 200, y: 600), to: CGPoint(x: 200, y: 300)); bench.rest()
        #expect(bench.place("short") == place)
    }
    @Test func eachDirectionItsOwnContainer() {
        let bench = Bench { ScrollView { VStack(spacing: 0) {
            ScrollView(.horizontal) { HStack(spacing: 0) { ForEach(0..<10) { Text(verbatim: "cell \($0)").frame(width: 200, height: 200) } } }
            Color.red.frame(height: 2000)
        } } }
        bench.drag(from: CGPoint(x: 300, y: 100), to: CGPoint(x: 100, y: 110), lifts: false)
        #expect(bench.place("cell 1")!.midX < 200 && bench.place("cell 1")!.midY == 100)
        bench.host.fingers.cancel()
        bench.drag(from: CGPoint(x: 200, y: 150), to: CGPoint(x: 210, y: 50), lifts: false)
        #expect(bench.place("cell 1")!.midY < 100)
    }
    @Test func horizontalDragInsideAVerticalPage() {
        var width: CGFloat = 0
        let bench = Bench { ScrollView { VStack(spacing: 0) { Color.red.frame(height: 200).gesture(DragGesture().onChanged { width = $0.translation.width }); Color.blue.frame(height: 2000) } } }
        bench.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 200, y: 100))
        #expect(width == 100)
    }
    @Test func animatedScrollTo() {
        var proxy: ScrollViewProxy?
        let bench = Bench { ScrollViewReader { reader in column(Log()).onAppear { proxy = reader } } }
        withAnimation { proxy?.scrollTo(20, anchor: .top) }
        bench.frame(); bench.frame(); bench.frame()
        #expect(top(bench)! < 0 && top(bench)! > -2000)
        for _ in 0..<300 where bench.goesOn { bench.frame() }
        #expect(abs(top(bench)! + 2000) < 1)
    }
    @Test func onlyTheScrolledPartIsClipped() {
        let bench = Bench { VStack(spacing: 0) { Color.blue.frame(height: 300); column(Log()) } }
        let row = bench.drawings.first { if case .text = $0.kind { true } else { false } }
        #expect(row?.clip == CGRect(x: 0, y: 300, width: 400, height: 500))
    }
}
