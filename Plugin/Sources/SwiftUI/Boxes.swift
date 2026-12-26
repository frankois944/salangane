import CoreGraphics

public struct ProposedViewSize: Equatable, Sendable {
    public var width: CGFloat?, height: CGFloat?
    public init(width: CGFloat?, height: CGFloat?) { (self.width, self.height) = (width, height) }
    public init(_ size: CGSize) { self.init(width: size.width, height: size.height) }
    public static let zero = ProposedViewSize(width: 0, height: 0), infinity = ProposedViewSize(width: .infinity, height: .infinity), unspecified = ProposedViewSize(width: nil, height: nil)
    public func replacingUnspecifiedDimensions(by size: CGSize = CGSize(width: 10, height: 10)) -> CGSize { CGSize(width: width ?? size.width, height: height ?? size.height) }
}

public enum Axis: Int, CaseIterable, Sendable {
    case horizontal, vertical
    public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
        public static let horizontal = Set(rawValue: 1), vertical = Set(rawValue: 2) }
}
public enum Edge: Int, CaseIterable, Sendable {
    case top, leading, bottom, trailing
    public struct Set: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
        public static let top = Set(rawValue: 1), leading = Set(rawValue: 2), bottom = Set(rawValue: 4), trailing = Set(rawValue: 8)
        public static let horizontal: Set = [.leading, .trailing], vertical: Set = [.top, .bottom], all: Set = [.horizontal, .vertical] }
}
public enum HorizontalEdge: Sendable { case leading, trailing }
public enum VerticalEdge: Sendable { case top, bottom }
public struct EdgeInsets: Equatable, Sendable {
    public var top, leading, bottom, trailing: CGFloat
    public init(top: CGFloat = 0, leading: CGFloat = 0, bottom: CGFloat = 0, trailing: CGFloat = 0) { (self.top, self.leading, self.bottom, self.trailing) = (top, leading, bottom, trailing) }
}

public struct HorizontalAlignment: Equatable, Sendable { let id: Int
    public static let leading = Self(id: 0), center = Self(id: 1), trailing = Self(id: 2)
    var part: CGFloat { CGFloat(id) / 2 } }
public struct VerticalAlignment: Equatable, Sendable { let id: Int
    public static let top = Self(id: 0), center = Self(id: 1), bottom = Self(id: 2), firstTextBaseline = Self(id: 3), lastTextBaseline = Self(id: 4)
    var part: CGFloat { id < 3 ? CGFloat(id) / 2 : 1 } }
public struct Alignment: Equatable, Sendable {
    public var horizontal: HorizontalAlignment, vertical: VerticalAlignment
    public init(horizontal: HorizontalAlignment, vertical: VerticalAlignment) { (self.horizontal, self.vertical) = (horizontal, vertical) }
    public static let center = Self(horizontal: .center, vertical: .center), leading = Self(horizontal: .leading, vertical: .center), trailing = Self(horizontal: .trailing, vertical: .center)
    public static let top = Self(horizontal: .center, vertical: .top), bottom = Self(horizontal: .center, vertical: .bottom)
    public static let topLeading = Self(horizontal: .leading, vertical: .top), topTrailing = Self(horizontal: .trailing, vertical: .top)
    public static let bottomLeading = Self(horizontal: .leading, vertical: .bottom), bottomTrailing = Self(horizontal: .trailing, vertical: .bottom)
    public static let leadingFirstTextBaseline = Self(horizontal: .leading, vertical: .firstTextBaseline), centerFirstTextBaseline = Self(horizontal: .center, vertical: .firstTextBaseline)
}
@MainActor public struct ViewDimensions {
    let box: Box, size: CGSize, proposal: ProposedViewSize
    public var width: CGFloat { size.width }
    public var height: CGFloat { size.height }
    public subscript(_ guide: HorizontalAlignment) -> CGFloat { box.guides[guide.id].map { $0(self) } ?? size.width * guide.part }
    public subscript(_ guide: VerticalAlignment) -> CGFloat { box.guides[10 + guide.id].map { $0(self) } ?? box.line(guide, size, proposal) }
}

/// A place on the screen: it is measured, placed and drawn.
@MainActor public class Box {
    /// The node cuts this link when it leaves (`Node.remove`): a box still held elsewhere, by a finger that is down, stays readable.
    final let node: Node
    private var sizes: [(proposal: ProposedViewSize, size: CGSize)] = []
    final var frame = CGRect.zero
    final var proposal = ProposedViewSize.unspecified
    final var isPlaced = false
    private var isStale = true
    var guides: [Int: (ViewDimensions) -> CGFloat] = [:]

    required init(_ node: Node) { self.node = node }
    var env: EnvironmentValues { node.env }
    final var kids: [Box] { node.kids }
    /// Padding or a frame around nothing is nothing.
    var isPresent: Bool { true }
    var priority: Double { 0 }
    var tag: AnyHashable? { nil }
    var isSpacer: Bool { false }
    var axis: Axis? { get { nil } set {} }
    func didUpdate() {}

