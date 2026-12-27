import SwiftUI
import Testing

@MainActor @Suite struct StackTests {
    @Test func stackCentersItsContent() {
        let stage = Stage { VStack(spacing: 10) { Block("a", 50, 20); Block("b", 100, 30) } }
        expect(stage, "a", 125, 170, 50, 20)
        expect(stage, "b", 100, 200, 100, 30)
    }
    @Test func defaultSpacing() {
        let stage = Stage { HStack { Block("a", 50, 20); Block("b", 50, 40) } }
        expect(stage, "a", 96, 190, 50, 20)
        expect(stage, "b", 154, 180, 50, 40)
    }
    @Test func horizontalAlignments() {
        let leading = Stage { VStack(alignment: .leading, spacing: 0) { Block("a", 50, 20); Block("b", 100, 20) } }
        expect(leading, "a", 100, 180, 50, 20)
        let trailing = Stage { VStack(alignment: .trailing, spacing: 0) { Block("a", 50, 20); Block("b", 100, 20) } }
        expect(trailing, "a", 150, 180, 50, 20)
    }
    @Test func verticalAlignments() {
        let top = Stage { HStack(alignment: .top, spacing: 0) { Block("a", 50, 20); Block("b", 50, 60) } }
        expect(top, "a", 100, 170, 50, 20)
        let bottom = Stage { HStack(alignment: .bottom, spacing: 0) { Block("a", 50, 20); Block("b", 50, 60) } }
        expect(bottom, "a", 100, 210, 50, 20)
    }
    /// Without a text, the baseline is the bottom.
    @Test func baselineWithoutText() {
        let stage = Stage { HStack(alignment: .firstTextBaseline, spacing: 0) { Block("a", 50, 20); Block("b", 50, 60) } }
        expect(stage, "a", 100, 210, 50, 20)
    }
    @Test func spacerPushesToTheEdges() {
        let stage = Stage { HStack { Block("a", 50, 20); Spacer(); Block("b", 50, 20) } }
        expect(stage, "a", 0, 190, 50, 20)
        expect(stage, "b", 250, 190, 50, 20)
    }
    @Test func spacerGivesWayToFlexibleViews() {
        let stage = Stage { HStack(spacing: 0) { Block("a", 100, 20); Spacer(minLength: 20); Block("b", nil, 20) } }
        expect(stage, "b", 120, 190, 180, 20)
    }
    @Test func spacersShareTheRoom() {
        let stage = Stage { VStack(spacing: 0) { Spacer(); Block("a", 50, 100); Spacer(); Spacer() } }
        expect(stage, "a", 125, 100, 50, 100)
    }
    @Test func flexibleViewsShareTheRest() {
        let stage = Stage { HStack(spacing: 0) { Block("a"); Block("b", 100); Block("c") } }
        expect(stage, "a", 0, 0, 100, 400)
        expect(stage, "b", 100, 0, 100, 400)
        expect(stage, "c", 200, 0, 100, 400)
    }
    @Test func leastFlexibleFirst() {
        let stage = Stage { HStack(spacing: 0) { Block("a"); Color.blue.frame(maxWidth: 50).named("b") } }
        expect(stage, "a", 0, 0, 250, 400)
        expect(stage, "b", 250, 0, 50, 400)
    }
    @Test func priorityComesFirst() {
        let stage = Stage { HStack(spacing: 0) { Color.red.frame(minWidth: 40).named("a"); Block("b").layoutPriority(1) } }
        expect(stage, "a", 0, 0, 40, 400)
        expect(stage, "b", 40, 0, 260, 400)
    }
    @Test func tooLargeContentOverflowsOnBothSides() {
        let stage = Stage { HStack(spacing: 0) { Block("a", 200, 20); Block("b", 200, 20) } }
        expect(stage, "a", -50, 190, 200, 20)
        expect(stage, "b", 150, 190, 200, 20)
    }
    @Test func nothingTakesNoRoom() {
        let isShown = false
        let stage = Stage { VStack(spacing: 10) { Block("a", 50, 20); EmptyView(); if isShown { Block("no", 50, 50) }; EmptyView().padding(30); Block("b", 50, 20) } }
        expect(stage, "a", 125, 175, 50, 20)
        expect(stage, "b", 125, 205, 50, 20)
        #expect(stage["no"] == nil)
    }
    @Test func groupLeavesItsChildrenToTheStack() {
        let stage = Stage { HStack(spacing: 10) { Group { Block("a", 20, 20); Block("b", 20, 20) }; ForEach(0..<2) { Block("c\($0)", 20, 20) } } }
        expect(stage, "a", 95, 190, 20, 20)
        expect(stage, "c1", 185, 190, 20, 20)
    }
    @Test func zStackHasTheSizeOfItsLargest() {
        let stage = Stage { ZStack(alignment: .topLeading) { Block("a", 100, 40); Block("b", 20, 80) }.named("z") }
        expect(stage, "z", 100, 160, 100, 80)
        expect(stage, "a", 100, 160, 100, 40)
        expect(stage, "b", 100, 160, 20, 80)
    }
    @Test func alignmentGuideMovesTheView() {
        let stage = Stage { VStack(alignment: .leading, spacing: 0) { Block("a", 100, 20); Block("b", 100, 20).alignmentGuide(.leading) { _ in -30 } } }
        expect(stage, "a", 85, 180, 100, 20)
        expect(stage, "b", 115, 200, 100, 20)
    }
    /// A guide can start from its own value, and several of them add up.
    @Test func alignmentGuideReadsItself() {
        let stage = Stage { VStack(alignment: .leading, spacing: 0) {
            Block("a", 100, 20)
            Block("b", 100, 20).alignmentGuide(.leading) { $0[.leading] - 10 }.alignmentGuide(.leading) { $0[.leading] - 20 }
        } }
        expect(stage, "a", 85, 180, 100, 20)
        expect(stage, "b", 115, 200, 100, 20)
        let both = Stage { HStack(alignment: .top, spacing: 0) {
            Block("a", 50, 40)
            Block("b", 50, 20).alignmentGuide(.top) { $0[.bottom] }.alignmentGuide(.leading) { $0[.leading] - 5 }.alignmentGuide(.top) { $0[.top] + 10 }
        } }
        expect(both, "a", 100, 195, 50, 40)
        expect(both, "b", 150, 165, 50, 20)
    }
    @Test func alignmentGuideReadsTheSize() {
        let stage = Stage { HStack(alignment: .top, spacing: 0) { Block("a", 50, 40); Block("b", 50, 20).alignmentGuide(.top) { $0[.bottom] } } }
        expect(stage, "a", 100, 190, 50, 40)
        expect(stage, "b", 150, 170, 50, 20)
    }
}

