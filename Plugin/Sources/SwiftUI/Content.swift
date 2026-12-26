import CoreGraphics

// What can be seen: texts, images, shapes, drawings.

public enum TextAlignment: Int, Sendable { case leading, center, trailing }

extension LocalizedStringKey.StringInterpolation {
    public mutating func appendInterpolation(_ value: Text) { appendInterpolation(value.plain) }
}

public struct Text: Equatable, Sendable {
    struct Run: Equatable, Sendable { var text: String, font: Font? = nil, color: Color? = nil, weight: Int32? = nil, isItalic = false, hasFixedDigits = false }
    var runs: [Run]
    /// A counter that advances by itself since this date.
    var timer: Date?

    init(plain: String) { runs = [Run(text: plain)] }
    public init(_ key: LocalizedStringKey, tableName: String? = nil, bundle: AppBundle? = nil, comment: StaticString? = nil) { self.init(plain: key.text(table: tableName)) }
    @_disfavoredOverload public init(_ resource: LocalizedStringResource) { self.init(plain: String(localized: resource)) }
    @_disfavoredOverload public init(_ text: some StringProtocol) { self.init(plain: String(text)) }
    public init(verbatim: String) { self.init(plain: verbatim) }
    public init<F: FormatStyle>(_ value: F.FormatInput, format: F) where F.FormatInput: Equatable, F.FormatOutput == String { self.init(plain: format.locale(Catalog.locale).format(value)) }
    public struct DateStyle: Sendable { public static let timer = DateStyle() }
    public init(_ date: Date, style: DateStyle) { self.init(plain: ""); timer = date }
    var plain: String { runs.map(\.text).joined() }

    private func each(_ change: (inout Run) -> Void) -> Text { var text = self; for i in text.runs.indices { change(&text.runs[i]) }; return text }
    public func font(_ font: Font?) -> Text { each { $0.font = $0.font ?? font } }
    public func fontWeight(_ weight: Font.Weight?) -> Text { each { $0.weight = $0.weight ?? weight?.number } }
    public func bold(_ isActive: Bool = true) -> Text { isActive ? fontWeight(.bold) : self }
    public func italic(_ isActive: Bool = true) -> Text { each { $0.isItalic = isActive } }
    public func monospacedDigit() -> Text { each { $0.hasFixedDigits = true } }
    public func foregroundStyle(_ color: Color) -> Text { each { $0.color = $0.color ?? color } }
    public static func + (a: Text, b: Text) -> Text { var text = a; text.runs += b.runs; return text }

    @MainActor func resolved(_ env: EnvironmentValues, scale: CGFloat = 1) -> [Platform.TextRun] {
        let base = env.font ?? .body
        var runs = runs
        if let timer {
            let seconds = max(Int(Date.now.timeIntervalSince(timer)), 0)
            runs[0].text = String(format: "%d:%02d", seconds / 60, seconds % 60)
        }
        return runs.map { run in
            let font = run.font ?? base
            let style: Int32 = (font.isItalic || run.isItalic ? 1 : 0) | (font.hasFixedDigits || run.hasFixedDigits || env.hasFixedDigits ? 2 : 0) | (font.isSerif ? 8 : 0) | (font.family.map(Platform.shared.fontID) ?? 0) << 8
            return Platform.TextRun(text: run.text, size: font.size * (font.isScaled ? env.textScale : 1) * scale, weight: run.weight ?? font.weightNumber, style: style,
                                    color: (run.color ?? env.foreground?.color ?? .primary).resolved(in: env).argb)
        }
    }
}
extension Text: Primitive {
    public static func _update(_ node: Node, _ view: Text) {
        let box = node.box as? TextBox ?? TextBox(node)
        node.box = box
        box.text = view
        if view.timer != nil { node.refresh = { _ in box.forget() }; node.host.tick(node, every: 1) }
    }
}