    final func forget() { sizes = []; isStale = true }
    /// Redoes the measurements already requested. Returns false if one of them changed.
    final func sizesHold() -> Bool {
        let old = sizes
        forget()
        guard !old.isEmpty, isPresent else { return false }
        return old.allSatisfy { size($0.proposal) == $0.size }
    }
    final func size(_ proposal: ProposedViewSize) -> CGSize {
        for known in sizes where known.proposal == proposal { return known.size }
        let size = measure(proposal)
        if sizes.count > 11 { sizes.removeFirst(4) }
        sizes.append((proposal, size))
        return size
    }
    final func arrange(in rect: CGRect, _ proposal: ProposedViewSize) {
        guard isStale || rect != frame || proposal != self.proposal || !isPlaced else { return }
        (frame, self.proposal, isPlaced, isStale) = (rect, proposal, true, false)
        place(in: rect, proposal)
    }
    /// Places a child at this size, in this rectangle.
    final func put(_ box: Box, _ alignment: Alignment, in rect: CGRect, _ proposal: ProposedViewSize) {
        let size = box.size(proposal), d = ViewDimensions(box: box, size: size, proposal: proposal)
        let h = alignment.horizontal, v = alignment.vertical
        let x = rect.minX + rect.width * h.part - (box.guides[h.id] == nil ? size.width * h.part : d[h])
        let y = rect.minY + rect.height * (v.id > 2 ? 0.5 : v.part) - (v.id > 2 ? size.height / 2 : box.guides[10 + v.id] == nil ? size.height * v.part : d[v])
        box.arrange(in: CGRect(x: x, y: y, width: size.width, height: size.height), proposal)
    }

    func measure(_ p: ProposedViewSize) -> CGSize { .zero }
    func place(in rect: CGRect, _ p: ProposedViewSize) {}
    func draw(_ r: Renderer) { for kid in kids { kid.draw(r) } }
    /// Where the text baseline is, from the top.
    func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat { size.height * guide.part }
    /// The deepest box under this point.
    func hit(_ p: CGPoint) -> Box? {
        for kid in kids.reversed() { if let hit = kid.hit(p) { return hit } }
        return nil
    }
    /// From the parent's coordinates to the children's.
    func inside(_ p: CGPoint) -> CGPoint { p }
    /// The other way round.
    func outside(_ p: CGPoint) -> CGPoint { p }

    /// A point of the screen, in the coordinates of this box.
    final func local(_ p: CGPoint) -> CGPoint { ancestors.reversed().reduce(p) { $1.inside($0) } }
    /// The boxes around this one, the nearest first.
    private final var ancestors: [Box] {
        var chain: [Box] = [], node = self.node.parent
        while let current = node { if let box = current.box { chain.append(box) }; node = current.isDetached ? current.owner : current.parent }
        return chain
    }
    /// Its place on the screen. Once rotated, the rectangle around it.
    final var globalFrame: CGRect {
        let ancestors = ancestors
        let corners = [CGPoint(x: frame.minX, y: frame.minY), CGPoint(x: frame.maxX, y: frame.minY), CGPoint(x: frame.minX, y: frame.maxY), CGPoint(x: frame.maxX, y: frame.maxY)].map { ancestors.reduce($0) { $1.outside($0) } }
        let x = corners.map(\.x), y = corners.map(\.y)
        return CGRect(x: x.min()!, y: y.min()!, width: x.max()! - x.min()!, height: y.max()! - y.min()!)
    }
}

/// Around a single view. If there are several, they are stacked on top of each other, as in a `ZStack`.
@MainActor public class Wrap: Box {
    final var inner: Box? { let kids = kids; return kids.count == 1 ? kids[0] : nil }
    override var isPresent: Bool { !kids.isEmpty }
    override var priority: Double { inner?.priority ?? 0 }
    override var tag: AnyHashable? { inner?.tag }
    override var isSpacer: Bool { inner?.isSpacer ?? false }
    override var axis: Axis? { get { inner?.axis } set { inner?.axis = newValue } }
    final func innerSize(_ p: ProposedViewSize) -> CGSize {
        let kids = kids
        if kids.count == 1 { return kids[0].size(p) }
        return kids.reduce(.zero) { let size = $1.size(p); return CGSize(width: max($0.width, size.width), height: max($0.height, size.height)) }
    }
    final func putInner(_ rect: CGRect, _ p: ProposedViewSize, _ alignment: Alignment = .center) { for kid in kids { put(kid, alignment, in: rect, p) } }
    override func measure(_ p: ProposedViewSize) -> CGSize { innerSize(p) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { putInner(rect, p) }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2, let inner else { return super.line(guide, size, p) }
        let innerSize = inner.size(p)
        return ViewDimensions(box: inner, size: innerSize, proposal: p)[guide] + (size.height - innerSize.height) / 2
    }
}

/// The top of a tree: the whole screen, or a sheet.
final class LayerBox: Box {
    weak var layer: Layer?
    override func measure(_ p: ProposedViewSize) -> CGSize { layer == nil ? p.replacingUnspecifiedDimensions() : kids.first?.size(p) ?? .zero }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let isRoot = node === node.host.root, safe = isRoot || layer?.kind == .cover ? node.host.safeRect : rect
        for kid in kids { put(kid, .center, in: safe, ProposedViewSize(safe.size)) }
    }
}

final class PaddingBox: Wrap {
    var insets = EdgeInsets()
    private func less(_ p: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: p.width.map { max($0 - insets.leading - insets.trailing, 0) }, height: p.height.map { max($0 - insets.top - insets.bottom, 0) })
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let size = innerSize(less(p))
        return CGSize(width: max(size.width + insets.leading + insets.trailing, 0), height: max(size.height + insets.top + insets.bottom, 0))
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        putInner(CGRect(x: rect.minX + insets.leading, y: rect.minY + insets.top, width: rect.width - insets.leading - insets.trailing, height: rect.height - insets.top - insets.bottom), less(p))
    }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2, let inner else { return size.height * guide.part }
        let q = less(p)
        return ViewDimensions(box: inner, size: inner.size(q), proposal: q)[guide] + insets.top
    }
}

final class FrameBox: Wrap {
    var width: CGFloat?, height: CGFloat?, alignment = Alignment.center
    private func inner(_ p: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: width ?? p.width, height: height ?? p.height) }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        if let width, let height { return CGSize(width: max(width, 0), height: max(height, 0)) }
        let size = innerSize(inner(p))
        return CGSize(width: max(width ?? size.width, 0), height: max(height ?? size.height, 0))
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { putInner(rect, inner(p), alignment) }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2, let inner = self.inner else { return size.height * guide.part }
        let q = self.inner(p), s = inner.size(q), part = alignment.vertical.id > 2 ? 0.5 : alignment.vertical.part
        return ViewDimensions(box: inner, size: s, proposal: q)[guide] + (size.height - s.height) * part
    }
}

