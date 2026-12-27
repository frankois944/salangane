import SwiftUI
import Testing

/// Reads the guides of a view, as a stack around it would.
private struct Reading: Layout {
    final class Answer: @unchecked Sendable { var guides: [CGFloat?] = [] }
    let answer: Answer
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let d = subviews[0].dimensions(in: proposal)
        answer.guides = [d[explicit: .leading], d[explicit: HorizontalAlignment.center], d[explicit: .trailing], d[explicit: .top], d[explicit: VerticalAlignment.center], d[explicit: .bottom], d[explicit: .firstTextBaseline], d[explicit: .lastTextBaseline]]
        subviews[0].place(at: bounds.origin, proposal: proposal)
    }
}
/// Places what it holds a little further, without a word about guides.
private struct Further: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews[0].sizeThatFits(proposal) }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (index, view) in subviews.enumerated() { view.place(at: CGPoint(x: bounds.minX + 5, y: bounds.minY + 6 + 10 * CGFloat(index)), proposal: proposal) }
    }
}

@Observable @MainActor private final class Choice { var isMoved = false }
private struct Moving: View {
    let choice: Choice
    var body: some View {
        let isMoved = choice.isMoved
        Block("b", 100, 20).alignmentGuide(.leading) { _ in isMoved ? -50 : -30 }.alignmentGuide(.firstTextBaseline) { _ in isMoved ? 20 : 5 }
    }
}
private struct Appearing: View {
    let choice: Choice
    var body: some View { if choice.isMoved { Block("b", 100, 20).alignmentGuide(.leading) { _ in -30 } } else { Block("b", 100, 20) } }
}

/// The guides an app writes with `alignmentGuide`, and what is around them. The values are Apple's.
@MainActor @Suite struct GuideTests {
    private func box(_ width: CGFloat = 40, _ height: CGFloat = 20) -> some View { Color.red.frame(width: width, height: height) }
    /// 40 × 20, with a line of text at 12, but no line in the middle, nor at the bottom.
    private func marked() -> some View {
        box().alignmentGuide(.leading) { _ in 7 }.alignmentGuide(.trailing) { _ in 31 }.alignmentGuide(.top) { _ in 3 }.alignmentGuide(.firstTextBaseline) { _ in 12 }
    }
    private func reading<V: View>(@ViewBuilder _ view: () -> V) -> Reading.Answer {
        let answer = Reading.Answer()
        _ = Stage { Reading(answer: answer) { view() } }
        return answer
    }
    /// All the guides of `marked()`, from a view that holds it at this place.
    private func passes<V: View>(_ x: CGFloat, _ y: CGFloat, sourceLocation: SourceLocation = #_sourceLocation, @ViewBuilder _ view: () -> V) {
        let guides = reading(view).guides
        #expect(guides == [7 + x, nil, 31 + x, 3 + y, nil, nil, 12 + y, nil], sourceLocation: sourceLocation)
    }
    /// Only lines of text.
    private func passes<V: View>(first: CGFloat?, last: CGFloat?, sourceLocation: SourceLocation = #_sourceLocation, @ViewBuilder _ view: () -> V) {
        let guides = reading(view).guides
        #expect(guides == [nil, nil, nil, nil, nil, nil, first, last], sourceLocation: sourceLocation)
    }

