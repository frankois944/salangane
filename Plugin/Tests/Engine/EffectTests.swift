import CoreGraphics
import Foundation
import Testing
@testable import SwiftUI

@MainActor @Suite struct EffectTests {
    @Test func gradients() {
        let stops = Gradient(stops: [.init(color: .red, location: 0), .init(color: .blue, location: 1)])
        let bench = Bench { VStack { LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing); LinearGradient(gradient: stops, startPoint: .top, endPoint: .bottom); RadialGradient(colors: [.red, .blue], center: .center, startRadius: 0, endRadius: 50) } }
        #expect(bench.drawings.filter { if case .gradient = $0.kind { true } else { false } }.count == 3)
    }
    @Test func clipping() {
        let log = Log()
        let bench = Bench { VStack(spacing: 0) {
            Color.red.frame(width: 300, height: 300).onTapGesture { log("circle") }.frame(width: 100, height: 100).clipShape(Circle())
            Color.blue.frame(width: 300, height: 300).onTapGesture { log("square") }.frame(width: 100, height: 100).clipped()
        } }
        let red = bench.drawings.first { $0.kind.isFill(.red) }!, blue = bench.drawings.first { $0.kind.isFill(.blue) }!
        #expect(red.clip == CGRect(x: 150, y: 300, width: 100, height: 100) && blue.clip == CGRect(x: 150, y: 400, width: 100, height: 100))
        // The finger only reaches what is seen: not the corner of a circle.
        bench.tap(152, 302); #expect(log.words == [])
        bench.tap(200, 350); bench.tap(152, 402); #expect(log.words == ["circle", "square"])
    }
    @Test func shapesAndBorders() {
        let bench = Bench { VStack(spacing: 0) {
            Ellipse().inset(by: 10).fill(.red).frame(width: 100, height: 50)
            RoundedRectangle(cornerRadius: 10).inset(by: 5).fill(.blue).frame(width: 100, height: 50)
            Capsule().inset(by: 5).fill(.green).frame(width: 100, height: 50)
            Circle().fill(.yellow).strokeBorder(.black, lineWidth: 4).frame(width: 50, height: 50)
            Rectangle().fill(.orange).stroke(.black, lineWidth: 2).frame(width: 50, height: 50)
            AnyShape(Circle()).fill(.purple).frame(width: 60, height: 50)
            Rectangle().strokeBorder(.pink, style: StrokeStyle(lineWidth: 6, dash: [2])).frame(width: 60, height: 50)
        } }
        #expect(bench.shapes(.red)[0].size == CGSize(width: 80, height: 30) && bench.shapes(.blue)[0].size == CGSize(width: 90, height: 40) && bench.shapes(.green)[0].size == CGSize(width: 90, height: 40))
        #expect(bench.shapes(.purple)[0].size == CGSize(width: 50, height: 50))
        let strokes = bench.drawings.compactMap { drawing -> CGSize? in if case .stroke = drawing.kind { drawing.bounds.size } else { nil } }
        // The border goes inside, the outline is on the edge.
        #expect(strokes == [CGSize(width: 46, height: 46), CGSize(width: 50, height: 50), CGSize(width: 54, height: 44)])
        #expect(Bench { Text(verbatim: "a").background(.red, in: .rect(cornerRadius: 5)).background(.blue, in: .rect(topLeadingRadius: 4, bottomTrailingRadius: 2)) }.shapes(.red).count == 1)
        #expect(Bench { Text(verbatim: "a").background(Color.red).overlay(Color.blue.frame(width: 2, height: 2), alignment: .topLeading) }.shapes(.blue).count == 1)
    }
    @Test func eachLetterStyle() {
        FakeAndroid.install()
        func style(_ text: Text) -> (Int32, Int32, Int32) {
            let known = Set(FakeAndroid.texts.keys)
            _ = Bench { text }
            let run = FakeAndroid.texts.filter { !known.contains($0.key) }.values.first { $0.text == "Styled" }?.runs[0]
            return (run?.weight ?? -1, run?.style ?? -1, run?.color ?? -1)
        }
        let plain = Text(verbatim: "Styled").font(.system(size: 21))
        #expect(style(plain.bold()).0 == 700 && style(plain.italic()).1 & 1 == 1 && style(plain.monospacedDigit()).1 & 2 == 2 && style(plain.foregroundStyle(.red)).2 == Color.red.argb)
        #expect(style(Text(verbatim: "Styled").font(.system(size: 22).bold().italic().monospacedDigit())).1 & 3 == 3)
        #expect(style(Text(verbatim: "Styled").font(.system(size: 23, design: .serif))).1 & 8 == 8)
        // A font of the app has its own number, always the same.
        let first = style(Text(verbatim: "Styled").font(.custom("Mine", size: 24))).1 >> 8
        #expect(first > 0 && style(Text(verbatim: "Styled").font(.custom("Mine", fixedSize: 25))).1 >> 8 == first && style(Text(verbatim: "Styled").font(.custom("Other", size: 26))).1 >> 8 != first)
        // It keeps its own weight, until another one is asked for.
        #expect(style(Text(verbatim: "Styled").font(.custom("Mine", size: 28))).0 == 0 && style(Text(verbatim: "Styled").font(.custom("Mine", size: 29).weight(.regular))).0 == 400 && style(Text(verbatim: "Styled").font(.custom("Mine", fixedSize: 30)).bold()).0 == 700)
    }
    /// Kotlin needs the order of `bold()` and `italic()`, for a family that does not have both: on a font, the first one wins; on a text, the last one.
    @Test func boldAndItalicInOrder() {
        FakeAndroid.install()
        var size: CGFloat = 40
        /// `bold`: asked for by `bold()`, not by a weight. `italicFirst`: italic wins.
        func order(_ change: (Font) -> Font, _ then: (Text) -> Text = { $0 }) -> (bold: Bool, italicFirst: Bool)? {
            let known = Set(FakeAndroid.texts.keys)
            size += 1
            _ = Bench { then(Text(verbatim: "Ordered")).font(change(.custom("Mine", size: size))) }
            return FakeAndroid.texts.first { !known.contains($0.key) && $0.value.text == "Ordered" }.map { ($0.value.runs[0].style & 4 != 0, $0.value.runs[0].style & 16 != 0) }
        }
        #expect(order { $0 }! == (false, false) && order { $0.weight(.bold) }! == (false, false) && order { $0.italic() }! == (false, false))
        #expect(order { $0.bold() }! == (true, false) && order { $0.bold().italic() }! == (true, false) && order { $0.italic().bold() }! == (true, true))
        #expect(order { $0.italic().bold().weight(.light) }! == (false, false))
        #expect(order({ $0 }) { $0.bold() }! == (true, false) && order({ $0 }) { $0.bold().italic() }! == (true, true) && order({ $0 }) { $0.italic().bold() }! == (true, false))
        #expect(order({ $0 }) { $0.bold().italic(false) }! == (true, false) && order({ $0.bold() }) { $0.fontWeight(.light) }! == (false, false))
    }
    @Test func styleForAWholePage() {
        FakeAndroid.install()
        let known = Set(FakeAndroid.texts.keys)
        _ = Bench { VStack { Text(verbatim: "Page 1").bold(); Text(verbatim: "Page 2").fontWeight(.light); Text(verbatim: "Page 3") }.monospacedDigit().font(.system(size: 27)).foregroundStyle(.red, .blue) }
        let new = FakeAndroid.texts.filter { !known.contains($0.key) }.values
        #expect(new.first { $0.text == "Page 3" }.map { $0.runs[0].style & 2 == 2 && $0.runs[0].color == Color.red.argb } == true)
    }
    @Test func timer() {
        let bench = Bench { Text(Date.now.addingTimeInterval(-65), style: .timer) }
        #expect(bench.texts == ["1:05"])
    }
    @Test func smallerLetters() {
        // 20 letters of 10 points for 150 points: 0.75 is enough, and one line stays one line.
        let bench = Bench { Text(verbatim: "abcd efghi jklmn opq").font(.system(size: 20)).lineLimit(1).minimumScaleFactor(0.5).frame(width: 150) }
        let size = FakeAndroid.texts.values.filter { $0.text == "abcd efghi jklmn opq" }.map { $0.runs[0].size }
        #expect(bench.drawings.last!.bounds.width <= 150 && size.contains { $0 > 14 && $0 <= 15 })
        #expect(Bench { Text(verbatim: "a b c d").font(.system(size: 20)).lineLimit(1...2).frame(width: 20) }.drawings.last!.bounds.height == 48)
        #expect(Bench { Text(verbatim: "a b c d").font(.system(size: 20)).lineLimit(3, reservesSpace: true).frame(width: 20) }.drawings.last!.bounds.height == 72)
    }
    @Test func textSizeOfAPage() {
        struct Scaled: View { @ScaledMetric var side: CGFloat = 100; var body: some View { Color.red.frame(width: side, height: side) } }
        let bench = Bench { VStack { Scaled(); Scaled().dynamicTypeSize(.accessibility3); Scaled().dynamicTypeSize(.small ... .large) } }
        let sides = bench.shapes(.red).map(\.width)
        #expect(sides[0] == 100 && sides[1] > 150 && sides[2] == 100)
        #expect(DynamicTypeSize.accessibility1.isAccessibilitySize && !DynamicTypeSize.xxxLarge.isAccessibilitySize)
    }
    @Test func aPageChoosesItsTheme() {
        struct Themed: View { @Environment(\.colorScheme) private var scheme; var body: some View { Text(verbatim: "\(scheme)") } }
        #expect(Bench { Themed().preferredColorScheme(.dark) }.texts == ["dark"])
        #expect(Bench(isDark: true) { Themed().preferredColorScheme(.light) }.texts == ["light"])
        #expect(Bench(isDark: true) { Themed().preferredColorScheme(nil) }.texts == ["dark"])
        // A sheet has its own.
        #expect(Bench { Themed().sheet(isPresented: .constant(true)) { Themed().preferredColorScheme(.dark) } }.texts == ["light", "dark"])
    }
    @Test func marginsOfAScrollingPage() {
        let bench = Bench { ScrollView { Color.red.frame(height: 50) }.contentMargins(20) }
        #expect(bench.shapes(.red) == [CGRect(x: 20, y: 20, width: 360, height: 50)])
        #expect(Bench { ScrollView { Color.red.frame(height: 50) }.contentMargins(.horizontal, 30, for: .scrollContent) }.shapes(.red) == [CGRect(x: 30, y: 0, width: 340, height: 50)])
    }
    @Test func multiplied() { #expect(Bench { Color.red.blendMode(.multiply) }.shapes(.red).count == 1) }
    /// A canvas mixes its own colors, then goes on the page; a view is mixed with the page.
    @Test func mixedInACanvas() {
        func isApart(_ bench: Bench) -> Bool? { bench.drawings.last?.isApart }
        func canvas(_ mode: BlendMode) -> some View { Canvas { pen, size in pen.blendMode = mode; pen.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red)) } }
        #expect(isApart(Bench { canvas(.multiply) }) == true && isApart(Bench { canvas(.normal) }) == false)
        #expect(isApart(Bench { Color.red.blendMode(.multiply) }) == false)
        #expect(isApart(Bench { ZStack { canvas(.multiply); Color.blue } }) == false)
    }
    @Test func dividerIsAThinLine() {
        let line = Bench { VStack { Divider() } }.shapes(.divider)[0], upright = Bench { HStack { Divider() } }.shapes(.divider)[0]
        #expect(line.width == 400 && abs(line.height - 1.0 / 3) < 0.01)
        #expect(upright.height == 800)
        #expect(abs(upright.width - 1.0 / 3) < 0.01)
    }
    @Test func images() {
        let bench = Bench { Image(systemName: "star.fill").resizable().scaledToFit().frame(width: 60, height: 90).foregroundStyle(.red) }
        #expect(bench.shapes(.red)[0].width <= 60 && bench.shapes(.red)[0].width > 40)
        // Every symbol can be read, whatever the commands it is written with.
        for name in Symbols.drawings.keys { #expect(!Bench { Image(systemName: name) }.drawings.isEmpty, "\(name)") }
    }

    // MARK: Buttons

    @Test func buttonStyles() {
        let log = Log()
        let bench = Bench { VStack(spacing: 0) {
            Button("Filled") { log("filled") }.buttonStyle(.borderedProminent)
            Button("Gray") { log("gray") }.buttonStyle(.bordered)
            Button("Link") { log("link") }.buttonStyle(.borderless)
            Button("Off") { log("off") }.buttonStyle(.glassProminent).disabled(true)
        } }
        // Only the one that can be used is blue.
        #expect(bench.shapes(.blue).count == 1)
        for name in ["Filled", "Gray", "Link", "Off"] { bench.tap(name) }
        #expect(log.words == ["filled", "gray", "link"])
    }

    // MARK: Movements

    private struct Arriving: View {
        let transition: AnyTransition
        @State private var isThere = false
        var body: some View { VStack { if isThere { Color.red.frame(width: 100, height: 100).transition(transition) }; Color.blue.frame(width: 50, height: 50).onTapGesture { withAnimation(.linear(duration: 1)) { isThere.toggle() } } }.frame(height: 400) }
    }
    /// The block, right after it appeared.
    private func start(_ transition: AnyTransition) -> Drawing? {
        let bench = Bench { Arriving(transition: transition) }, place = bench.shapes(.blue)[0]
        bench.down(place.midX, place.midY); bench.up(place.midX, place.midY); bench.frame(after: 0.05)
        return bench.drawings.first { $0.kind.isFill(.red) }
    }
    @Test func transitions() {
        let fade = start(.opacity)!, x = fade.bounds.midX
        #expect(fade.opacity < 0.2)
        #expect(start(.move(edge: .leading))!.bounds.midX < x - 100 && start(.move(edge: .trailing))!.bounds.midX > x + 100)
        #expect(start(.move(edge: .top))!.bounds.midY < start(.move(edge: .bottom))!.bounds.midY - 200)
        #expect(start(.scale)!.bounds.width < 20 && start(.scale(scale: 0.5, anchor: .topLeading))!.bounds.width < 60)
        let both = start(.move(edge: .leading).combined(with: .scale(scale: 0.5)))!
        #expect(both.bounds.midX < x - 100 && both.bounds.width < 60)
    }
    @Test func bindingWithAnAnimation() {
        struct Sliding: View {
            @State private var isRight = false
            var body: some View { let moved = $isRight.animation(.linear(duration: 1)); Color.red.frame(width: 100, height: 100).offset(x: isRight ? 100 : 0).onTapGesture { moved.wrappedValue = true } }
        }
        let bench = Bench { Sliding() }
        bench.down(200, 400); bench.up(200, 400); bench.frame(after: 0.5)
        #expect(bench.goesOn && abs(bench.shapes(.red)[0].minX - 200) < 5)
    }
    @Test func springsWithAName() {
        #expect(Animation.snappy(duration: 0.4).progress(0.2) == Animation.spring(duration: 0.4, bounce: 0.15).progress(0.2))
        #expect(Animation.bouncy(duration: 0.4, extraBounce: 0.1).progress(0.2) == Animation.spring(duration: 0.4, bounce: 0.4).progress(0.2))
    }
    @Test func symbolsThatMove() {
        // They follow the real time, one jump every 1.6 seconds.
        func places(_ effect: SymbolEffect, isActive: Bool, frames: Int) -> Set<String> {
            let bench = Bench { Image(systemName: "star.fill").symbolEffect(effect, options: .repeat(.periodic(delay: 1)), isActive: isActive) }
            return Set((0..<frames).map { _ in Thread.sleep(forTimeInterval: 0.05); bench.frame(after: 0.05); return "\(bench.drawings.last!.bounds.minY) \(bench.drawings.last!.opacity)" })
        }
        #expect(places(.bounce.up, isActive: true, frames: 34).count > 3 && places(.pulse, isActive: true, frames: 8).count > 3)
        #expect(places(.pulse, isActive: false, frames: 4).count == 1)
    }

    // MARK: Canvas

    @Test func everythingACanvasDraws() {
        let bench = Bench { Canvas { context, size in
            var part = context
            part.clip(to: Path(CGRect(x: 0, y: 0, width: 50, height: 50)))
            part.addFilter(.blur(radius: 3))
            part.fill(Path(CGRect(x: 0, y: 0, width: 100, height: 100)), with: .color(.red))
            var hole = context
            hole.clip(to: Path(ellipseIn: CGRect(x: 0, y: 0, width: 20, height: 20)), options: .inverse)
            hole.concatenate(CGAffineTransform(translationX: 10, y: 20))
            hole.stroke(Path(CGRect(x: 0, y: 0, width: 10, height: 10)), with: .color(red: 0, green: 1, blue: 0), lineWidth: 3)
            context.drawLayer { layer in layer.opacity = 0.5; layer.rotate(by: .degrees(90)); layer.fill(Path(CGRect(x: 0, y: 0, width: 10, height: 30)), with: .color(.blue)) }
            context.draw(Text(verbatim: "at").font(.system(size: 10)), at: CGPoint(x: 100, y: 100))
            context.draw(Text(verbatim: "corner").font(.system(size: 10)), at: CGPoint(x: 100, y: 100), anchor: .topLeading)
            context.draw(Text(verbatim: "in a box").font(.system(size: 10)), in: CGRect(x: 200, y: 200, width: 20, height: 100))
            let resolved = context.resolve(Text(verbatim: "abcd").font(.system(size: 10)))
            #expect(resolved.measure(in: CGSize(width: 100, height: 100)) == CGSize(width: 20, height: 12))
        } }
        #expect(bench.drawings.first { $0.kind.isFill(.red) }?.clip == CGRect(x: 0, y: 0, width: 50, height: 50))
        #expect(bench.drawings.contains { if case .stroke(_, 3) = $0.kind { $0.bounds.origin == CGPoint(x: 10, y: 20) } else { false } })
        #expect(bench.drawings.contains { $0.bounds == CGRect(x: -30, y: 0, width: 30, height: 10) }, "\(bench.drawings.map(\.bounds))")
        #expect(bench.place("at")!.midX == 100 && bench.place("corner")!.origin == CGPoint(x: 100, y: 100) && bench.place("in a box")!.origin == CGPoint(x: 200, y: 200) && bench.place("in a box")!.height > 12)
    }
    @Test func timelines() {
        let bench = Bench { TimelineView(.periodic(from: .now, by: 0.5)) { _ in Color.red } }
        #expect(bench.shapes(.red).count == 1)
        #expect(Bench { TimelineView(.animation) { _ in Color.red } }.goesOn)
    }

    // MARK: The page

    @Test func thePageChangesItsSize() {
        let bench = Bench { Color.red.sheet(isPresented: .constant(true)) { Color.blue } }
        bench.host.resize(CGSize(width: 800, height: 400), safeArea: EdgeInsets(top: 20)); bench.rest()
        #expect(bench.shapes(.red)[0] == CGRect(x: 0, y: 0, width: 800, height: 400) || bench.shapes(.red)[0] == CGRect(x: 0, y: 20, width: 800, height: 380))
        #expect(bench.host.layers[0].frame.maxX <= 800 && bench.host.layers[0].frame.maxY <= 400)
        // The same size: nothing to do.
        bench.host.resize(CGSize(width: 800, height: 400), safeArea: EdgeInsets(top: 20)); bench.frame()
        #expect(!bench.goesOn)
        bench.host.catchUp(); bench.frame()
        #expect(bench.shapes(.red).count == 1)
    }
    @Test func sizesOfASheet() {
        func frame<S: PresentationSizing>(_ sizing: S) -> CGSize { Bench(CGSize(width: 1000, height: 1200)) { Color.red.sheet(isPresented: .constant(true)) { Color.blue.frame(width: 300, height: 200).presentationSizing(sizing).presentationBackground(.green) } }.host.layers[0].frame.size }
        #expect(frame(.fitted) == CGSize(width: 300, height: 200) && frame(.form).width < frame(.page).width)
    }
    @Test func layersForAnItem() {
        struct Thing: Identifiable { let id: Int }
        struct Items: View {
            let isCover: Bool
            @State private var item: Thing?
            var body: some View {
                let button = Button("Go") { item = Thing(id: 3) }
                if isCover { button.fullScreenCover(item: $item) { thing in Button(String("thing \(thing.id)")) { item = nil } } } else { button.popover(item: $item) { thing in Button(String("thing \(thing.id)")) { item = nil } } }
            }
        }
        for isCover in [true, false] {
            let bench = Bench { Items(isCover: isCover) }
            bench.tap("Go"); #expect(bench.shows("thing 3"))
            bench.tap("thing 3"); #expect(!bench.shows("thing 3") && bench.shows("Go"))
        }
    }
    @Test func aSettingKeptByTheApp() async {
        enum Choice: String { case one, two }
        struct Kept: View {
            @AppStorage("test.choice") private var choice = Choice.one
            var body: some View { VStack { Button(choice.rawValue) { choice = .two }; Other(choice: $choice) } }
            struct Other: View { @Binding var choice: Choice; var body: some View { Button(String("back")) { choice = .one } } }
        }
        SavedDefaults.standard.removeObject(forKey: "test.choice")
        let bench = Bench { Kept() }
        bench.tap("one")
        #expect(bench.shows("two") && SavedDefaults.standard.string(forKey: "test.choice") == "two")
        #expect(Bench { Kept() }.shows("two"))
        bench.tap("back")
        #expect(bench.shows("one") && SavedDefaults.standard.dictionaryRepresentation()["test.choice"] as? String == "one")
        SavedDefaults.standard.removeObject(forKey: "test.choice")
    }
    @Test func whatIsVisibleOfAScrollingPage() {
        var seen: CGRect?, outside: CGRect? = .zero
        let bench = Bench { ScrollView { VStack(spacing: 0) { Color.red.frame(height: 100); GeometryReader { space in let _ = seen = space.bounds(of: .scrollView); Color.blue }.frame(height: 2_000) } } }
        #expect(seen == CGRect(x: 0, y: -100, width: 400, height: 800) && bench.shapes(.red).count == 1)
        _ = Bench { GeometryReader { space in let _ = outside = space.bounds(of: .scrollView); Color.red } }
        #expect(outside == nil)
    }
}