final class FlexFrameBox: Wrap {
    var minWidth, idealWidth, maxWidth, minHeight, idealHeight, maxHeight: CGFloat?
    var alignment = Alignment.center
    private func bound(_ value: CGFloat?, _ low: CGFloat?, _ ideal: CGFloat?, _ high: CGFloat?) -> CGFloat? {
        guard let value = value ?? ideal else { return nil }
        return min(max(value, low ?? 0), max(high ?? .infinity, low ?? 0))
    }
    private func inner(_ p: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: bound(p.width, minWidth, idealWidth, maxWidth), height: bound(p.height, minHeight, idealHeight, maxHeight)) }
    /// Without a minimum or maximum, a side follows its content; otherwise, it follows what it is offered.
    private func side(_ offered: CGFloat?, _ content: CGFloat, _ low: CGFloat?, _ ideal: CGFloat?, _ high: CGFloat?) -> CGFloat {
        guard let offered else { return min(max(ideal ?? content, low ?? 0), max(high ?? .infinity, low ?? 0)) }
        if low == nil, high == nil { return content }
        let lowest = low ?? min(content, high ?? .infinity), highest = max(high ?? content, lowest)
        return min(max(offered, lowest), highest)
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let size = innerSize(inner(p))
        return CGSize(width: side(p.width, size.width, minWidth, idealWidth, maxWidth), height: side(p.height, size.height, minHeight, idealHeight, maxHeight))
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        putInner(rect, ProposedViewSize(width: p.width == nil && maxWidth == nil && minWidth == nil ? inner(p).width : rect.width, height: p.height == nil && maxHeight == nil && minHeight == nil ? inner(p).height : rect.height), alignment)
    }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2, let inner = self.inner else { return size.height * guide.part }
        let q = self.inner(p), s = inner.size(q), part = alignment.vertical.id > 2 ? 0.5 : alignment.vertical.part
        return ViewDimensions(box: inner, size: s, proposal: q)[guide] + (size.height - s.height) * part
    }
}

final class FixedSizeBox: Wrap {
    var horizontal = true, vertical = true
    private func free(_ p: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: horizontal ? nil : p.width, height: vertical ? nil : p.height) }
    override func measure(_ p: ProposedViewSize) -> CGSize { innerSize(free(p)) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { putInner(rect, free(p)) }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat { super.line(guide, size, free(p)) }
}

final class RatioBox: Wrap {
    var ratio: CGFloat?, fills = false
    private func inner(_ p: ProposedViewSize) -> ProposedViewSize {
        let ideal = innerSize(.unspecified), ratio = ratio ?? (ideal.height > 0 ? ideal.width / ideal.height : 1)
        switch (p.width, p.height) {
        case (nil, nil): return ProposedViewSize(width: ideal.width, height: ideal.width / ratio)
        case (let w?, nil): return ProposedViewSize(width: w, height: w / ratio)
        case (nil, let h?): return ProposedViewSize(width: h * ratio, height: h)
        case (let w?, let h?): return (w / ratio <= h) != fills ? ProposedViewSize(width: w, height: w / ratio) : ProposedViewSize(width: h * ratio, height: h)
        }
    }
    override func measure(_ p: ProposedViewSize) -> CGSize { innerSize(inner(p)) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { putInner(rect, inner(p)) }
}

final class PositionBox: Wrap {
    var point = CGPoint.zero
    override func measure(_ p: ProposedViewSize) -> CGSize { let size = innerSize(p); return CGSize(width: p.width ?? size.width, height: p.height ?? size.height) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        for kid in kids { let size = kid.size(p); kid.arrange(in: CGRect(x: rect.minX + point.x - size.width / 2, y: rect.minY + point.y - size.height / 2, width: size.width, height: size.height), p) }
    }
}

final class PriorityBox: Wrap { var value = 0.0; override var priority: Double { value } }
final class TagBox: Wrap { var value: AnyHashable?; override var tag: AnyHashable? { value } }
final class AnchorBox: Wrap { var id: AnyHashable? }
final class GuideBox: Wrap {}

/// An offset, a scale, a rotation or an opacity: nothing moves around it.
final class EffectBox: Wrap, Moving {
    var offset = CGSize.zero, scale = CGSize(width: 1, height: 1), angle = Angle.zero, opacity = 1.0, anchor = UnitPoint.center
    typealias Values = AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<Double, Double>>>
    private let motion = Motion<Values>()
    private var shown: Values?
    /// Where a view that has just appeared starts from.
    var entrance: Values?
    static func values(_ offset: CGSize, _ scale: CGSize, _ angle: Double, _ opacity: Double) -> Values {
        Values(.init(offset.width, offset.height), .init(.init(scale.width, scale.height), .init(angle, opacity)))
    }
    override func didUpdate() {
        motion.aim(Self.values(offset, scale, angle.radians, opacity), node.host, from: entrance)
        shown = motion.value(at: node.host.now)
        if motion.isMoving { node.host.move(self) }
    }
    func advance(to time: TimeInterval) -> Bool { shown = motion.value(at: time); return motion.isMoving && !node.isGone }
    private var matrix: CGAffineTransform {
        guard let shown else { return .identity }
        let center = CGPoint(x: frame.minX + frame.width * anchor.x, y: frame.minY + frame.height * anchor.y), size = shown.second.first
        return CGAffineTransform(translationX: -center.x, y: -center.y).concatenating(CGAffineTransform(scaleX: size.first, y: size.second))
            .concatenating(CGAffineTransform(rotationAngle: shown.second.second.first)).concatenating(CGAffineTransform(translationX: center.x + shown.first.first, y: center.y + shown.first.second))
    }
    private var alpha: Double { shown?.second.second.second ?? 1 }
    override func draw(_ r: Renderer) {
        guard alpha > 0.002 else { return }
        let matrix = matrix, isFlat = matrix.isIdentity, isFaded = alpha < 0.998
        if !isFlat || isFaded { r.save() }
        if !isFlat { r.matrix(matrix) }
        if isFaded { r.layer(opacity: alpha) }
        super.draw(r)
        if isFaded { r.restore() }
        if !isFlat || isFaded { r.restore() }
    }
    override func inside(_ p: CGPoint) -> CGPoint { p.applying(matrix.inverted()) }
    override func outside(_ p: CGPoint) -> CGPoint { p.applying(matrix) }
    override func hit(_ p: CGPoint) -> Box? { alpha < 0.01 ? nil : super.hit(inside(p)) }
}

/// A background or an overlay, the size of what it decorates. The first child is the view, the second is what is added to it.
final class LayeredBox: Box {
    var alignment = Alignment.center, isBehind = true
    private var main: [Box] { node.children.first?.items ?? [] }
    private var extra: [Box] { node.children.count > 1 ? node.children[1].items : [] }
    override var isPresent: Bool { !main.isEmpty }
    override var priority: Double { main.first?.priority ?? 0 }
    override var tag: AnyHashable? { main.first?.tag }
    override func measure(_ p: ProposedViewSize) -> CGSize { main.reduce(.zero) { let s = $1.size(p); return CGSize(width: max($0.width, s.width), height: max($0.height, s.height)) } }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        for box in main { put(box, .center, in: rect, p) }
        for box in extra { put(box, alignment, in: rect, ProposedViewSize(rect.size)) }
    }
    override func draw(_ r: Renderer) {
        if isBehind { extra.forEach { $0.draw(r) } }
        main.forEach { $0.draw(r) }
        if !isBehind { extra.forEach { $0.draw(r) } }
    }
    override func hit(_ p: CGPoint) -> Box? {
        for box in (isBehind ? extra + main : main + extra).reversed() { if let hit = box.hit(p) { return hit } }
        return nil
    }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2, let box = main.first else { return size.height * guide.part }
        return ViewDimensions(box: box, size: size, proposal: p)[guide]
    }
}