@MainActor @Suite struct FrameTests {
    @Test(arguments: [(Alignment.topLeading, 100.0, 150.0), (.top, 140, 150), (.topTrailing, 180, 150), (.leading, 100, 190), (.center, 140, 190), (.trailing, 180, 190), (.bottomLeading, 100, 230), (.bottom, 140, 230), (.bottomTrailing, 180, 230)])
    func alignment(_ alignment: Alignment, _ x: Double, _ y: Double) {
        let stage = Stage { Block("in", 20, 20).frame(width: 100, height: 100, alignment: alignment).named("out") }
        expect(stage, "out", 100, 150, 100, 100)
        expect(stage, "in", x, y, 20, 20)
    }
    @Test func oneSideOnly() {
        let stage = Stage { Color.red.frame(width: 80).named("a") }
        expect(stage, "a", 110, 0, 80, 400)
    }
    @Test func infiniteWidthAlignsItsContent() {
        let stage = Stage { Block("in", 50, 20).frame(maxWidth: .infinity, alignment: .trailing).named("out") }
        expect(stage, "out", 0, 190, 300, 20)
        expect(stage, "in", 250, 190, 50, 20)
    }
    @Test func bounds() {
        let stage = Stage { VStack(spacing: 0) {
            Color.red.frame(minWidth: 350, maxHeight: 20).named("min")
            Color.red.frame(maxWidth: 120, maxHeight: 20).named("max")
            Block("in", 50, 20).frame(minWidth: 90).named("grown")
            Block("in2", 50, 20).frame(maxWidth: 90).named("wide")
        } }
        #expect(stage["min"]?.width == 350)
        #expect(stage["max"]?.width == 120)
        #expect(stage["grown"]?.width == 90)
        #expect(stage["wide"]?.width == 90)
    }
    @Test func idealSize() {
        let stage = Stage { Color.red.frame(idealWidth: 80, idealHeight: 30).fixedSize().named("a") }
        expect(stage, "a", 110, 185, 80, 30)
    }
    @Test func shapeWithoutProposalIsTenPoints() {
        let stage = Stage { Color.red.fixedSize().named("a") }
        expect(stage, "a", 145, 195, 10, 10)
    }
    @Test func fixedOnOneSide() {
        let stage = Stage { Color.red.frame(idealHeight: 30).fixedSize(horizontal: false, vertical: true).named("a") }
        expect(stage, "a", 0, 185, 300, 30)
    }
    @Test func padding() {
        let stage = Stage { VStack(spacing: 0) {
            Block("a", 50, 20).padding().named("all")
            Block("b", 50, 20).padding(.leading, 30).named("left")
            Block("c", 50, 20).padding(EdgeInsets(top: 1, leading: 2, bottom: 3, trailing: 4)).named("each")
        } }
        // 52 + 20 + 24 points high.
        expect(stage, "all", 109, 152, 82, 52)
        expect(stage, "a", 125, 168, 50, 20)
        expect(stage, "left", 110, 204, 80, 20)
        expect(stage, "b", 140, 204, 50, 20)
        expect(stage, "each", 122, 224, 56, 24)
        expect(stage, "c", 124, 225, 50, 20)
    }
    @Test func paddingTakesRoomFromItsContent() {
        let stage = Stage { Block("a").padding(20) }
        expect(stage, "a", 20, 20, 260, 360)
    }
    @Test func negativePadding() {
        let stage = Stage { Block("a", 50, 20).padding(-5).named("out") }
        expect(stage, "out", 130, 195, 40, 10)
        expect(stage, "a", 125, 190, 50, 20)
    }
    @Test func aspectRatio() {
        let fit = Stage { Color.red.aspectRatio(2, contentMode: .fit).named("a") }
        expect(fit, "a", 0, 125, 300, 150)
        let fill = Stage { Color.red.aspectRatio(2, contentMode: .fill).named("a") }
        expect(fill, "a", -250, 0, 800, 400)
    }
    @Test func positionTakesAllTheRoom() {
        let stage = Stage { Block("a", 50, 20).position(x: 60, y: 70).named("out") }
        expect(stage, "out", 0, 0, 300, 400)
        expect(stage, "a", 35, 60, 50, 20)
    }
    @Test func effectsDoNotMoveTheNeighbors() {
        let stage = Stage { VStack(spacing: 0) { Block("a", 50, 20).offset(x: 10, y: 5); Block("b", 50, 20).scaleEffect(2); Block("c", 50, 20).hidden(); Block("d", 50, 20) } }
        expect(stage, "a", 135, 165, 50, 20)
        expect(stage, "b", 100, 170, 100, 40)
        expect(stage, "d", 125, 220, 50, 20)
    }
    @Test func placeOnceTransformed() {
        let turned = Stage { Block("a", 60, 20).rotationEffect(.degrees(90)) }
        expect(turned, "a", 140, 170, 20, 60)
        let corner = Stage { Block("a", 60, 20).scaleEffect(x: 2, y: 3, anchor: .topLeading).offset(x: 5) }
        expect(corner, "a", 125, 190, 120, 60)
    }
    @Test func backgroundAndOverlayDoNotChangeTheSize() {
        let stage = Stage { Block("a", 50, 20).background(alignment: .topLeading) { Block("back", 80, 80) }.overlay(alignment: .bottomTrailing) { Block("over", 10, 10) }.overlay { Block("full") }.named("out") }
        expect(stage, "out", 125, 190, 50, 20)
        expect(stage, "back", 125, 190, 80, 80)
        expect(stage, "over", 165, 200, 10, 10)
        expect(stage, "full", 125, 190, 50, 20)
    }
}