/// The texts already measured. A text unused for a long time is forgotten, here and by Android.
@MainActor enum TextCache {
    struct Key: Hashable { let runs: [Platform.TextRun], width: Int, lines: Int, alignment: Int }
    private struct Entry { let measure: Platform.TextMeasure; var used: Int }
    private static var known: [Key: Entry] = [:]
    private static var count = 0

    static func measure(_ key: Key) -> Platform.TextMeasure {
        if let entry = known[key] { known[key]!.used = count; return entry.measure }
        let measure = Platform.shared.measureText(key.runs, key.width < 0 ? .infinity : CGFloat(key.width) / 4, key.lines, key.alignment)
        known[key] = Entry(measure: measure, used: count)
        return measure
    }
    static func nextImage() {
        count += 1
        guard count % 300 == 0, known.count > 600 else { return }
        for (key, entry) in known where count - entry.used > 300 { Platform.shared.forgetText(entry.measure.id); known[key] = nil }
    }
}

final class TextBox: Box {
    var text = Text(plain: "")
    private var shown: (TextCache.Key, CGFloat)?

    private func key(_ scale: CGFloat, _ width: CGFloat?, _ lines: Int) -> TextCache.Key {
        let runs = text.resolved(env, scale: scale), free = TextCache.Key(runs: runs, width: -1, lines: 0, alignment: env.textAlignment.rawValue)
        let whole = TextCache.measure(free)
        guard let width, width < whole.width - 0.01 else { return free }
        return TextCache.Key(runs: runs, width: Int(max(width, 1) * 4), lines: lines, alignment: env.textAlignment.rawValue)
    }
    /// The text at its size, otherwise shrunk until it fits, otherwise truncated.
    private func fit(_ p: ProposedViewSize) -> TextCache.Key {
        let limit = env.lineLimit ?? 0, height = p.height.flatMap { $0.isFinite ? $0 : nil }
        func fits(_ m: Platform.TextMeasure) -> Bool { !m.isCut && m.width <= (p.width ?? .infinity) + 0.5 && m.height <= (height ?? .infinity) + 0.5 }
        let full = key(1, p.width, limit), measure = TextCache.measure(full)
        if fits(measure) { return full }
        let smallest = env.minimumScale
        if smallest < 0.999 {
            var low = smallest, high: CGFloat = 1, best = key(smallest, p.width, limit)
            if fits(TextCache.measure(best)) {
                for _ in 0..<5 {
                    let middle = (low + high) / 2, candidate = key(middle, p.width, limit)
                    if fits(TextCache.measure(candidate)) { (low, best) = (middle, candidate) } else { high = middle }
                }
                return best
            }
            if height == nil { return best }
        }
        guard let height, measure.height > height + 0.5 else { return full }
        let line = TextCache.measure(key(smallest, nil, 0)).height / CGFloat(max(text.plain.split(separator: "\n", omittingEmptySubsequences: false).count, 1))
        let lines = max(Int((height + 0.5) / max(line, 1)), 1)
        return key(smallest, p.width, limit > 0 ? min(limit, lines) : lines)
    }
    override func measure(_ p: ProposedViewSize) -> CGSize { let m = TextCache.measure(fit(p)); return CGSize(width: m.width, height: m.height) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { shown = (fit(p), 0) }
    override func draw(_ r: Renderer) {
        guard let shown else { return }
        // Its color may have changed without its place moving.
        r.text(TextCache.measure(shown.0).id, frame.minX, frame.minY, opacity: 1)
    }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2 else { return size.height * guide.part }
        let m = TextCache.measure(fit(p))
        return guide == .firstTextBaseline ? m.firstBaseline : m.lastBaseline
    }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
}