/// A background shape, without a view of its own: by far the most common case.
final class ShapeBackBox: Wrap {
    var shape: (CGRect) -> Path = { Path($0) }, style: any ShapeStyle = Color.clear, ignoresSafeArea = false
    override func draw(_ r: Renderer) {
        let rect = ignoresSafeArea ? extended(frame, .all) : frame
        r.fill(shape(rect), style._paint(env, rect).paint)
        super.draw(r)
    }
    override func hit(_ p: CGPoint) -> Box? { super.hit(p) ?? (shape(frame).contains(p) ? self : nil) }
}

final class ClipBox: Wrap {
    var shape: (CGRect) -> Path = { Path($0) }
    override func draw(_ r: Renderer) { r.save(); r.clip(shape(frame)); super.draw(r); r.restore() }
    override func hit(_ p: CGPoint) -> Box? { shape(frame).contains(p) ? super.hit(p) : nil }
}
final class BlendBox: Wrap { override func draw(_ r: Renderer) { r.save(); r.layer(opacity: 1, multiplies: true); super.draw(r); r.restore(); r.restore() } }
final class ContentShapeBox: Wrap {
    var shape: (CGRect) -> Path = { Path($0) }
    override func hit(_ p: CGPoint) -> Box? { super.hit(p) ?? (shape(frame).contains(p) ? self : nil) }
}
final class NoTouchBox: Wrap { var isOff = true; override func hit(_ p: CGPoint) -> Box? { isOff ? nil : super.hit(p) } }
final class HiddenBox: Wrap { override func draw(_ r: Renderer) {}; override func hit(_ p: CGPoint) -> Box? { nil } }

extension Box {
    /// A rectangle that touches the edge of its page extends to the edge of the sheet or the screen.
    func extended(_ rect: CGRect, _ edges: Edge.Set) -> CGRect {
        var rect = rect, node = self.node.parent
        while let current = node {
            if let box = current.box as? NavigationBox { rect = Self.grown(rect, from: box.pageFrame, to: box.frame, edges) }
            if let box = current.box as? LayerBox, box.layer?.kind != .sheet { return Self.grown(rect, from: current.host.safeRect, to: CGRect(origin: .zero, size: current.host.size), edges) }
            if current.isDetached { break }
            node = current.parent
        }
        return rect
    }
    private static func grown(_ rect: CGRect, from safe: CGRect, to full: CGRect, _ edges: Edge.Set) -> CGRect {
        var low = rect.origin, high = CGPoint(x: rect.maxX, y: rect.maxY)
        if edges.contains(.top), abs(low.y - safe.minY) < 0.6 { low.y = full.minY }
        if edges.contains(.leading), abs(low.x - safe.minX) < 0.6 { low.x = full.minX }
        if edges.contains(.bottom), abs(high.y - safe.maxY) < 0.6 { high.y = full.maxY }
        if edges.contains(.trailing), abs(high.x - safe.maxX) < 0.6 { high.x = full.maxX }
        return CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }
}
final class SafeAreaBox: Wrap {
    var edges = Edge.Set.all
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let full = extended(rect, edges)
        putInner(full, full == rect ? p : ProposedViewSize(full.size))
    }
}
final class GeometryBox: Wrap {
    var onPlace: ((GeometryProxy) -> Void)?
    private var isWatched = false
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        super.place(in: rect, p)
        if !isWatched { isWatched = true; node.host.geometries.append(.init(box: self)) }
        node.host.checksGeometry = true
    }
    func report() { if isPlaced, !node.isGone { onPlace?(GeometryProxy(box: self)) } }
}