@MainActor @Suite struct GridTests {
    @Test func columnsHaveTheWidthOfTheirWidest() {
        let stage = Stage { Grid(horizontalSpacing: 10, verticalSpacing: 5) {
            GridRow { Block("a", 20, 20); Block("b", 60, 40) }
            GridRow { Block("c", 50, 20); Block("d", 30, 20) }
        }.named("grid") }
        expect(stage, "grid", 90, 167.5, 120, 65)
        expect(stage, "a", 105, 177.5, 20, 20)
        expect(stage, "b", 150, 167.5, 60, 40)
        expect(stage, "c", 90, 212.5, 50, 20)
        expect(stage, "d", 165, 212.5, 30, 20)
    }
    @Test func alignment() {
        let stage = Stage { Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { Block("a", 20, 20); Block("b", 60, 40) }
            GridRow(alignment: .bottom) { Block("c", 50, 20); Block("d", 30, 10) }
        } }
        expect(stage, "a", 95, 170, 20, 20)
        expect(stage, "d", 145, 220, 30, 10)
    }
    @Test func rowOutsideGridRowTakesTheWholeWidth() {
        let stage = Stage { Grid(horizontalSpacing: 0, verticalSpacing: 0) { GridRow { Block("a", 40, 20); Block("b", 60, 20) }; Block("line", nil, 10) }.named("grid") }
        #expect(stage["line"]?.width == stage["grid"]?.width)
    }
    @Test func fixedColumns() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.fixed(50), spacing: 10), GridItem(.fixed(100))], spacing: 5) { Block("a", nil, 20); Block("b", nil, 20); Block("c", nil, 20) }.named("grid") }
        expect(stage, "grid", 0, 177.5, 300, 45)
        expect(stage, "a", 70, 177.5, 50, 20)
        expect(stage, "b", 130, 177.5, 100, 20)
        expect(stage, "c", 70, 202.5, 50, 20)
    }
    @Test func flexibleColumnsShareTheWidth() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.flexible(), spacing: 20), GridItem(.flexible())], spacing: 5) { Block("a", nil, 20); Block("b", nil, 40); Block("c", nil, 20) } }
        expect(stage, "a", 0, 177.5, 140, 20)
        expect(stage, "b", 160, 167.5, 140, 40)
        expect(stage, "c", 0, 212.5, 140, 20)
    }
    @Test func fixedNextToFlexible() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.fixed(50), spacing: 0), GridItem(.flexible())], spacing: 0) { Block("a", nil, 20); Block("b", nil, 20) } }
        expect(stage, "a", 0, 190, 50, 20)
        expect(stage, "b", 50, 190, 250, 20)
    }
    @Test func gridAlignment() {
        let leading = Stage { LazyVGrid(columns: [GridItem(.fixed(50))], alignment: .leading) { Block("a", 20, 20) } }
        // Also inside the cell.
        expect(leading, "a", 0, 190, 20, 20)
        let wide = Stage { LazyVGrid(columns: [GridItem(.fixed(200), spacing: 0), GridItem(.fixed(200))]) { Block("a", nil, 20); Block("b", nil, 20) } }
        expect(wide, "a", -50, 190, 200, 20)
    }
    @Test func limitsOfFlexibleColumns() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.flexible(maximum: 60), spacing: 0), GridItem(.flexible(minimum: 150), spacing: 0), GridItem(.flexible())], spacing: 0) { Block("a", nil, 20); Block("b", nil, 20); Block("c", nil, 20) } }
        expect(stage, "a", 0, 190, 60, 20)
        expect(stage, "b", 60, 190, 150, 20)
        expect(stage, "c", 210, 190, 90, 20)
    }
    @Test func eachColumnHasItsAlignment() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.fixed(100), spacing: 0, alignment: .topLeading), GridItem(.fixed(100), spacing: 0, alignment: .bottomTrailing), GridItem(.fixed(100))], spacing: 0) { Block("a", 20, 20); Block("b", 20, 20); Block("c", 20, 60) } }
        expect(stage, "a", 0, 170, 20, 20)
        expect(stage, "b", 180, 210, 20, 20)
        expect(stage, "c", 240, 170, 20, 60)
    }
    @Test func adaptiveNextToFixed() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.fixed(100), spacing: 0), GridItem(.adaptive(minimum: 60, maximum: 80), spacing: 10)], spacing: 0) { ForEach(0..<4) { Block("\($0)", nil, 20) } } }
        #expect(stage["0"]?.width == 100)
        #expect(stage["1"]?.width == 60 || stage["1"]?.width == 63.333333333333336)
        #expect(stage["1"]?.minY == stage["3"]?.minY)
    }
    @Test func adaptiveColumns() {
        let stage = Stage { LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 10)], spacing: 0) { ForEach(0..<4) { Block("\($0)", nil, 20) } } }
        // Three columns of 80 at least, stretched to fill the width.
        expect(stage, "0", 0, 180, 93.33, 20)
        expect(stage, "2", 206.67, 180, 93.33, 20)
        expect(stage, "3", 0, 200, 93.33, 20)
    }
}