public struct Image: Primitive, Equatable, Sendable {
    let name: String
    var isResizable = false
    public enum Scale: Sendable { case small, medium, large }
    public init(systemName: String) { name = systemName }
    public func resizable() -> Image { var image = self; image.isResizable = true; return image }
    public static func _update(_ node: Node, _ view: Self) { let box = node.box as? ImageBox ?? ImageBox(node); box.image = view; node.box = box }
}
final class ImageBox: Box {
    var image = Image(systemName: "")
    private var font: Font { env.font ?? .body }
    private var side: CGFloat { (font.size * (font.isScaled ? env.textScale : 1) * 1.22).rounded() }
    override func measure(_ p: ProposedViewSize) -> CGSize { image.isResizable ? p.replacingUnspecifiedDimensions(by: CGSize(width: side, height: side)) : CGSize(width: side, height: side) }
    override func draw(_ r: Renderer) {
        let side = min(frame.width, frame.height), rect = CGRect(x: frame.midX - side / 2, y: frame.midY - side / 2, width: side, height: side)
        let paint = (env.foreground?.style ?? Color.primary)._paint(env, rect).paint
        r.save()
        r.matrix(CGAffineTransform(a: side / 24, d: side / 24, tx: rect.minX, ty: rect.minY))
        for part in Symbols.parts(image.name) { if let width = part.width { r.stroke(part.path, paint, StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)) } else { r.fill(part.path, paint, evenOdd: true) } }
        r.restore()
    }
    /// A symbol sits on the baseline of the neighboring text, slightly below.
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat { guide.id > 2 ? size.height * 0.8 : size.height * guide.part }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
}

// MARK: Shapes

@MainActor @preconcurrency public protocol Shape: View, Sendable {
    nonisolated func path(in rect: CGRect) -> Path
    nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize
}
extension Shape { public nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { proposal.replacingUnspecifiedDimensions() } }
extension Shape { public var body: some View { ShapeView(shape: self, style: ForegroundStyle()) } }
@MainActor @preconcurrency public protocol InsettableShape: Shape { associatedtype Inset: InsettableShape; nonisolated func inset(by amount: CGFloat) -> Inset }

public struct ShapeView<S: Shape>: Primitive {
    let shape: S, style: any ShapeStyle
    var stroke: StrokeStyle?
    var isEOFilled = false
    public static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? ShapeBox ?? ShapeBox(node)
        node.box = box
        (box.shape, box.style, box.stroke, box.isEOFilled) = (view.shape.path, view.style, view.stroke, view.isEOFilled)
        box.fits = view.shape.sizeThatFits
    }
}
final class ShapeBox: Box {
    var shape: (CGRect) -> Path = { Path($0) }, style: any ShapeStyle = Color.primary, stroke: StrokeStyle?, isEOFilled = false
    var fits: (ProposedViewSize) -> CGSize = { $0.replacingUnspecifiedDimensions() }
    override func measure(_ p: ProposedViewSize) -> CGSize { fits(p) }
    override func draw(_ r: Renderer) {
        let path = shape(frame), paint = style._paint(env, frame).paint
        if let stroke { r.stroke(path, paint, stroke) } else { r.fill(path, paint, evenOdd: isEOFilled) }
    }
    /// An outline, or a transparent color, lets the finger through.
    override func hit(_ p: CGPoint) -> Box? {
        guard stroke == nil, frame.contains(p), shape(frame).contains(p) else { return nil }
        if let color = style as? Color, UInt32(bitPattern: color.resolved(in: env).argb) >> 24 == 0 { return nil }
        return self
    }
}
extension Shape {
    public func fill(_ style: some ShapeStyle, style fill: FillStyle = FillStyle()) -> ShapeView<Self> { ShapeView(shape: self, style: style, isEOFilled: fill.isEOFilled) }
    public func stroke(_ style: some ShapeStyle, lineWidth: CGFloat = 1) -> ShapeView<Self> { ShapeView(shape: self, style: style, stroke: StrokeStyle(lineWidth: lineWidth)) }
    public func stroke(_ style: some ShapeStyle, style stroke: StrokeStyle) -> ShapeView<Self> { ShapeView(shape: self, style: style, stroke: stroke) }
    public func trim(from: CGFloat = 0, to: CGFloat = 1) -> some Shape { AnyShape { self.path(in: $0).trimmedPath(from: from, to: to) } }
    public func rotation(_ angle: Angle) -> some Shape {
        AnyShape { r in self.path(in: r).applying(CGAffineTransform(translationX: r.midX, y: r.midY).rotated(by: angle.radians).translatedBy(x: -r.midX, y: -r.midY)) }
    }
}
extension InsettableShape {
    public func strokeBorder(_ style: some ShapeStyle, lineWidth: CGFloat = 1) -> ShapeView<Inset> { inset(by: lineWidth / 2).stroke(style, lineWidth: lineWidth) }
    public func strokeBorder(_ style: some ShapeStyle, style stroke: StrokeStyle) -> ShapeView<Inset> { inset(by: stroke.lineWidth / 2).stroke(style, style: stroke) }
}
extension ShapeView {
    public func stroke(_ style: some ShapeStyle, lineWidth: CGFloat = 1) -> some View { overlay { shape.stroke(style, lineWidth: lineWidth) } }
}
extension ShapeView where S: InsettableShape {
    public func strokeBorder(_ style: some ShapeStyle, lineWidth: CGFloat = 1) -> some View { overlay { shape.strokeBorder(style, lineWidth: lineWidth) } }
}

