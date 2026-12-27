import SwiftUI
import Testing

/// What can be checked without a screen, or almost: small types, and the less common ways to write the others.
@MainActor @Suite struct ValueTests {
    @Test func angles() {
        #expect(abs((Angle.degrees(90) - .degrees(30)).degrees - 60) < 0.0001 && abs((Angle.degrees(30) * 2).degrees - 60) < 0.0001 && abs((-Angle.radians(1)).radians + 1) < 0.0001)
    }
    @Test func pathsMadeOfOthers() {
        var path = Path()
        path.addRects([CGRect(x: 0, y: 0, width: 10, height: 10), CGRect(x: 20, y: 0, width: 10, height: 10)])
        #expect(path.boundingRect == CGRect(x: 0, y: 0, width: 30, height: 10) && path.contains(CGPoint(x: 5, y: 5)) && !path.contains(CGPoint(x: 15, y: 5)))
        // Closed: back to where the last rectangle started.
        #expect(path.currentPoint == CGPoint(x: 20, y: 0) && Path().currentPoint == nil)
        var other = Path()
        other.addPath(path, transform: CGAffineTransform(translationX: 0, y: 100))
        #expect(other.boundingRect == CGRect(x: 0, y: 100, width: 30, height: 10))
        other.addPath(path)
        #expect(other.boundingRect == CGRect(x: 0, y: 0, width: 30, height: 110))
        var count = 0
        path.forEach { _ in count += 1 }
        #expect(count >= 8)
        #expect(Path(path.cgPath).boundingRect == path.boundingRect)
        let rounded = Path(roundedRect: CGRect(x: 0, y: 0, width: 40, height: 40), cornerSize: CGSize(width: 10, height: 10))
        #expect(rounded.contains(CGPoint(x: 20, y: 1)) && !rounded.contains(CGPoint(x: 1, y: 1)))
    }
    /// The numbers were read on an iPhone: Apple mixes colors as the eye sees them.
    @available(iOS 18, macOS 15, *) @Test func mixedColors() {
        func numbers(_ color: Color) -> [Double] { let c = color.resolve(in: EnvironmentValues()); return [c.red, c.green, c.blue].map { Double($0) * 255 } + [Double(c.opacity)] }
        func isClose(_ color: Color, _ wanted: [Double]) -> Bool { zip(numbers(color), wanted + [1]).allSatisfy { abs($0 - $1) < 1.5 } && abs(numbers(color)[3] - (wanted.count > 3 ? wanted[3] : 1)) < 0.005 }
        let red = Color(red: 1, green: 56.0 / 255, blue: 60.0 / 255), blue = Color(red: 0, green: 136.0 / 255, blue: 1), yellow = Color(red: 1, green: 0.8, blue: 0)
        #expect(isClose(red.mix(with: blue, by: 0.25), [215.3, 99.8, 120.7]) && isClose(red.mix(with: blue, by: 0.5), [171.6, 120.9, 168]) && isClose(red.mix(with: blue, by: 0.75), [118.7, 132.1, 212]))
        #expect(isClose(Color.black.mix(with: .white, by: 0.25), [33.5, 33.5, 33.5]) && isClose(Color.black.mix(with: .white, by: 0.5), [99.1, 99.1, 99.1]) && isClose(Color.black.mix(with: .white, by: 0.75), [173.7, 173.7, 173.7]))
        #expect(isClose(yellow.mix(with: blue, by: 0.5), [152.7, 179.7, 179.8]))
        // The more a color can be seen, the more it counts.
        #expect(isClose(red.opacity(0.4).mix(with: blue, by: 0.5), [127.2, 131, 205.8, 0.7]) && isClose(red.mix(with: .clear, by: 0.5), [255, 56, 60, 0.5]))
        #expect(isClose(red.mix(with: blue, by: 0.5, in: .device), [127.5, 96, 157.5]) && isClose(red.mix(with: blue, by: 0.5, in: .perceptual), [171.6, 120.9, 168]))
        #expect(isClose(red.mix(with: blue, by: 1.2), [-95.7, 134.3, 289.2]) && isClose(red.mix(with: blue, by: -0.2, in: .device), [306, 40, 21]))
    }
    @Test func sizesTransformed() { #expect(CGSize(width: 10, height: 20).applying(CGAffineTransform(scaleX: 2, y: 3)) == CGSize(width: 20, height: 60)) }
    @Test func animatedPairs() {
        #expect(AnimatablePair<CGFloat, CGFloat>.zero == AnimatablePair(0, 0))
        var nothing = EmptyAnimatableData.zero + EmptyAnimatableData() - EmptyAnimatableData()
        nothing.scale(by: 2)
        #expect(nothing == .zero)
    }
    @Test func notifications() async {
        let name = Notification.Name("salangane.test")
        let waiting = Task { @MainActor in for await notification in NotificationCenter.default.notifications(named: name) { return notification.object as? String }; return nil }
        // It only hears what is sent once it listens.
        for _ in 0..<50 where !waiting.isCancelled { NotificationCenter.default.post(name: name, object: "here"); try? await Task.sleep(for: .milliseconds(2)) }
        #expect(await waiting.value == "here")
    }

    // MARK: Values of a view

    @Observable @MainActor final class Counter { var count = 1 }
    private struct Values: View {
        @State private var first: Int
        @State private var nothing: String?
        @Bindable private var counter: Counter
        @Binding private var width: CGFloat
        @FocusState private var isFocused: Bool
        init(_ counter: Counter, _ width: Binding<CGFloat>) { _first = State(initialValue: 20); self.counter = counter; _width = Binding(projectedValue: width) }
        var body: some View {
            let height = $counter.count
            VStack { Color.red.frame(width: width, height: CGFloat(first * height.wrappedValue)).named(nothing ?? "none") }
                .onAppear { isFocused = false; $counter.wrappedValue.count = 2 }
        }
    }
    @Test func waysToKeepAValue() async {
        let stage = Stage { Values(Counter(), .constant(30)) }
        await stage.settle()
        expect(stage, "none", 135, 180, 30, 40)
    }
    @Test func taskWithoutAnID() async throws {
        struct Unusual: Equatable { let id: Int }
        let counter = Counter()
        let stage = Stage { VStack { Color.red.task { counter.count += 10 }; Color.blue.task(id: Unusual(id: 1)) { counter.count += 100 } } }
        for _ in 0..<100 where counter.count < 111 { await stage.settle(); try await Task.sleep(for: .milliseconds(5)) }
        #expect(counter.count == 111)
    }

    // MARK: Layouts

    private struct Measuring: Layout {
        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { let size = subviews[0].dimensions(in: .unspecified); return CGSize(width: size.width * 2, height: size.height * 2) }
        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(subviews[0].sizeThatFits(.unspecified))) }
    }
    @Test func layouts() {
        let stage = Stage { Measuring { Block("a", 20, 30) }.named("all") }
        expect(stage, "all", 130, 170, 40, 60)
        expect(stage, "a", 130, 170, 20, 30)
        let column = Stage { AnyLayout(VStackLayout(alignment: .leading, spacing: 5)) { Block("a", 20, 30); Block("b", 40, 30) } }
        expect(column, "a", 130, 167.5, 20, 30)
        expect(column, "b", 130, 202.5, 40, 30)
    }
    @Test func gridOnTheFirstLine() {
        let stage = Stage { Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 0) { GridRow { Text(verbatim: "A").named("a"); Text(verbatim: "A").padding(.top, 20).named("b") } } }
        #expect(abs((stage["a"]?.minY ?? 0) - (stage["b"]?.minY ?? 99) - 20) < 0.51)
    }
    @Test func nothingAtAll() {
        struct Nothing: View { var body: some View {} }
        let stage = Stage { HStack(spacing: 0) { Block("a", 20, 20); Nothing(); Block("b", 20, 20) } }
        expect(stage, "a", 130, 190, 20, 20)
        expect(stage, "b", 150, 190, 20, 20)
    }
    @Test func onlyOnRecentSystems() {
        struct Recent: View { var body: some View { if #available(iOS 17, *) { Block("a", 20, 20) } } }
        expect(Stage { Recent() }, "a", 140, 190, 20, 20)
    }
    @Test func safeAreaReadByAView() {
        func read<V: View>(_ around: (AnyView) -> V) -> EdgeInsets? {
            var seen: EdgeInsets?
            _ = Stage(safeArea: EdgeInsets(top: 30, leading: 0, bottom: 10, trailing: 0)) { around(AnyView(GeometryReader { space in let _ = seen = space.safeAreaInsets; Color.red })) }
            return seen
        }
        #expect(read { $0 } == EdgeInsets(top: 30, leading: 0, bottom: 10, trailing: 0))
        // Only the edges it touches.
        #expect(read { space in VStack(spacing: 0) { space; Color.blue.frame(height: 100) } } == EdgeInsets(top: 30, leading: 0, bottom: 0, trailing: 0))
        #expect(read { $0.frame(width: 50, height: 50) } == EdgeInsets())
        // Already on it: nothing is left to gain.
        #expect(read { $0.ignoresSafeArea() } == EdgeInsets())
    }
}