// MARK: Stacks

public protocol _StackAxis {}
final class StackBox: Box {
    var direction = Axis.vertical, spacing: CGFloat?, alignment = Alignment.center

    override var isPresent: Bool { !kids.isEmpty }
    private func gap(_ a: Box, _ b: Box) -> CGFloat { spacing ?? (a.isSpacer || b.isSpacer ? 0 : 8) }
    private func along(_ s: CGSize) -> CGFloat { direction == .horizontal ? s.width : s.height }
    private func ask(_ along: CGFloat?, _ across: CGFloat?) -> ProposedViewSize { direction == .horizontal ? ProposedViewSize(width: along, height: across) : ProposedViewSize(width: across, height: along) }

    /// What each view receives: the least flexible first, then the others share the rest.
    private func shares(_ kids: [Box], _ p: ProposedViewSize) -> [ProposedViewSize] {
        for kid in kids where kid.isSpacer { kid.axis = direction }
        let across = direction == .horizontal ? p.height : p.width
        guard let total = direction == .horizontal ? p.width : p.height else { return kids.map { _ in ask(nil, across) } }
        var left = total - zip(kids, kids.dropFirst()).reduce(0) { $0 + gap($1.0, $1.1) }
        if total == .infinity { return kids.map { _ in ask(.infinity, across) } }
        var result = [ProposedViewSize](repeating: .zero, count: kids.count)
        let ranks = kids.map { $0.isSpacer ? -1e9 : $0.priority }, levels = Set(ranks).sorted(by: >)
        let lows = kids.map { along($0.size(ask(0, across))) }
        for level in levels {
            let members = kids.indices.filter { ranks[$0] == level }
            var room = left - kids.indices.filter { ranks[$0] < level }.reduce(0) { $0 + lows[$1] }
            let order = members.map { ($0, along(kids[$0].size(ask(.infinity, across))) - lows[$0]) }.sorted { $0.1 != $1.1 ? $0.1 < $1.1 : $0.0 < $1.0 }
            var count = order.count
            for (index, _) in order {
                let share = ask(max(room / CGFloat(count), 0), across)
                result[index] = share
                let used = along(kids[index].size(share))
                room -= used; left -= used; count -= 1
            }
        }
        return result
    }

    /// Where each view goes across the stack: `up` above the common line, `down` below it.
    private func lines(_ kids: [Box], _ shares: [ProposedViewSize]) -> (up: CGFloat, down: CGFloat, each: [CGFloat]) {
        var up: CGFloat = 0, down: CGFloat = 0, each: [CGFloat] = []
        for (kid, share) in zip(kids, shares) {
            let size = kid.size(share), d = ViewDimensions(box: kid, size: size, proposal: share)
            let whole = direction == .horizontal ? size.height : size.width
            // Infinity times zero is not a number.
            guard whole < .infinity else { down = .infinity; each.append(0); continue }
            let at = direction == .horizontal ? d[alignment.vertical] : d[alignment.horizontal]
            up = max(up, at); down = max(down, whole - at); each.append(at)
        }
        return (up, down, each)
    }

    override func measure(_ p: ProposedViewSize) -> CGSize {
        let kids = kids, shares = shares(kids, p), line = lines(kids, shares)
        let length = zip(kids, shares).reduce(0) { $0 + along($1.0.size($1.1)) } + zip(kids, kids.dropFirst()).reduce(0) { $0 + gap($1.0, $1.1) }
        return direction == .horizontal ? CGSize(width: length, height: line.up + line.down) : CGSize(width: line.up + line.down, height: length)
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let kids = kids, shares = shares(kids, p), line = lines(kids, shares)
        var at = direction == .horizontal ? rect.minX : rect.minY
        for (index, kid) in kids.enumerated() {
            let size = kid.size(shares[index]), across = line.up - line.each[index]
            kid.arrange(in: direction == .horizontal ? CGRect(x: at, y: rect.minY + across, width: size.width, height: size.height) : CGRect(x: rect.minX + across, y: at, width: size.width, height: size.height), shares[index])
            at += along(size) + (index + 1 < kids.count ? gap(kid, kids[index + 1]) : 0)
        }
    }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        let kids = kids
        guard guide.id > 2, !kids.isEmpty else { return size.height * guide.part }
        let shares = shares(kids, p)
        if direction == .horizontal {
            let line = lines(kids, shares)
            if alignment.vertical == guide { return line.up }
            let index = kids.firstIndex { !$0.isSpacer } ?? 0
            return line.up - line.each[index] + ViewDimensions(box: kids[index], size: kids[index].size(shares[index]), proposal: shares[index])[guide]
        }
        let index = guide == .firstTextBaseline ? 0 : kids.count - 1
        let before = (0..<index).reduce(CGFloat(0)) { $0 + kids[$1].size(shares[$1]).height + gap(kids[$1], kids[$1 + 1]) }
        return before + ViewDimensions(box: kids[index], size: kids[index].size(shares[index]), proposal: shares[index])[guide]
    }
}

final class ZStackBox: Box {
    var alignment = Alignment.center
    override var isPresent: Bool { !kids.isEmpty }
    override func measure(_ p: ProposedViewSize) -> CGSize { kids.reduce(.zero) { let s = $1.size(p); return CGSize(width: max($0.width, s.width), height: max($0.height, s.height)) } }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { for kid in kids { put(kid, alignment, in: rect, p) } }
}

