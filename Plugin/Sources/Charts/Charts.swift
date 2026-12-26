import SwiftUI

// Only what a simple line chart needs: a line, points, a vertical rule and two axes.

public struct PlottableValue { let value: Double
    public static func value(_ label: LocalizedStringKey, _ value: Int) -> Self { Self(value: Double(value)) }
    public static func value(_ label: LocalizedStringKey, _ value: Double) -> Self { Self(value: value) } }
public enum InterpolationMethod { case linear, monotone }
public struct AnnotationOverflowResolution { public enum Target { case chart }; public enum Strategy { case automatic; case fit(to: Target) }
    let x: Strategy, y: Strategy; public init(x: Strategy = .automatic, y: Strategy = .automatic) { (self.x, self.y) = (x, y) } }

@MainActor public struct Mark: ChartContent {
    enum Kind { case line, point, rule }
    var kind: Kind, x: Double, y = 0.0
    var style = AnyShapeStyle(Color.white), stroke = StrokeStyle(lineWidth: 2), curve = InterpolationMethod.linear
    var symbol: AnyView?, note: AnyView?, isBelow = false, spacing: CGFloat = 4
    public var marks: [Mark] { [self] }
    func with(_ change: (inout Mark) -> Void) -> Mark { var copy = self; change(&copy); return copy }
    public func foregroundStyle(_ style: some ShapeStyle) -> Mark { with { $0.style = AnyShapeStyle(style) } }
    public func lineStyle(_ style: StrokeStyle) -> Mark { with { $0.stroke = style } }
    public func interpolationMethod(_ method: InterpolationMethod) -> Mark { with { $0.curve = method } }
    public func symbol<V: View>(@ViewBuilder _ content: () -> V) -> Mark { with { $0.symbol = AnyView(content()) } }
    public enum Position { case top, bottom }
    public func annotation<V: View>(position: Position = .top, spacing: CGFloat = 4, overflowResolution: AnnotationOverflowResolution? = nil, @ViewBuilder content: () -> V) -> Mark {
        with { $0.note = AnyView(content()); $0.isBelow = position == .bottom; $0.spacing = spacing }
    }
}
@MainActor public protocol ChartContent { var marks: [Mark] { get } }
@MainActor public func LineMark(x: PlottableValue, y: PlottableValue) -> Mark { Mark(kind: .line, x: x.value, y: y.value) }
@MainActor public func PointMark(x: PlottableValue, y: PlottableValue) -> Mark { Mark(kind: .point, x: x.value, y: y.value) }
@MainActor public func RuleMark(x: PlottableValue) -> Mark { Mark(kind: .rule, x: x.value) }
public struct Marks: ChartContent { public let marks: [Mark] }
extension ForEach: ChartContent where Content: ChartContent { public var marks: [Mark] { data.flatMap { content($0).marks } } }
@MainActor extension ForEach where Content: ChartContent, Data.Element: Identifiable, ID == Data.Element.ID {
    public init(_ data: Data, @ChartContentBuilder content: @escaping (Data.Element) -> Content) { self.init(plain: data, id: \.id, content: content) }
}
@MainActor extension ForEach where Content: ChartContent {
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ChartContentBuilder content: @escaping (Data.Element) -> Content) { self.init(plain: data, id: id, content: content) }
}
@MainActor @resultBuilder public enum ChartContentBuilder {
    public static func buildExpression<C: ChartContent>(_ c: C) -> C { c }
    public static func buildBlock<C: ChartContent>(_ c: C) -> C { c }
    public static func buildBlock(_ c: any ChartContent...) -> Marks { Marks(marks: c.flatMap(\.marks)) }
    public static func buildOptional(_ c: (any ChartContent)?) -> Marks { Marks(marks: c?.marks ?? []) }
}

// The axes.
public struct AxisValue { let number: Double
    public func `as`(_ type: Double.Type) -> Double? { number }
    public func `as`(_ type: Int.Type) -> Int? { Int(exactly: number) } }
@MainActor public struct AxisItem { var isLine: Bool, label: AnyView?, style = AnyShapeStyle(Color.white)
    public func foregroundStyle(_ style: some ShapeStyle) -> AxisItem { var copy = self; copy.style = AnyShapeStyle(style); return copy } }