public struct AnyShape: Shape {
    let make: @Sendable (CGRect) -> Path
    nonisolated init(make: @escaping @Sendable (CGRect) -> Path) { self.make = make }
    public nonisolated init(_ shape: some Shape) { make = { shape.path(in: $0) } }
    public nonisolated func path(in rect: CGRect) -> Path { make(rect) }
}
public struct Rectangle: InsettableShape {
    var amount: CGFloat = 0
    public nonisolated init() {}
    public nonisolated func path(in r: CGRect) -> Path { Path(r.insetBy(dx: amount, dy: amount)) }
    public nonisolated func inset(by d: CGFloat) -> Self { var s = self; s.amount += d; return s }
}
public struct Circle: InsettableShape {
    var amount: CGFloat = 0
    public nonisolated init() {}
    /// Always a square: in a row, the others have what it leaves.
    public nonisolated func sizeThatFits(_ proposal: ProposedViewSize) -> CGSize { let size = proposal.replacingUnspecifiedDimensions(), side = min(size.width, size.height); return CGSize(width: side, height: side) }
    public nonisolated func path(in r: CGRect) -> Path { let side = max(min(r.width, r.height) - amount * 2, 0); return Path(ellipseIn: CGRect(x: r.midX - side / 2, y: r.midY - side / 2, width: side, height: side)) }
    public nonisolated func inset(by d: CGFloat) -> Self { var s = self; s.amount += d; return s }
}
public struct Ellipse: InsettableShape {
    var amount: CGFloat = 0
    public nonisolated init() {}
    public nonisolated func path(in r: CGRect) -> Path { Path(ellipseIn: r.insetBy(dx: amount, dy: amount)) }
    public nonisolated func inset(by d: CGFloat) -> Self { var s = self; s.amount += d; return s }
}
public struct Capsule: InsettableShape {
    var amount: CGFloat = 0
    public nonisolated init(style: RoundedCornerStyle = .continuous) {}
    public nonisolated func path(in r: CGRect) -> Path { let q = r.insetBy(dx: amount, dy: amount); return q.isNull ? Path() : Path(roundedRect: q, cornerRadius: min(q.width, q.height) / 2) }
    public nonisolated func inset(by d: CGFloat) -> Self { var s = self; s.amount += d; return s }
}
public struct RoundedRectangle: InsettableShape {
    let radius: CGFloat
    var amount: CGFloat = 0
    public nonisolated init(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { radius = cornerRadius }
    public nonisolated func path(in r: CGRect) -> Path { let q = r.insetBy(dx: amount, dy: amount); return q.isNull ? Path() : Path(roundedRect: q, cornerRadius: max(radius - amount, 0)) }
    public nonisolated func inset(by d: CGFloat) -> Self { var s = self; s.amount += d; return s }
}
public struct UnevenRoundedRectangle: InsettableShape {
    let radii: RectangleCornerRadii
    var amount: CGFloat = 0
    public nonisolated init(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0, style: RoundedCornerStyle = .continuous) {
        radii = RectangleCornerRadii(topLeading: topLeadingRadius, bottomLeading: bottomLeadingRadius, bottomTrailing: bottomTrailingRadius, topTrailing: topTrailingRadius)
    }
    public nonisolated func path(in r: CGRect) -> Path { let q = r.insetBy(dx: amount, dy: amount); return q.isNull ? Path() : Path(roundedRect: q, cornerRadii: radii) }
    public nonisolated func inset(by d: CGFloat) -> Self { var s = self; s.amount += d; return s }
}
extension Shape where Self == Rectangle { public nonisolated static var rect: Rectangle { Rectangle() } }
extension Shape where Self == Circle { public nonisolated static var circle: Circle { Circle() } }
extension Shape where Self == Capsule { public nonisolated static var capsule: Capsule { Capsule() } }
extension Shape where Self == RoundedRectangle { public nonisolated static func rect(cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) -> RoundedRectangle { RoundedRectangle(cornerRadius: cornerRadius) } }
extension Shape where Self == UnevenRoundedRectangle {
    public nonisolated static func rect(topLeadingRadius: CGFloat = 0, bottomLeadingRadius: CGFloat = 0, bottomTrailingRadius: CGFloat = 0, topTrailingRadius: CGFloat = 0) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: topLeadingRadius, bottomLeadingRadius: bottomLeadingRadius, bottomTrailingRadius: bottomTrailingRadius, topTrailingRadius: topTrailingRadius)
    }
}