/// The widest above, the others below on a single line.
private struct Podium: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { CGSize(width: proposal.width ?? 100, height: 100) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: .unspecified)
        for (index, view) in subviews.dropFirst().enumerated() { view.place(at: CGPoint(x: bounds.minX + CGFloat(index) * 60, y: bounds.maxY), anchor: .bottomLeading, proposal: ProposedViewSize(width: 40, height: 10)) }
    }
}

@MainActor @Suite struct ContainerTests {
    @Test func firstVersionThatFits() {
        let stage = Stage { VStack(spacing: 0) {
            ViewThatFits(in: .horizontal) { Block("wide", 400, 20); Block("medium", 200, 20); Block("small", 50, 20) }
            ViewThatFits(in: .horizontal) { Block("wide2", 400, 20); Block("last", 350, 20) }
        } }
        #expect(stage["wide"] == nil || stage["wide"]!.width == 400)
        expect(stage, "medium", 50, 180, 200, 20)
        expect(stage, "last", -25, 200, 350, 20)
    }
    @Test func customLayout() {
        let stage = Stage { Podium() { Block("a", 80, 20); Block("b"); Block("c") }.named("all") }
        expect(stage, "all", 0, 150, 300, 100)
        expect(stage, "a", 110, 150, 80, 20)
        expect(stage, "b", 0, 240, 40, 10)
        expect(stage, "c", 60, 240, 40, 10)
    }
    @Test func anyLayout() {
        let stage = Stage { AnyLayout(HStackLayout(spacing: 0))() { Block("a", 50, 20); Block("b", 50, 20) } }
        expect(stage, "b", 150, 190, 50, 20)
    }
    @Test func geometryReaderTakesEverythingAndAlignsOnTop() {
        let stage = Stage { GeometryReader { proxy in Block("a", proxy.size.width / 2, 20) }.named("reader") }
        expect(stage, "reader", 0, 0, 300, 400)
        expect(stage, "a", 0, 0, 150, 20)
    }
    @Test func scrollingPageStartsAtTheTop() {
        let stage = Stage { ScrollView { Block("a", 100, 50); Block("b", nil, 1000) }.named("scroll") }
        expect(stage, "scroll", 0, 0, 300, 400)
        expect(stage, "a", 100, 0, 100, 50)
        expect(stage, "b", 0, 58, 300, 1000)
    }
    @Test func horizontalScrolling() {
        let stage = Stage { ScrollView(.horizontal) { HStack(spacing: 0) { Block("a", 200, 50); Block("b", 200, 50) } }.named("scroll") }
        expect(stage, "scroll", 0, 175, 300, 50)
        expect(stage, "b", 200, 175, 200, 50)
    }
    @Test func scrollTo() async {
        var proxy: ScrollViewProxy?
        let stage = Stage { ScrollViewReader { reader in
            ScrollView { VStack(spacing: 0) { ForEach(0..<20) { Block("\($0)", 100, 100).id($0) } } }.onAppear { proxy = reader }
        } }
        proxy?.scrollTo(10, anchor: .top)
        await stage.settle()
        expect(stage, "10", 100, 0, 100, 100)
        // Already visible: nothing moves.
        proxy?.scrollTo(12)
        await stage.settle()
        expect(stage, "10", 100, 0, 100, 100)
        // As far as the end allows.
        proxy?.scrollTo(19, anchor: .top)
        await stage.settle()
        expect(stage, "19", 100, 300, 100, 100)
        proxy?.scrollTo(5, anchor: .center)
        await stage.settle()
        expect(stage, "5", 100, 150, 100, 100)
    }
    private let safe = EdgeInsets(top: 40, leading: 10, bottom: 20, trailing: 30)
    @Test func contentStaysInTheSafeArea() {
        let stage = Stage(safeArea: safe) { Block("a") }
        expect(stage, "a", 10, 40, 260, 340)
    }
    @Test func ignoringTheSafeArea() {
        let all = Stage(safeArea: safe) { Color.red.ignoresSafeArea().named("out") }
        expect(all, "out", 10, 40, 260, 340)
        let inside = Stage(safeArea: safe) { Block("a").ignoresSafeArea() }
        expect(inside, "a", 0, 0, 300, 400)
        let top = Stage(safeArea: safe) { Block("a").ignoresSafeArea(edges: .top) }
        expect(top, "a", 10, 0, 260, 380)
    }
    @Test func safeAreaInset() {
        let stage = Stage { Block("a").safeAreaInset(edge: .bottom, spacing: 0) { Block("bar", nil, 50) } }
        expect(stage, "a", 0, 0, 300, 350)
        expect(stage, "bar", 0, 350, 300, 50)
        // The view keeps its own size, in what the bar leaves.
        let small = Stage { Block("a", 60, 40).safeAreaInset(edge: .bottom, spacing: 5) { Block("bar", 100, 50) }.named("all") }
        expect(small, "all", 100, 152.5, 100, 95)
        expect(small, "a", 120, 152.5, 60, 40)
        expect(small, "bar", 100, 197.5, 100, 50)
        let safe = EdgeInsets(top: 20, leading: 0, bottom: 30, trailing: 0)
        let top = Stage(safeArea: safe) { Block("a").safeAreaInset(edge: .top, alignment: .leading, spacing: 5) { Block("bar", 100, 50) }.named("all") }
        expect(top, "all", 0, 20, 300, 350)
        expect(top, "a", 0, 75, 300, 295)
        expect(top, "bar", 0, 20, 100, 50)
        let under = Stage(safeArea: safe) { Block("a").ignoresSafeArea().safeAreaInset(edge: .bottom, spacing: 0) { Block("bar", 100, 50) } }
        expect(under, "a", 0, 0, 300, 400)
        expect(under, "bar", 100, 320, 100, 50)
    }
}