@MainActor public func AxisGridLine() -> AxisItem { AxisItem(isLine: true, label: nil) }
@MainActor public func AxisValueLabel() -> AxisItem { AxisItem(isLine: false, label: nil) }
@MainActor public func AxisValueLabel<V: View>(anchor: UnitPoint? = nil, horizontalSpacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> AxisItem { AxisItem(isLine: false, label: AnyView(content())) }
@MainActor @resultBuilder public enum AxisItemBuilder {
    public static func buildExpression(_ i: AxisItem) -> [AxisItem] { [i] }
    public static func buildBlock(_ i: [AxisItem]...) -> [AxisItem] { i.flatMap { $0 } }
    public static func buildOptional(_ i: [AxisItem]?) -> [AxisItem] { i ?? [] }
}
@MainActor public struct AxisMarks {
    public enum Position { case leading, trailing, automatic }
    public struct Values: ExpressibleByArrayLiteral { var fixed: [Double]?, count = 8
        public init(arrayLiteral values: Double...) { fixed = values }
        public static func automatic(desiredCount: Int) -> Self { var v = Self(); v.fixed = nil; v.count = desiredCount; return v } }
    let position: Position, values: Values, content: (AxisValue) -> [AxisItem]
    public init(position: Position = .automatic, values: Values, @AxisItemBuilder content: @escaping (AxisValue) -> [AxisItem]) { (self.position, self.values, self.content) = (position, values, content) }
    func numbers(in domain: ClosedRange<Double>) -> [Double] {
        if let fixed = values.fixed { return fixed }
        let span = domain.upperBound - domain.lowerBound, count = Double(max(values.count, 1))
        let step = [1.0, 2, 5, 10, 20, 50, 100, 200, 500, 1_000].first { span / $0 <= count } ?? span
        return Array(stride(from: (domain.lowerBound / step).rounded(.up) * step, through: domain.upperBound, by: step))
    }
}
@MainActor @resultBuilder public enum AxisBuilder { public static func buildBlock(_ a: AxisMarks...) -> [AxisMarks] { a } }

@MainActor public struct Chart: View {
    let marks: [Mark]
    var x = 0.0...1.0, y = 0.0...1.0, xAxis: [AxisMarks] = [], yAxis: [AxisMarks] = [], label: AnyView?, selection: Binding<Int?>?
    public init(@ChartContentBuilder content: () -> any ChartContent) { marks = content().marks }
    func with(_ change: (inout Chart) -> Void) -> Chart { var copy = self; change(&copy); return copy }
    public func chartYScale(domain: ClosedRange<Int>) -> Chart { with { $0.y = Double(domain.lowerBound)...Double(domain.upperBound) } }
    public func chartXScale(domain: ClosedRange<Double>) -> Chart { with { $0.x = domain } }
    public func chartXAxis(@AxisBuilder content: () -> [AxisMarks]) -> Chart { with { $0.xAxis = content() } }
    public func chartYAxis(@AxisBuilder content: () -> [AxisMarks]) -> Chart { with { $0.yAxis = content() } }
    public enum LabelPosition { case bottom }
    public func chartXAxisLabel<V: View>(position: LabelPosition, alignment: Alignment, @ViewBuilder content: () -> V) -> Chart { with { $0.label = AnyView(content()) } }
    public func chartXSelection(value: Binding<Int?>) -> Chart { with { $0.selection = value } }

    private static let leading: CGFloat = 26, trailing: CGFloat = 40, foot: CGFloat = 22
    public var body: some View {
        VStack(spacing: 2) {
            GeometryReader { space in
                let plot = CGRect(x: Self.leading, y: 6, width: max(space.size.width - Self.leading - Self.trailing, 1), height: max(space.size.height - Self.foot - 6, 1))
                ZStack(alignment: .topLeading) {
                    axes(plot)
                    lines(plot)
                    ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                        if mark.kind == .point, let symbol = mark.symbol { symbol.position(point(mark, plot)) }
                    }
                    ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                        if let note = mark.note { note.fixedSize().modifier(Beside(point: mark.kind == .rule ? CGPoint(x: point(mark, plot).x, y: plot.minY) : point(mark, plot), below: mark.isBelow || mark.kind == .rule, gap: mark.kind == .rule ? 0 : mark.spacing + 7, plot: plot)) }
                    }
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { touch in
                    selection?.wrappedValue = Int((x.lowerBound + (touch.location.x - plot.minX) / plot.width * (x.upperBound - x.lowerBound)).rounded())
                }.onEnded { _ in selection?.wrappedValue = nil })
            }
            if let label { label }
        }
    }
    private func point(_ mark: Mark, _ plot: CGRect) -> CGPoint { CGPoint(x: across(mark.x, plot), y: up(mark.y, plot)) }
    private func across(_ value: Double, _ plot: CGRect) -> CGFloat { plot.minX + (value - x.lowerBound) / (x.upperBound - x.lowerBound) * plot.width }
    private func up(_ value: Double, _ plot: CGRect) -> CGFloat { plot.maxY - (value - y.lowerBound) / (y.upperBound - y.lowerBound) * plot.height }

    private struct Item: Identifiable { let id: String, view: AnyView, at: CGPoint }
    private func axes(_ plot: CGRect) -> some View {
        var items: [Item] = []
        for (rank, axis) in yAxis.enumerated() {
            for number in axis.numbers(in: y) {
                for (place, item) in axis.content(AxisValue(number: number)).enumerated() {
                    let id = "y\(rank)-\(number)-\(place)", height = up(number, plot)
                    if item.isLine { items.append(Item(id: id, view: AnyView(Rectangle().fill(item.style).frame(width: plot.width, height: 1)), at: CGPoint(x: plot.midX, y: height))) }
                    else { items.append(Item(id: id, view: text(item, number), at: CGPoint(x: axis.position == .trailing ? plot.maxX + Self.trailing / 2 : Self.leading / 2 - 3, y: height))) }
                }
            }
        }
        for axis in xAxis {
            for number in axis.numbers(in: x) {
                for (place, item) in axis.content(AxisValue(number: number)).enumerated() { items.append(Item(id: "x\(number)-\(place)", view: text(item, number), at: CGPoint(x: across(number, plot), y: plot.maxY + 13))) }
            }
        }
        return ForEach(items) { $0.view.fixedSize().position($0.at) }
    }
    private func text(_ item: AxisItem, _ number: Double) -> AnyView { AnyView(Group { if let label = item.label { label } else { Text(verbatim: "\(Int(number))") } }.font(.system(size: 12)).foregroundStyle(item.style)) }

    private func lines(_ plot: CGRect) -> some View {
        let line = marks.filter { $0.kind == .line }, rules = marks.filter { $0.kind == .rule }, points = line.map { point($0, plot) }
        return ZStack(alignment: .topLeading) {
            if let first = line.first { Self.curve(points, isSmooth: first.curve == .monotone).stroke(first.style, style: first.stroke) }
            ForEach(rules.indices, id: \.self) { i in Rectangle().fill(rules[i].style).frame(width: 1, height: plot.height).position(x: across(rules[i].x, plot), y: plot.midY) }
        }
    }
    /// The Fritsch-Carlson curve: it never rises above its points.
    private static func curve(_ p: [CGPoint], isSmooth: Bool) -> Path {
        var path = Path()
        guard let first = p.first else { return path }
        path.move(to: first)
        guard isSmooth, p.count > 2 else { p.dropFirst().forEach { path.addLine(to: $0) }; return path }
        let slopes = zip(p, p.dropFirst()).map { ($1.y - $0.y) / max($1.x - $0.x, 0.001) }
        let tangents = p.indices.map { i -> CGFloat in
            if i == 0 { return slopes[0] }
            if i == p.count - 1 { return slopes[i - 1] }
            let a = slopes[i - 1], b = slopes[i]
            return a * b <= 0 ? 0 : 2 * a * b / (a + b)
        }
        for i in 1..<p.count {
            let third = (p[i].x - p[i - 1].x) / 3
            path.addCurve(to: p[i], control1: CGPoint(x: p[i - 1].x + third, y: p[i - 1].y + tangents[i - 1] * third), control2: CGPoint(x: p[i].x - third, y: p[i].y - tangents[i] * third))
        }
        return path
    }
}
/// Places a label above or below a point, without leaving the chart.
private struct Beside: ViewModifier {
    let point: CGPoint, below: Bool, gap: CGFloat, plot: CGRect
    @State private var size = CGSize.zero
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGSize.self, of: { $0.size }) { size = $0 }
            .position(x: min(max(point.x, plot.minX + size.width / 2), max(plot.maxX - size.width / 2, plot.minX + size.width / 2)), y: point.y + (below ? gap + size.height / 2 : -gap - size.height / 2))
    }
}