/// A color or a gradient placed on its own fills its space.
extension Color: View { public var body: some View { Rectangle().fill(self) } }
extension LinearGradient: View { public var body: some View { Rectangle().fill(self) } }
public struct RadialGradient: ShapeStyle, View {
    let gradient: Gradient, center: UnitPoint, endRadius: CGFloat
    public nonisolated init(colors: [Color], center: UnitPoint, startRadius: CGFloat, endRadius: CGFloat) { (gradient, self.center, self.endRadius) = (Gradient(colors: colors), center, endRadius) }
    public nonisolated func _paint(_ env: EnvironmentValues, _ r: CGRect) -> _Paint { _Paint(paint: .radial(gradient.resolved(in: env), CGPoint(x: r.minX + r.width * center.x, y: r.minY + r.height * center.y), endRadius)) }
    public var body: some View { Rectangle().fill(self) }
}
public struct Divider: View { public init() {}; public var body: some View { Color.primary.opacity(0.18).frame(height: 1) } }

// MARK: Free drawing

@MainActor final class Sink {
    let r: Renderer
    /// The state already set on the canvas: several strokes in a row share it.
    var applied: Int?
    init(_ r: Renderer) { self.r = r }
    func flush() { if applied != nil { r.restore(); applied = nil } }
}

@MainActor @preconcurrency public struct GraphicsContext {
    let sink: Sink
    public let environment: EnvironmentValues
    private var version = GraphicsContext.next()
    private var transformation = CGAffineTransform.identity
    private var clips: [(path: Path, isInverse: Bool)] = []
    public var opacity = 1.0
    public var blendMode = BlendMode.normal
    private var blur: CGFloat = 0
    private static var count = 0
    private static func next() -> Int { count += 1; return count }

    init(_ sink: Sink, _ env: EnvironmentValues) { (self.sink, environment) = (sink, env) }