/// What is left of the engine.
@MainActor @Suite struct RemainingTests {
    @Test func whereADragWouldEnd() {
        var end: CGPoint?, distance: CGSize?
        let bench = Bench { Color.red.gesture(DragGesture().onEnded { end = $0.predictedEndLocation; distance = $0.predictedEndTranslation }) }
        bench.drag(from: CGPoint(x: 100, y: 100), to: CGPoint(x: 200, y: 100))
        #expect(end!.x > 200 && distance!.width > 100 && end!.y == 100)
    }
    @Test func textsNoLongerShownAreForgotten() {
        var forgotten = 0
        SwiftUI.Platform.shared.forgetText = { _ in forgotten += 1 }
        let bench = Bench { VStack { ForEach(0..<700) { Text(verbatim: "forgotten \($0)") } } }
        bench.host.catchUp()
        let other = Bench { Text(verbatim: "kept") }
        for _ in 0..<700 { other.host.catchUp(); other.frame() }
        #expect(forgotten >= 700 && other.shows("kept"))
        SwiftUI.Platform.shared.forgetText = { _ in }
    }
    @Test func savedValues() {
        let settings = SavedDefaults.standard
        settings.register(defaults: ["test.base": 3])
        settings.set(Data([1, 2]), forKey: "test.data"); settings.set(["a": 1], forKey: "test.dictionary")
        #expect(settings.data(forKey: "test.data") == Data([1, 2]) && settings.dictionary(forKey: "test.dictionary")?["a"] as? Int == 1 && settings.integer(forKey: "test.base") == 3)
        settings.removeObject(forKey: "test.data"); settings.removeObject(forKey: "test.dictionary")
        #expect(settings.data(forKey: "test.data") == nil)
    }
    @Test func folders() {
        #expect(URL.applicationSupportDirectory.lastPathComponent == "app" && URL.documentsDirectory.lastPathComponent == "documents" && URL.cachesDirectory == Folders.cache)
    }
    @Test func linesOfControls() {
        // Their text is on the line of the text next to them.
        let bench = Bench { HStack(alignment: .firstTextBaseline) { Text(verbatim: "a"); Picker("p", selection: .constant(1)) { Text(verbatim: "One").tag(1) }.pickerStyle(.menu).labelsHidden(); TextField("Hint", text: .constant("")) } }
        #expect(bench.shows("One") && abs(bench.place("One")!.minY - bench.place("a")!.minY) < 1 && abs(bench.place("Hint")!.minY - bench.place("a")!.minY) < 4)
    }
    @Test func tagsThroughOtherViews() {
        var chosen = 1
        let bench = Bench { Picker("p", selection: Binding(get: { chosen }, set: { chosen = $0 })) { Text(verbatim: "One").tag(1).background(Color.clear); Text(verbatim: "Two").tag(2).padding(2) }.pickerStyle(.segmented) }
        bench.tap("Two")
        #expect(chosen == 2)
    }
    @Test func fingersThroughTheVersionThatFits() {
        let log = Log(), bench = Bench { ViewThatFits { Color.red.frame(width: 900, height: 10); Color.blue.frame(width: 100, height: 100).onTapGesture { log("tap") } } }
        bench.tap(200, 400)
        #expect(log.words == ["tap"])
    }
    @Test func otherStyles() {
        let bench = Bench { VStack { Rectangle().fill(.brown); Rectangle().fill(.gray); Rectangle().fill(.tertiary); Rectangle().fill(.clear); UnevenRoundedRectangle(topLeadingRadius: 5).inset(by: 10).fill(.pink); Text(verbatim: "a").shadow(radius: 3).background(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)) } }
        #expect(bench.shapes(.brown).count == 1 && bench.shapes(.gray).count == 1 && bench.shapes(.pink)[0].width == 380)
    }
    @Test func boldForSeveralTexts() {
        let known = Set(FakeAndroid.texts.keys)
        let bench = Bench { VStack { VStack { Text(verbatim: "Bold 1") }.bold(); VStack { Text(verbatim: "Bold 2") }.fontWeight(.light) }.background(.red) }
        let new = FakeAndroid.texts.filter { !known.contains($0.key) }.values
        #expect(new.first { $0.text == "Bold 1" }?.runs[0].weight == 700 && new.first { $0.text == "Bold 2" }?.runs[0].weight == 300 && bench.shapes(.red).count == 1)
    }
    @Test func otherWaysToWriteAPhrase() {
        struct Fruit: CustomStringConvertible { let description = "plum" }
        #expect(Bench { Text("one \(Fruit())") }.texts == ["one plum"])
        #expect(Bench { Text(LocalizedStringKey(String("two"))) }.texts == ["two"])
        #expect(Bench { Text(verbatim: "a").background(HierarchicalShapeStyle.tertiary) }.shows("a"))
    }
    @Test func tapOnACanvas() {
        let log = Log(), bench = Bench { Canvas { _, _ in }.onTapGesture { log("tap") } }
        bench.tap(200, 400)
        #expect(log.words == ["tap"])
    }
    @Test func aTextTooLongEvenSmaller() {
        let bench = Bench { Text(verbatim: "too long for that").font(.system(size: 20)).lineLimit(1).minimumScaleFactor(0.9).frame(width: 40).fixedSize(horizontal: false, vertical: true) }
        #expect(bench.drawings.last!.bounds.height <= 24)
    }
}