final class SpacerBox: Box {
    var minLength: CGFloat?, direction: Axis?
    override var isSpacer: Bool { true }
    override var axis: Axis? { get { direction } set { if direction != newValue { direction = newValue; forget() } } }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let low = minLength ?? 8, size = CGSize(width: max(p.width ?? low, low), height: max(p.height ?? low, low))
        return switch direction { case .horizontal: CGSize(width: size.width, height: 0); case .vertical: CGSize(width: 0, height: size.height); case nil: size }
    }
}

/// The first version that fits; failing that, the last one.
final class FitBox: Box {
    var axes: Axis.Set = [.horizontal, .vertical]
    private func choice(_ p: ProposedViewSize) -> Box? {
        let kids = kids
        for kid in kids.dropLast() {
            let ideal = kid.size(ProposedViewSize(width: axes.contains(.horizontal) ? nil : p.width, height: axes.contains(.vertical) ? nil : p.height))
            if !axes.contains(.horizontal) || ideal.width <= (p.width ?? .infinity) + 0.01, !axes.contains(.vertical) || ideal.height <= (p.height ?? .infinity) + 0.01 { return kid }
        }
        return kids.last
    }
    override func measure(_ p: ProposedViewSize) -> CGSize { choice(p)?.size(p) ?? .zero }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let choice = choice(p)
        for kid in kids { kid.node.isHidden = kid !== choice }
        if let choice { put(choice, .center, in: rect, p) }
    }
    private var shown: Box? { kids.first { !$0.node.isHidden } }
    override func draw(_ r: Renderer) { shown?.draw(r) }
    override func hit(_ p: CGPoint) -> Box? { shown?.hit(p) }
    override var priority: Double { kids.first?.priority ?? 0 }
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat {
        guard guide.id > 2, let box = choice(p) else { return size.height * guide.part }
        return ViewDimensions(box: box, size: size, proposal: p)[guide]
    }
}

// MARK: Custom layouts

@MainActor @preconcurrency public protocol Layout: Sendable {
    associatedtype Cache = Void
    typealias Subviews = LayoutSubviews
    func makeCache(subviews: Subviews) -> Cache
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache)
}
extension Layout where Cache == Void { public func makeCache(subviews: Subviews) {} }
@MainActor public struct LayoutSubview {
    let box: Box
    public func sizeThatFits(_ p: ProposedViewSize) -> CGSize { box.size(p) }
    public func dimensions(in p: ProposedViewSize) -> ViewDimensions { ViewDimensions(box: box, size: box.size(p), proposal: p) }
    public func place(at point: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {
        let size = box.size(proposal)
        box.arrange(in: CGRect(x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height), proposal)
    }
}
public typealias LayoutSubviews = [LayoutSubview]
final class CustomBox: Box {
    var sizer: ((ProposedViewSize, LayoutSubviews) -> CGSize)?, placer: ((CGRect, ProposedViewSize, LayoutSubviews) -> Void)?
    override func measure(_ p: ProposedViewSize) -> CGSize { sizer?(p, kids.map(LayoutSubview.init)) ?? .zero }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { placer?(rect, p, kids.map(LayoutSubview.init)) }
}
/// A node with a box, with a single content.
struct Holder<Content: View, B: Box>: Primitive {
    let content: Content, configure: @MainActor (B) -> Void
    static func _update(_ node: Node, _ view: Self) {
        let box: B
        if let known = node.box as? B { box = known } else { box = B(node); node.box = box }
        view.configure(box)
        node.setChild(0, view.content)
        box.didUpdate()
    }
}
extension Layout {
    public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        Holder<V, CustomBox>(content: content()) { box in
            box.sizer = { p, views in var cache = makeCache(subviews: views); return sizeThatFits(proposal: p, subviews: views, cache: &cache) }
            box.placer = { rect, p, views in var cache = makeCache(subviews: views); placeSubviews(in: rect, proposal: p, subviews: views, cache: &cache) }
        }
    }
}

public struct HStackLayout: Sendable { var alignment: VerticalAlignment, spacing: CGFloat?
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil) { (self.alignment, self.spacing) = (alignment, spacing) } }
public struct VStackLayout: Sendable { var alignment: HorizontalAlignment, spacing: CGFloat?
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil) { (self.alignment, self.spacing) = (alignment, spacing) } }
/// A stack whose direction changes without rebuilding its content.
public struct AnyLayout: Sendable {
    let direction: Axis, alignment: Alignment, spacing: CGFloat?
    public init(_ l: HStackLayout) { (direction, alignment, spacing) = (.horizontal, Alignment(horizontal: .center, vertical: l.alignment), l.spacing) }
    public init(_ l: VStackLayout) { (direction, alignment, spacing) = (.vertical, Alignment(horizontal: l.alignment, vertical: .center), l.spacing) }
    @MainActor public func callAsFunction<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        Holder<V, StackBox>(content: content()) { ($0.direction, $0.alignment, $0.spacing) = (direction, alignment, spacing) }
    }
}
public struct HStack<Content: View>: Primitive {
    let holder: Holder<Content, StackBox>
    public init(alignment: VerticalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        holder = Holder(content: content()) { ($0.direction, $0.alignment, $0.spacing) = (.horizontal, Alignment(horizontal: .center, vertical: alignment), spacing) }
    }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}
public struct VStack<Content: View>: Primitive {
    let holder: Holder<Content, StackBox>
    public init(alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        holder = Holder(content: content()) { ($0.direction, $0.alignment, $0.spacing) = (.vertical, Alignment(horizontal: alignment, vertical: .center), spacing) }
    }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}
public typealias LazyVStack = VStack
public typealias LazyHStack = HStack
public struct ZStack<Content: View>: Primitive {
    let holder: Holder<Content, ZStackBox>
    public init(alignment: Alignment = .center, @ViewBuilder content: () -> Content) { holder = Holder(content: content()) { $0.alignment = alignment } }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}