    public enum Shading { case color(Color), linearGradient(Gradient, startPoint: CGPoint, endPoint: CGPoint), radialGradient(Gradient, center: CGPoint, startRadius: CGFloat, endRadius: CGFloat)
        public static func color(red: Double, green: Double, blue: Double) -> Shading { .color(Color(red: red, green: green, blue: blue)) } }
    public struct ClipOptions: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }; public static let inverse = ClipOptions(rawValue: 1) }
    public struct Filter { let radius: CGFloat; public static func blur(radius: CGFloat) -> Filter { Filter(radius: radius) } }
    public struct ResolvedText: @unchecked Sendable {
        let text: Text, env: EnvironmentValues
        @MainActor func key(_ width: CGFloat?) -> TextCache.Key {
            let runs = text.resolved(env), free = TextCache.Key(runs: runs, width: -1, lines: 0, alignment: 1)
            guard let width, width < TextCache.measure(free).width else { return free }
            return TextCache.Key(runs: runs, width: Int(width * 4), lines: 0, alignment: 1)
        }
        /// A drawing is always made on the main thread.
        public func measure(in size: CGSize) -> CGSize {
            nonisolated(unsafe) let text = self
            return MainActor.assumeIsolated { let m = TextCache.measure(text.key(size.width)); return CGSize(width: m.width, height: m.height) }
        }
    }

    public var transform: CGAffineTransform { get { transformation } set { transformation = newValue; version = Self.next() } }
    public mutating func translateBy(x: CGFloat, y: CGFloat) { transform = transform.translatedBy(x: x, y: y) }
    public mutating func scaleBy(x: CGFloat, y: CGFloat) { transform = transform.scaledBy(x: x, y: y) }
    public mutating func rotate(by angle: Angle) { transform = transform.rotated(by: angle.radians) }
    public mutating func concatenate(_ t: CGAffineTransform) { transform = t.concatenating(transform) }
    public mutating func clip(to path: Path, style: FillStyle = FillStyle(), options: ClipOptions = []) { clips.append((path.applying(transformation), options.contains(.inverse))); version = Self.next() }
    public mutating func addFilter(_ filter: Filter) { blur = filter.radius }

    private func apply() {
        guard sink.applied != version else { return }
        sink.flush()
        sink.r.save()
        for clip in clips { sink.r.clip(clip.path, isInverse: clip.isInverse) }
        if !transformation.isIdentity { sink.r.matrix(transformation) }
        sink.applied = version
    }
    private func paint(_ shading: Shading) -> Paint {
        switch shading {
        case .color(let color): .color(color.resolved(in: environment))
        case .linearGradient(let g, let a, let b): .linear(g.resolved(in: environment), a, b)
        case .radialGradient(let g, let c, _, let r): .radial(g.resolved(in: environment), c, r)
        }
    }
    private func blended(_ body: () -> Void) {
        apply()
        if blendMode == .multiply { sink.r.layer(opacity: 1, multiplies: true) }
        body()
        if blendMode == .multiply { sink.r.restore() }
    }
    public func fill(_ path: Path, with shading: Shading, style: FillStyle = FillStyle()) { blended { sink.r.fill(path, paint(shading), opacity: opacity, evenOdd: style.isEOFilled, blur: blur) } }
    public func stroke(_ path: Path, with shading: Shading, lineWidth: CGFloat = 1) { stroke(path, with: shading, style: StrokeStyle(lineWidth: lineWidth)) }
    public func stroke(_ path: Path, with shading: Shading, style: StrokeStyle) { blended { sink.r.stroke(path, paint(shading), style, opacity: opacity, blur: blur) } }
    public func resolve(_ text: Text) -> ResolvedText { ResolvedText(text: text, env: environment) }
    public func draw(_ text: Text, at point: CGPoint, anchor: UnitPoint = .center) { draw(resolve(text), at: point, anchor: anchor) }
    public func draw(_ text: ResolvedText, at point: CGPoint, anchor: UnitPoint = .center) {
        let key = text.key(nil), m = TextCache.measure(key)
        sink.r.texts.insert(key)
        blended { sink.r.text(m.id, point.x - m.width * anchor.x, point.y - m.height * anchor.y, opacity: opacity) }
    }
    public func draw(_ text: Text, in rect: CGRect) { draw(resolve(text), in: rect) }
    public func draw(_ text: ResolvedText, in rect: CGRect) { let key = text.key(rect.width), m = TextCache.measure(key); sink.r.texts.insert(key); blended { sink.r.text(m.id, rect.minX, rect.minY, opacity: opacity) } }
    public func drawLayer(_ body: (inout GraphicsContext) throws -> Void) rethrows {
        apply()
        sink.r.layer(opacity: opacity, multiplies: blendMode == .multiply)
        let inner = Sink(sink.r)
        var context = GraphicsContext(inner, environment)
        try body(&context)
        inner.flush()
        sink.r.restore()
    }
}
public enum BlendMode: Sendable { case normal, multiply }