@MainActor @Suite struct UIKitVariantTests {
    private final class Board: UIView {
        var log: Log?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesBegan(touches, with: event); log?("began \(Int(touches.first!.location(in: self).y))") }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesMoved(touches, with: event); log?("moved") }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesEnded(touches, with: event); log?("ended") }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { super.touchesCancelled(touches, with: event); log?("cancelled") }
    }
    private struct Boards: UIViewRepresentable {
        let log: Log, fingers: Int
        func makeUIView(context: Context) -> Board { let view = Board(); view.log = log; view.isMultipleTouchEnabled = true; return view }
        func updateUIView(_ view: Board, context: Context) { (view.superview as? UIScrollView)?.panGestureRecognizer.minimumNumberOfTouches = fingers }
    }
    @Test func aBoardInAScrollingPage() {
        let log = Log(), bench = Bench { ScrollView { VStack(spacing: 0) { Color.red.frame(height: 100); Boards(log: log, fingers: 2).frame(height: 600); Color.blue.frame(height: 2_000) } } }
        // One finger draws, and the page stays.
        bench.drag(from: CGPoint(x: 200, y: 400), to: CGPoint(x: 200, y: 300))
        #expect(log.words.first == "began 300" && log.words.last == "ended" && log.words.contains("moved") && bench.shapes(.red)[0].minY == 0)
        // Two fingers move the page: the board gives them back.
        log.words = []
        bench.down(100, 500); bench.down(200, 500, id: 1)
        for step in 1...10 { bench.move(100, 500 - CGFloat(step) * 10); bench.move(200, 500 - CGFloat(step) * 10, id: 1) }
        #expect(bench.shapes(.red).isEmpty || bench.shapes(.red)[0].minY < 0)
        #expect(log.words.contains("cancelled") && !log.words.contains("ended"))
        bench.up(100, 400); bench.up(200, 400, id: 1)
    }
    @Test func viewsAndColors() {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        #expect(UIColor(Color(red: 0.1, green: 0.2, blue: 0.3, opacity: 0.4)).getRed(&red, green: &green, blue: &blue, alpha: &alpha))
        #expect([red, green, blue, alpha] == [0.1, 0.2, 0.3, 0.4] && UIColor(.red).cgColor == .red)
        let view = UIView()
        #expect(view.bounds == .zero && view.window == nil && view.superview == nil && UIView(coder: NSCoder()) != nil && UIScrollView(coder: NSCoder()) == nil)
        #expect(UIEvent().coalescedTouches(for: UITouch()) == nil && UITouch() != UITouch())
        CATransaction.begin(); CATransaction.setDisableActions(true); CATransaction.commit()
    }
    @Test func whatTheSystemIsAskedFor() {
        FakeAndroid.install()
        var shared: [URL] = [], isAwake = false
        SwiftUI.Platform.shared.share = { shared = $0 }
        SwiftUI.Platform.shared.keepAwake = { isAwake = $0 }
        let file = URL(filePath: "/a.txt"), page = UIWindow.main.rootViewController!
        page.present(UIActivityViewController(activityItems: [file, "text"], applicationActivities: nil), animated: true)
        UIApplication.shared.isIdleTimerDisabled = true
        #expect(shared == [file] && isAwake && page.presentedViewController == nil && !page.isBeingDismissed && page.popoverPresentationController == nil)
        UIApplication.shared.isIdleTimerDisabled = false
        #expect(!isAwake)
    }
}

extension Drawing.Kind { func isFill(_ color: Color) -> Bool { if case .fill(let argb) = self { argb == color.argb } else { false } } }