    @Test func throughWhatSurroundsAView() {
        passes(0, 0) { marked() }
        passes(10, 10) { marked().padding(10) }
        passes(10, 0) { marked().padding(.leading, 10) }
        passes(-5, -5) { marked().padding(-5) }
        passes(0, 0) { marked().fixedSize() }
        passes(30, 40) { marked().position(x: 50, y: 50) }
        passes(0, 0) { marked().aspectRatio(1, contentMode: .fit) }
        passes(-6, 21) { marked().padding(5).frame(width: 100, height: 60, alignment: .leading).padding(1) }
    }
    @Test func throughFrames() {
        passes(30, 20) { marked().frame(width: 100, height: 60) }
        // The frame lines itself up with the guides, so they are on its edges.
        passes(-7, -3) { marked().frame(width: 100, height: 60, alignment: .topLeading) }
        passes(69, 40) { marked().frame(width: 100, height: 60, alignment: .bottomTrailing) }
        passes(-10, -5) { marked().frame(width: 20, height: 10) }
        passes(130, 0) { marked().frame(maxWidth: .infinity) }
        passes(-7, -3) { marked().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading) }
        passes(130, 190) { marked().frame(minWidth: 100, maxWidth: .infinity, minHeight: 50, maxHeight: .infinity) }
    }
    @Test func throughWhatChangesNothingInTheLayout() {
        passes(0, 0) { marked().offset(x: 5, y: 6) }
        passes(0, 0) { marked().scaleEffect(2).rotationEffect(.degrees(90)).opacity(0.5) }
        passes(0, 0) { marked().layoutPriority(1).id(1).tag(1) }
        // A page with nothing to show is not even laid out.
        passes(0, 0) { marked().hidden().overlay { box(5, 5) } }
        passes(0, 0) { marked().clipShape(Circle()).contentShape(Rectangle()).blendMode(.multiply) }
        passes(0, 0) { marked().background(Color.blue).background(.blue, in: Capsule()).overlay { box(90, 90) } }
        passes(0, 0) { marked().onTapGesture {}.gesture(DragGesture()).disabled(true) }
        passes(0, 0) { marked().onGeometryChange(for: CGSize.self) { $0.size } action: { _ in } }
        passes(0, 0) { Button {} label: { marked() }.buttonStyle(.plain) }
        passes(0, 0) { ViewThatFits { box(900, 10); marked() } }
        passes(0, 0) { Group { marked() } }
    }
    @Test func notThroughThese() {
        passes(first: nil, last: nil) { marked().ignoresSafeArea() }
        passes(first: nil, last: nil) { box().background { marked() }.overlay { marked() } }
        passes(first: nil, last: nil) { ScrollView { marked() } }
        passes(first: nil, last: nil) { GeometryReader { _ in marked() } }
        passes(first: nil, last: nil) { LazyVGrid(columns: [GridItem(.fixed(100))]) { marked() } }
    }
    /// A stack of one view is that view. With more of them, only the lines of texts go through: the first one from the top, the last one from the bottom.
    @Test func throughStacks() {
        passes(0, 0) { VStack { marked() } }
        passes(0, 0) { HStack { marked() } }
        passes(0, 0) { ZStack { marked() } }
        passes(first: 22, last: nil) { VStack(spacing: 0) { box(100, 10); marked() } }
        passes(first: 12, last: nil) { VStack(spacing: 0) { marked(); marked() } }
        passes(first: 17, last: nil) { HStack(spacing: 0) { marked(); box(60, 30) } }
        passes(first: 32, last: nil) { ZStack { box(100, 60); marked() } }
        passes(first: nil, last: nil) { ZStack { box(); box() } }
        func lines() -> some View { box().alignmentGuide(.firstTextBaseline) { _ in 5 }.alignmentGuide(.lastTextBaseline) { _ in 15 } }
        passes(first: 5, last: 55) { VStack(spacing: 0) { lines(); box(); lines(); box() } }
        passes(first: 15, last: 25) { HStack(spacing: 0) { box(10, 40); lines() } }
        passes(first: 11, last: 31) { Further { lines(); lines() } }
        passes(first: 18, last: nil) { Further { marked() } }
    }
    @Test func throughAGrid() {
        func line(_ height: CGFloat) -> some View { box(10, height).alignmentGuide(.firstTextBaseline) { _ in 5 }.alignmentGuide(.lastTextBaseline) { _ in 5 } }
        passes(first: 15, last: 50) { Grid(verticalSpacing: 0) { GridRow { box(10, 30); line(10) }; GridRow { line(10); box(10, 40) } } }
        passes(first: 35, last: 35) { Grid(verticalSpacing: 0) { box(10, 30); line(10) } }
    }
    /// The first line of a control without a text is its top, and the last one its bottom. The text next to it counts too, if it goes further.
    @Test func throughControls() {
        func lines<V: View>(_ first: CGFloat, _ last: CGFloat, sourceLocation: SourceLocation = #_sourceLocation, @ViewBuilder _ view: () -> V) {
            let guides = reading(view).guides
            #expect(guides.count == 8 && abs((guides[6] ?? 99) - first) < 0.51 && abs((guides[7] ?? 99) - last) < 0.51 && guides[..<6].allSatisfy { $0 == nil }, "\(guides)", sourceLocation: sourceLocation)
        }
        func label(_ height: CGFloat) -> some View { box(20, height).alignmentGuide(.firstTextBaseline) { _ in 16 }.alignmentGuide(.lastTextBaseline) { $0.height - 4 } }
        lines(0, 28) { Toggle(isOn: .constant(true)) { label(20) } }
        lines(0, 28) { Toggle(isOn: .constant(true)) { label(20) }.labelsHidden() }
        lines(16, 60) { Toggle(isOn: .constant(true)) { label(64) } }
        lines(0, 32) { Stepper(value: .constant(1), in: 0...3) { label(20) } }
        lines(16, 60) { Stepper(value: .constant(1), in: 0...3) { label(64) } }
        lines(0, 31) { Slider(value: .constant(0.5)) }
        lines(0, 20) { ProgressView() }
    }

    /// The guide stays where it was written, whatever is around it.
    @Test func stackOfSurroundedViews() {
        let padded = Stage { VStack(alignment: .leading, spacing: 0) { Block("a", 100, 20); Block("b", 100, 20).alignmentGuide(.leading) { _ in -30 }.padding(10) } }
        expect(padded, "a", 80, 170, 100, 20)
        expect(padded, "b", 110, 200, 100, 20)
        let framed = Stage { HStack(alignment: .top, spacing: 0) { Block("a", 50, 40); Block("b", 50, 20).alignmentGuide(.top) { $0[.bottom] }.frame(width: 50, height: 60).fixedSize() } }
        expect(framed, "a", 100, 200, 50, 40)
        expect(framed, "b", 150, 180, 50, 20)
        // A guide in the middle moves the view for who looks at it, not for what only surrounds it.
        let middle = Stage { VStack(spacing: 0) { Block("a", 100, 20); Block("b", 40, 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.padding(10).layoutPriority(1).opacity(0.5) } }
        expect(middle, "a", 100, 170, 100, 20)
        expect(middle, "b", 150, 200, 40, 20)
    }
    /// The size of the view stays the same: what is around it must move all the same.
    @Test func guidesThatChange() async {
        let choice = Choice()
        let column = Stage { VStack(alignment: .leading, spacing: 0) { Block("a", 100, 20); Moving(choice: choice).padding(10).fixedSize() }.named("stack") }
        let line = Stage { HStack(alignment: .firstTextBaseline, spacing: 0) { Block("a", 50, 20); VStack { Moving(choice: choice) }.padding(1) } }
        let deep = Stage { ZStack(alignment: .leading) { Block("a", 100, 20); Appearing(choice: choice).padding(0).padding(0) }.named("z") }
        expect(column, "stack", 80, 170, 140, 60)
        expect(column, "b", 110, 200, 100, 20)
        expect(line, "a", 74, 182, 50, 20)
        expect(line, "b", 125, 197, 100, 20)
        expect(deep, "z", 100, 190, 100, 20)
        choice.isMoved = true
        await column.settle(); await line.settle(); await deep.settle()
        expect(column, "stack", 70, 170, 160, 60)
        expect(column, "b", 120, 200, 100, 20)
        expect(line, "a", 74, 190, 50, 20)
        expect(line, "b", 125, 190, 100, 20)
        expect(deep, "z", 85, 190, 130, 20)
        expect(deep, "b", 115, 190, 100, 20)
    }
    /// Without a line inside, a stack starts at the first view, and ends at the last one.
    @Test func stackOutsideOfItsGuides() {
        let after = Stage { VStack(alignment: .leading, spacing: 0) { Block("a", 100, 20).alignmentGuide(.leading) { _ in 200 }; Block("b", 100, 20).alignmentGuide(.leading) { _ in 200 } }.named("stack") }
        expect(after, "stack", 50, 180, 200, 40)
        expect(after, "a", 50, 180, 100, 20)
        let alone = Stage { VStack(alignment: .leading, spacing: 0) { Block("a", 100, 20).alignmentGuide(.leading) { _ in -30 } }.named("stack") }
        expect(alone, "stack", 100, 190, 100, 20)
        expect(alone, "a", 100, 190, 100, 20)
    }
    @Test func iconAboveAText() {
        // The line of the second view is the one of its text, not the bottom of its icon.
        let stage = Stage { HStack(alignment: .firstTextBaseline, spacing: 0) { VStack(spacing: 0) { Block("icon", 40, 20); Block("text", 40, 20).alignmentGuide(.firstTextBaseline) { _ in 12 } }; Block("side", 40, 20).alignmentGuide(.firstTextBaseline) { _ in 12 } } }
        expect(stage, "icon", 110, 180, 40, 20)
        expect(stage, "side", 150, 200, 40, 20)
    }

    /// It is as large as what its guides push apart.
    @Test func sizeOfAZStack() {
        let leading = Stage { ZStack(alignment: .leading) { Block("a", 100, 20); Block("b", 100, 20).alignmentGuide(.leading) { _ in -30 } }.named("z") }
        expect(leading, "z", 85, 190, 130, 20)
        expect(leading, "a", 85, 190, 100, 20)
        expect(leading, "b", 115, 190, 100, 20)
        let middle = Stage { ZStack { Block("a", 100, 20); Block("b", 20, 20).alignmentGuide(HorizontalAlignment.center) { _ in -60 } }.named("z") }
        expect(middle, "z", 85, 190, 130, 20)
        expect(middle, "b", 195, 190, 20, 20)
        let corner = Stage { ZStack(alignment: .topLeading) { Block("a", 100, 20); Block("b", 50, 20).alignmentGuide(.leading) { _ in -80 }.alignmentGuide(.top) { _ in 15 }.padding(0); Block("c", 10, 60) }.named("z") }
        expect(corner, "z", 85, 162.5, 130, 75)
        expect(corner, "a", 85, 177.5, 100, 20)
        expect(corner, "b", 165, 162.5, 50, 20)
        expect(corner, "c", 85, 177.5, 10, 60)
        let end = Stage { ZStack(alignment: .bottomTrailing) { Block("a", 100, 20); Block("b", 50, 60).alignmentGuide(.trailing) { $0[.leading] } }.named("z") }
        expect(end, "z", 75, 170, 150, 60)
        expect(end, "b", 175, 170, 50, 60)
        // A guide of another line changes nothing.
        expect(Stage { ZStack { Block("a", 100, 20); Block("b", 100, 20).alignmentGuide(.leading) { _ in -30 } }.named("z") }, "z", 100, 190, 100, 20)
        // All moved in the same way: as if they were not.
        let both = Stage { ZStack(alignment: .leading) { Block("a", 100, 20).alignmentGuide(.leading) { _ in -30 }; Block("b", 100, 20).alignmentGuide(.leading) { _ in -50 } }.named("z") }
        expect(both, "z", 90, 190, 120, 20)
        expect(both, "a", 90, 190, 100, 20)
        expect(both, "b", 110, 190, 100, 20)
    }
    @Test func zStackThatFillsItsPlace() {
        let stage = Stage { ZStack(alignment: .leading) { Block("a"); Block("b", 100, 20).alignmentGuide(.leading) { _ in -30 } }.frame(width: 200, height: 50) }
        expect(stage, "a", 50, 175, 200, 50)
        expect(stage, "b", 80, 190, 100, 20)
    }
    @Test func zStackOnALineOfText() {
        let line = Alignment(horizontal: .center, vertical: .firstTextBaseline)
        let stage = Stage { ZStack(alignment: line) { Block("a", 40, 47).alignmentGuide(.firstTextBaseline) { _ in 39 }; Block("b", 10, 13).alignmentGuide(.firstTextBaseline) { _ in 10 }; Block("c", 40, 20) }.named("z") }
        expect(stage, "z", 130, 176.5, 40, 47)
        expect(stage, "b", 145, 205.5, 10, 13)
        expect(stage, "c", 130, 195.5, 40, 20)
    }

    /// What is added to a view lines up with the guides of that view.
    @Test func layers() {
        let marked = Stage { marked().named("view").overlay(alignment: .topLeading) { Block("over", 10, 10) }.background(alignment: .bottomTrailing) { Block("back", 10, 10) } }
        expect(marked, "view", 130, 190, 40, 20)
        expect(marked, "over", 137, 193, 10, 10)
        expect(marked, "back", 151, 200, 10, 10)
        let both = Stage { Block("view", 40, 20).overlay(alignment: .topLeading) { Block("over", 10, 10).alignmentGuide(.leading) { _ in 4 }.padding(1) } }
        expect(both, "over", 126, 191, 10, 10)
        let line = Alignment(horizontal: .center, vertical: .firstTextBaseline)
        let text = Stage { Block("view", 40, 47).alignmentGuide(.firstTextBaseline) { _ in 39 }.overlay(alignment: line) { Block("over", 6, 13).alignmentGuide(.firstTextBaseline) { _ in 10 } } }
        expect(text, "over", 147, 205.5, 6, 13)
        expect(Stage { Block("view", 40, 20).overlay(alignment: line) { Block("over", 10, 10) } }, "over", 145, 200, 10, 10)
    }
    /// Several views added at once are centered on each other, then placed together.
    @Test func layersOfSeveralViews() {
        let stage = Stage { Block("view", 100, 60).overlay(alignment: .bottomTrailing) { Block("a", 10, 10); Block("b", 30, 20) }.background(alignment: .topLeading) { Block("c", 10, 10); Block("d", 30, 20) } }
        expect(stage, "a", 180, 215, 10, 10)
        expect(stage, "b", 170, 210, 30, 20)
        expect(stage, "c", 110, 175, 10, 10)
        expect(stage, "d", 100, 170, 30, 20)
    }
    /// A frame has no text: its own line is its bottom.
    @Test func framesOnALineOfText() {
        let line = Alignment(horizontal: .center, vertical: .firstTextBaseline)
        let fixed = Stage { Block("text", 30, 16).alignmentGuide(.firstTextBaseline) { _ in 13 }.frame(width: 100, height: 60, alignment: line) }
        expect(fixed, "text", 135, 217, 30, 16)
        let flexible = Stage { Block("text", 30, 16).alignmentGuide(.firstTextBaseline) { _ in 13 }.frame(maxWidth: 100, maxHeight: 60, alignment: line) }
        expect(flexible, "text", 135, 217, 30, 16)
    }

    @Test func gridCells() {
        let stage = Stage { Grid(alignment: .topLeading, horizontalSpacing: 0, verticalSpacing: 0) {
            GridRow { Block("a", 40, 20); Block("b", 40, 20) }
            GridRow { Block("c", 40, 20).alignmentGuide(.leading) { _ in -10 }.padding(0); Block("d", 30, 10).alignmentGuide(.top) { _ in -5 } }
        } }
        expect(stage, "a", 110, 180, 40, 20)
        expect(stage, "c", 120, 200, 40, 20)
        expect(stage, "d", 150, 205, 30, 10)
        for alignment in [VerticalAlignment.firstTextBaseline, .lastTextBaseline] {
            let line = Stage { Grid(alignment: Alignment(horizontal: .leading, vertical: alignment), horizontalSpacing: 0, verticalSpacing: 0) { GridRow { Block("a", 40, 47).alignmentGuide(alignment) { _ in 39 }.alignmentGuide(.top) { _ in 9 }; Block("b", 20, 20) } } }
            expect(line, "a", 120, 176.5, 40, 47)
            expect(line, "b", 160, 195.5, 20, 20)
        }
    }
    /// The cells share a line, and the one that goes the lowest ends with the row: another one can stick out of the top.
    @Test func gridRowOnALineOfText() {
        func row(_ a: (CGFloat, CGFloat), _ b: (CGFloat, CGFloat)) -> Stage {
            Stage { Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 0, verticalSpacing: 0) { GridRow {
                Block("a", 40, a.0).alignmentGuide(.firstTextBaseline) { _ in a.1 }
                Block("b", 20, b.0).alignmentGuide(.firstTextBaseline) { _ in b.1 }
            } }.named("grid") }
        }
        let tall = row((47, 39), (60, 5))
        expect(tall, "grid", 120, 170, 60, 60)
        expect(tall, "a", 120, 136, 40, 47)
        expect(tall, "b", 160, 170, 20, 60)
        let low = row((50, 40), (46, 10))
        expect(low, "grid", 120, 175, 60, 50)
        expect(low, "a", 120, 149, 40, 50)
        expect(low, "b", 160, 179, 20, 46)
    }
    /// These place their content without asking for its guides.
    @Test func placedWithoutGuides() {
        let tiles = Stage { LazyVGrid(columns: [GridItem(.fixed(100), alignment: .leading)], spacing: 0) { Block("a", 40, 20); Block("b", 40, 20).alignmentGuide(.leading) { _ in -10 } } }
        expect(tiles, "a", 100, 180, 40, 20)
        expect(tiles, "b", 100, 200, 40, 20)
        let reader = Stage { GeometryReader { _ in Block("a", 40, 20).alignmentGuide(.leading) { _ in -10 }.alignmentGuide(.top) { _ in -10 } } }
        expect(reader, "a", 0, 0, 40, 20)
        let fits = Stage { VStack(alignment: .leading, spacing: 0) { Block("wide", 100, 20); ViewThatFits { Block("a", 40, 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 } } } }
        expect(fits, "a", 100, 200, 40, 20)
    }
    /// Neither do a page and a list.
    @Test func pageAndRows() {
        let page = Stage { Block("a", 40, 20).alignmentGuide(HorizontalAlignment.center) { _ in 0 }.alignmentGuide(VerticalAlignment.center) { _ in 0 } }
        expect(page, "a", 130, 190, 40, 20)
        let list = Stage { List { Block("a", 40, 22); Block("b", 40, 22).alignmentGuide(.leading) { _ in -30 }; Block("c", 40, 22).alignmentGuide(VerticalAlignment.center) { _ in 0 } } }
        expect(list, "a", 36, 50, 40, 22)
        expect(list, "b", 36, 102, 40, 22)
        expect(list, "c", 36, 154, 40, 22)
    }
}