public struct ViewThatFits<Content: View>: Primitive {
    let holder: Holder<Content, FitBox>
    public init(in axes: Axis.Set = [.horizontal, .vertical], @ViewBuilder content: () -> Content) { holder = Holder(content: content()) { $0.axes = axes } }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}
public struct Spacer: Primitive {
    let minLength: CGFloat?
    public init(minLength: CGFloat? = nil) { self.minLength = minLength }
    public static func _update(_ node: Node, _ view: Self) { let box = node.box as? SpacerBox ?? SpacerBox(node); box.minLength = view.minLength; node.box = box }
}

// MARK: Grids

final class RowBox: Box {
    var alignment: VerticalAlignment?
    override func measure(_ p: ProposedViewSize) -> CGSize { kids.reduce(.zero) { let s = $1.size(p); return CGSize(width: $0.width + s.width, height: max($0.height, s.height)) } }
}
final class GridBox: Box {
    var alignment = Alignment.center, horizontal: CGFloat = 8, vertical: CGFloat = 8
    private var rows: [[Box]] { kids.map { ($0 as? RowBox)?.kids ?? [$0] } }
    private func solve(_ p: ProposedViewSize) -> (widths: [CGFloat], heights: [CGFloat]) {
        let rows = rows, count = kids.map { ($0 as? RowBox)?.kids.count ?? 0 }.max() ?? 1
        func column(_ index: Int, _ width: CGFloat?) -> CGFloat { zip(rows, kids).reduce(0) { $1.1 is RowBox && $1.0.count > index ? max($0, $1.0[index].size(ProposedViewSize(width: width, height: nil)).width) : $0 } }
        var widths = (0..<count).map { column($0, nil) }
        if let total = p.width, total < .infinity {
            var room = total - horizontal * CGFloat(count - 1)
            let order = (0..<count).map { ($0, column($0, .infinity) - column($0, 0)) }.sorted { $0.1 < $1.1 }
            for (rank, item) in order.enumerated() { widths[item.0] = column(item.0, max(room / CGFloat(count - rank), 0)); room -= widths[item.0] }
        }
        let whole = widths.reduce(0, +) + horizontal * CGFloat(max(count - 1, 0))
        let heights = zip(rows, kids).map { row, kid in row.enumerated().reduce(CGFloat(0)) { max($0, $1.element.size(ProposedViewSize(width: kid is RowBox ? widths[$1.offset] : whole, height: nil)).height) } }
        return (widths, heights)
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let (widths, heights) = solve(p)
        return CGSize(width: widths.reduce(0, +) + horizontal * CGFloat(max(widths.count - 1, 0)), height: heights.reduce(0, +) + vertical * CGFloat(max(heights.count - 1, 0)))
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let (widths, heights) = solve(p)
        var y = rect.minY
        for (index, kid) in kids.enumerated() {
            var x = rect.minX
            let row = CGRect(x: rect.minX, y: y, width: rect.width, height: heights[index])
            if let box = kid as? RowBox {
                box.arrange(in: row, p)
                let cells = box.kids, lines = cells.enumerated().map { ViewDimensions(box: $1, size: $1.size(ProposedViewSize(width: widths[$0], height: nil)), proposal: ProposedViewSize(width: widths[$0], height: nil))[.firstTextBaseline] }
                for (column, cell) in cells.enumerated() {
                    let ask = ProposedViewSize(width: widths[column], height: (box.alignment ?? alignment.vertical).id > 2 ? nil : heights[index]), area = CGRect(x: x, y: y, width: widths[column], height: heights[index])
                    if (box.alignment ?? alignment.vertical).id > 2 {
                        put(cell, Alignment(horizontal: alignment.horizontal, vertical: .top), in: area.offsetBy(dx: 0, dy: (lines.max() ?? 0) - lines[column]), ask)
                    } else { put(cell, Alignment(horizontal: alignment.horizontal, vertical: box.alignment ?? alignment.vertical), in: area, ask) }
                    x += widths[column] + horizontal
                }
            } else { put(kid, alignment, in: row, ProposedViewSize(width: rect.width, height: heights[index])) }
            y += heights[index] + vertical
        }
    }
}
public struct Grid<Content: View>: Primitive {
    let holder: Holder<Content, GridBox>
    public init(alignment: Alignment = .center, horizontalSpacing: CGFloat? = nil, verticalSpacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        holder = Holder(content: content()) { ($0.alignment, $0.horizontal, $0.vertical) = (alignment, horizontalSpacing ?? 8, verticalSpacing ?? 8) }
    }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}
public struct GridRow<Content: View>: Primitive {
    let holder: Holder<Content, RowBox>
    public init(alignment: VerticalAlignment? = nil, @ViewBuilder content: () -> Content) { holder = Holder(content: content()) { $0.alignment = alignment } }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}

public struct GridItem: Sendable {
    public enum Size: Sendable { case fixed(CGFloat), flexible(minimum: CGFloat = 10, maximum: CGFloat = .infinity), adaptive(minimum: CGFloat, maximum: CGFloat = .infinity) }
    let size: Size, spacing: CGFloat?, alignment: Alignment?
    public init(_ size: Size = .flexible(), spacing: CGFloat? = nil, alignment: Alignment? = nil) { (self.size, self.spacing, self.alignment) = (size, spacing, alignment) }
}
final class TilesBox: Box {
    var columns: [GridItem] = [], spacing: CGFloat = 8, alignment = HorizontalAlignment.center
    private struct Column { var width: CGFloat, gap: CGFloat, alignment: Alignment }