public struct Canvas: Primitive {
    let paint: @MainActor (inout GraphicsContext, CGSize) -> Void
    public init(opaque: Bool = false, rendersAsynchronously: Bool = false, renderer: @escaping @MainActor (inout GraphicsContext, CGSize) -> Void) { paint = renderer }
    public static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? CanvasBox ?? CanvasBox(node)
        node.box = box
        box.paint = view.paint
        box.isFresh = false
        node.refresh = { _ in box.isFresh = false }
    }
}
final class CanvasBox: Box {
    var paint: ((inout GraphicsContext, CGSize) -> Void)?
    /// A drawing that has not changed is returned as is.
    var isFresh = false
    private var drawnSize = CGSize.zero, words: [Int32] = [], texts: Set<TextCache.Key> = []
    override func measure(_ p: ProposedViewSize) -> CGSize { p.replacingUnspecifiedDimensions() }
    override func draw(_ r: Renderer) {
        guard frame.width > 0, frame.height > 0, let paint else { return }
        if !isFresh || drawnSize != frame.size {
            (isFresh, drawnSize) = (true, frame.size)
            let own = Renderer()
            node.tracking {
                let sink = Sink(own)
                var context = GraphicsContext(sink, env)
                paint(&context, frame.size)
                sink.flush()
            }
            words = own.words
            texts = own.texts
        }
        for key in texts { _ = TextCache.measure(key) }
        r.save()
        r.translate(frame.minX, frame.minY)
        r.append(words[...])
        r.restore()
    }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
}

public struct AnimationTimelineSchedule: Sendable { var interval = 0.0, paused = false
    public static var animation: Self { Self() }
    public static func animation(minimumInterval: Double? = nil, paused: Bool = false) -> Self { Self(interval: minimumInterval ?? 0, paused: paused) }
    public static func periodic(from: Date, by interval: Double) -> Self { Self(interval: interval) }
}
public struct TimelineViewDefaultContext { public let date: Date }
public struct TimelineView<Content: View>: Primitive {
    let schedule: AnimationTimelineSchedule, content: (TimelineViewDefaultContext) -> Content
    public init(_ schedule: AnimationTimelineSchedule, @ViewBuilder content: @escaping (TimelineViewDefaultContext) -> Content) { (self.schedule, self.content) = (schedule, content) }
    public static func _update(_ node: Node, _ view: Self) {
        node.host.tick(node, every: view.schedule.paused ? nil : view.schedule.interval)
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }
    private static func evaluate(_ node: Node, _ view: Self) { node.setChild(0, node.tracking { view.content(TimelineViewDefaultContext(date: .now)) }) }
}

/// A finished path is also a shape.
extension Path: Shape, View {
    /// A path is placed in the view that shows it, not in the whole screen.
    public nonisolated func path(in rect: CGRect) -> Path { applying(CGAffineTransform(translationX: rect.minX, y: rect.minY)) }
}