/// The places of a page that scrolls to the edges of the screen, and of its bar. What is drawn there is in `Engine`.
@MainActor @Suite struct EdgeTests {
    private let safe = EdgeInsets(top: 50, leading: 0, bottom: 30, trailing: 0)
    private func rows() -> some View { VStack(spacing: 0) { ForEach(0..<20) { Block("\($0)", 100, 100).id($0) } } }

    /// It starts and ends inside the safe area, even if what scrolls goes further.
    @Test func startAndEndOfAPage() async {
        var proxy: ScrollViewProxy?
        let stage = Stage(safeArea: safe) { ScrollViewReader { reader in ScrollView { rows() }.named("scroll").onAppear { proxy = reader } } }
        expect(stage, "scroll", 100, 50, 100, 320)
        expect(stage, "0", 100, 50, 100, 100)
        proxy?.scrollTo(19, anchor: .bottom)
        await stage.settle()
        expect(stage, "19", 100, 270, 100, 100)
        expect(stage, "scroll", 100, 50, 100, 320)
    }
    @Test func underATitle() {
        let page = Stage(safeArea: safe) { NavigationStack { ScrollView { rows() }.named("scroll").navigationTitle(Text(verbatim: "Title")).navigationBarTitleDisplayMode(.inline) } }
        expect(page, "scroll", 100, 104, 100, 266)
        expect(page, "0", 100, 104, 100, 100)
        let item = Stage(safeArea: safe) { NavigationStack { Color.red.named("page").toolbar { ToolbarItem(placement: .principal) { Block("item", 40, 20) } }.navigationBarTitleDisplayMode(.inline) } }
        expect(item, "page", 0, 104, 300, 266)
        expect(item, "item", 130, 62, 40, 20)
    }
    @Test func aboveABar() {
        let stage = Stage(safeArea: safe) { ScrollView { rows() }.named("scroll").safeAreaInset(edge: .bottom, spacing: 0) { Block("bar", 300, 60) } }
        expect(stage, "scroll", 100, 50, 100, 260)
        expect(stage, "bar", 0, 310, 300, 60)
    }
    /// What a page that scrolls contains has nothing left to ignore up and down: its margins are already in the page.
    @Test func ignoredInsideAPage() {
        let sides = EdgeInsets(top: 50, leading: 10, bottom: 30, trailing: 20)
        let page = Stage(safeArea: sides) { ScrollView { VStack(spacing: 0) { Block("first", nil, 320).ignoresSafeArea(); Block("next", nil, 400) } } }
        expect(page, "first", 0, 50, 300, 320)
        expect(page, "next", 10, 370, 270, 400)
        let row = Stage(safeArea: sides) { ScrollView { ScrollView(.horizontal) { HStack(spacing: 0) { Block("cell", 200, 100).ignoresSafeArea(); Block("other", 200, 100) } }.named("row") } }
        expect(row, "row", 10, 50, 270, 100)
        expect(row, "cell", 10, 50, 200, 100)
    }
    /// The first ones of each side, then the title between them.
    @Test func placesOfTheBar() {
        let stage = Stage(safeArea: safe) { NavigationStack { Color.red.toolbar {
            ToolbarItem(placement: .topBarLeading) { Block("lead", 40, 20) }
            ToolbarItem(placement: .topBarTrailing) { Block("trail", 40, 20) }
        }.navigationTitle(Text(verbatim: "Title")).navigationBarTitleDisplayMode(.inline) } }
        expect(stage, "lead", 20, 62, 40, 20)
        expect(stage, "trail", 240, 62, 40, 20)
    }
}