    /// The fixed columns first; the others share the rest in order, each within its limits.
    private func solve(_ width: CGFloat) -> [Column] {
        var rest = width - columns.dropLast().reduce(0) { $0 + ($1.spacing ?? 8) }, others = 0
        for item in columns { if case .fixed(let side) = item.size { rest -= side } else { others += 1 } }
        var result: [Column] = []
        for item in columns {
            let gap = item.spacing ?? 8, alignment = item.alignment ?? Alignment(horizontal: alignment, vertical: .center)
            func share(_ low: CGFloat, _ high: CGFloat) -> CGFloat {
                let side = min(max(rest / CGFloat(others), low), max(high, low))
                rest -= side; others -= 1
                return side
            }
            switch item.size {
            case .fixed(let side): result.append(Column(width: side, gap: gap, alignment: alignment))
            case .flexible(let low, let high): result.append(Column(width: share(low, high), gap: gap, alignment: alignment))
            case .adaptive(let low, let high):
                // As many columns as its share can hold.
                let room = share(low, .infinity), count = max(Int((room + gap) / (low + gap)), 1), side = min((room - gap * CGFloat(count - 1)) / CGFloat(count), max(high, low))
                result += (0..<count).map { _ in Column(width: side, gap: gap, alignment: alignment) }
            }
        }
        return result
    }
    private func whole(_ columns: [Column]) -> CGFloat { columns.reduce(0) { $0 + $1.width } + columns.dropLast().reduce(0) { $0 + $1.gap } }
    private func heights(_ columns: [Column]) -> [CGFloat] {
        guard !columns.isEmpty else { return [] }
        let kids = kids
        return stride(from: 0, to: kids.count, by: columns.count).map { start in
            zip(kids[start...], columns).reduce(CGFloat(0)) { max($0, $1.0.size(ProposedViewSize(width: $1.1.width, height: nil)).height) }
        }
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let columns = solve(p.width == .infinity ? 1000 : p.width ?? 300), heights = heights(columns)
        // It takes all the width offered, even if its columns need less.
        let whole = whole(columns), offered = p.width == .infinity ? whole : p.width ?? whole
        return CGSize(width: max(whole, offered), height: heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let columns = solve(p.width == .infinity ? 1000 : p.width ?? 300), kids = kids
        var y = rect.minY
        for (row, height) in heights(columns).enumerated() {
            var x = rect.minX + (rect.width - whole(columns)) * alignment.part
            for (kid, column) in zip(kids[(row * columns.count)...], columns) {
                put(kid, column.alignment, in: CGRect(x: x, y: y, width: column.width, height: height), ProposedViewSize(width: column.width, height: nil))
                x += column.width + column.gap
            }
            y += height + spacing
        }
    }
}
public struct LazyVGrid<Content: View>: Primitive {
    let holder: Holder<Content, TilesBox>
    public init(columns: [GridItem], alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> Content) {
        holder = Holder(content: content()) { ($0.columns, $0.spacing, $0.alignment) = (columns, spacing ?? 8, alignment) }
    }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}

// MARK: Reading its own place

@MainActor public struct GeometryProxy {
    let box: Box
    public var size: CGSize { box.frame.size }
    /// What the view would gain by ignoring the safe area.
    public var safeAreaInsets: EdgeInsets { watched { box in
        let inside = box.frame, whole = box.extended(inside, .all)
        return EdgeInsets(top: inside.minY - whole.minY, leading: inside.minX - whole.minX, bottom: whole.maxY - inside.maxY, trailing: whole.maxX - inside.maxX)
    } }
    public func frame(in space: CoordinateSpace) -> CGRect { space == .local ? CGRect(origin: .zero, size: size) : watched { $0.globalFrame } }
    public subscript<T>(_ anchor: Anchor<T>) -> T { watched(anchor.read) }
    /// The place of another view is only certain once everything is placed: it will be read again at that point.
    private func watched<T>(_ read: @escaping @MainActor (Box) -> T) -> T {
        let value = read(box)
        (box as? ReaderBox)?.watch { box in (value as? any Equatable).map { isEqual($0, read(box)) } ?? true }
        return value
    }
}
public enum CoordinateSpace: Equatable, Sendable { case local, global, named(String) }
public struct Anchor<Value> {
    let read: @MainActor (Box) -> Value
    public struct Source { let make: @MainActor (Box) -> Anchor<Value> }
}
extension Anchor.Source where Value == CGRect {
    public static var bounds: Self { Self { source in Anchor { let a = source.globalFrame, b = $0.globalFrame; return a.offsetBy(dx: -b.minX, dy: -b.minY) } } }
}

/// Its content depends on the space received: it is only built once placed.
final class ReaderBox: Box {
    var fill: ((GeometryProxy) -> Void)?
    private var isFilled = false, filledSize = CGSize.zero
    override func measure(_ p: ProposedViewSize) -> CGSize { p.replacingUnspecifiedDimensions() }
    private var checks: [@MainActor (Box) -> Bool] = []
    func change() { isFilled = false }
    func watch(_ check: @escaping @MainActor (Box) -> Bool) {
        if checks.isEmpty { node.host.readers.append(.init(node: node) { [weak self] _ in self?.isOutdated ?? false }) }
        checks.append(check)
    }
    /// True if a place read during placement is no longer the right one.
    var isOutdated: Bool { isPlaced && !checks.allSatisfy { $0(self) } }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        if !isFilled || filledSize != rect.size { (isFilled, filledSize) = (true, rect.size); checks = []; node.host.readers.removeAll { $0.node === node }; fill?(GeometryProxy(box: self)) }
        for kid in kids { put(kid, .topLeading, in: rect, ProposedViewSize(rect.size)) }
    }
}
public struct GeometryReader<Content: View>: Primitive {
    let content: (GeometryProxy) -> Content
    public init(@ViewBuilder content: @escaping (GeometryProxy) -> Content) { self.content = content }
    public static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? ReaderBox ?? ReaderBox(node)
        node.box = box
        box.fill = { [unowned node] proxy in node.setChild(0, node.tracking { view.content(proxy) }); node.forgetItems() }
        node.refresh = { _ in box.change() }
        box.change()
    }
}
