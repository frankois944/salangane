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
    /// The middle of the capitals of the first line, on which Apple centers the icon of a label.
    static let capitals = Self(id: 5)
    var part: CGFloat { id < 3 ? CGFloat(id) / 2 : self == .capitals ? 0.5 : 1 } }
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
    public subscript(_ guide: HorizontalAlignment) -> CGFloat { self[explicit: guide] ?? size.width * guide.part }
    public subscript(_ guide: VerticalAlignment) -> CGFloat { self[explicit: guide] ?? size.height * guide.part }
    /// Only if a guide or a text says where it is.
    public subscript(explicit guide: HorizontalAlignment) -> CGFloat? { box.guide(Guide(guide), size, proposal) }
    public subscript(explicit guide: VerticalAlignment) -> CGFloat? { box.guide(Guide(guide), size, proposal) }
}
/// One of the lines views can be aligned on.
struct Guide: Hashable {
    private let id: Int
    init(_ guide: HorizontalAlignment) { id = guide.id }
    init(_ guide: VerticalAlignment) { id = 10 + guide.id }
    var isAcross: Bool { id < 10 }
    /// Texts have some of their own. The others only come from `alignmentGuide`.
    var isText: Bool { id > 12 }
    /// The one of several views: from the top, the first line of text; the last one from the bottom.
    func merged(_ values: [CGFloat]) -> CGFloat? { self == Guide(.lastTextBaseline) ? values.max() : values.min() }
}
/// Views placed on a common line: what is before it, what is after, and where it crosses each of them.
struct Lineup {
    private(set) var before: CGFloat = 0, after: CGFloat = 0, each: [CGFloat] = []
    /// `startsAtTheLine`: the line stays inside, even if all the views are on the same side of it.
    init(_ views: [(at: CGFloat, whole: CGFloat)], startsAtTheLine: Bool) {
        // Infinity times zero is not a number.
        guard views.allSatisfy({ $0.whole < .infinity }) else { (after, each) = (.infinity, views.map { _ in 0 }); return }
        each = views.map(\.at)
        (before, after) = (each.max() ?? 0, views.map { $0.whole - $0.at }.max() ?? 0)
        if startsAtTheLine { (before, after) = (max(before, 0), max(after, 0)) }
    }
}

/// A place on the screen: it is measured, placed and drawn.
@MainActor public class Box {
    /// The node cuts this link when it leaves (`Node.remove`): a box still held elsewhere, by a finger that is down, stays readable.
    final let node: Node
    private var sizes: [(proposal: ProposedViewSize, size: CGSize)] = [], lines: [(guide: Guide, size: CGSize, proposal: ProposedViewSize, value: CGFloat?)] = []
    final var frame = CGRect.zero
    final var proposal = ProposedViewSize.unspecified
    final var isPlaced = false
    private var isStale = true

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

    final func forget() { (sizes, lines) = ([], []); isStale = true }
    /// Redoes the measurements already requested, guides included. Returns false if one of them changed.
    final func measuresHold() -> Bool {
        let old = (sizes: sizes, lines: lines)
        forget()
        guard !old.sizes.isEmpty, isPresent else { return false }
        return old.sizes.allSatisfy { size($0.proposal) == $0.size } && old.lines.allSatisfy { guide($0.guide, $0.size, $0.proposal) == $0.value }
    }
    final func size(_ proposal: ProposedViewSize) -> CGSize {
        for known in sizes where known.proposal == proposal { return known.size }
        let size = measure(proposal)
        if sizes.count > 11 { sizes.removeFirst(4) }
        sizes.append((proposal, size))
        return size
    }
    /// Where a guide is, from the top or the leading edge, once the box has this size. Nil when nothing says it: it is then where it always is, in the middle for example.
    final func guide(_ guide: Guide, _ size: CGSize, _ proposal: ProposedViewSize) -> CGFloat? {
        for known in lines where known.guide == guide && known.size == size && known.proposal == proposal { return known.value }
        let value = measure(guide, size, proposal)
        if lines.count > 11 { lines.removeFirst(4) }
        lines.append((guide, size, proposal, value))
        return value
    }
    final func arrange(in rect: CGRect, _ proposal: ProposedViewSize) {
        guard isStale || rect != frame || proposal != self.proposal || !isPlaced else { return }
        (frame, self.proposal, isPlaced, isStale) = (rect, proposal, true, false)
        place(in: rect, proposal)
    }
    /// Places a child at its size, in this rectangle. `followsGuides`: what `alignmentGuide` says of the child moves it.
    final func put(_ box: Box, _ alignment: Alignment, in rect: CGRect, _ proposal: ProposedViewSize, followsGuides: Bool = false) {
        let size = box.size(proposal)
        box.arrange(in: CGRect(origin: corner(box, alignment, in: rect, proposal, followsGuides: followsGuides), size: size), proposal)
    }
    /// Where `put` places it.
    final func corner(_ box: Box, _ alignment: Alignment, in rect: CGRect, _ proposal: ProposedViewSize, followsGuides: Bool) -> CGPoint {
        let size = box.size(proposal), d = ViewDimensions(box: box, size: size, proposal: proposal), h = alignment.horizontal, v = alignment.vertical
        return CGPoint(x: rect.minX + rect.width * h.part - (followsGuides ? d[h] : size.width * h.part), y: rect.minY + rect.height * v.part - (followsGuides ? d[v] : size.height * v.part))
    }

    func measure(_ p: ProposedViewSize) -> CGSize { .zero }
    func place(in rect: CGRect, _ p: ProposedViewSize) {}
    func draw(_ r: Renderer) { for kid in kids { kid.draw(r) } }
    func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { nil }
    /// The part of its place it leaves to its content, which can choose to ignore these margins.
    var pageMargins: (inside: CGRect, whole: CGRect)? { nil }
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
    /// The other way round.
    final func screen(_ p: CGPoint) -> CGPoint { ancestors.reduce(p) { $1.outside($0) } }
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
    /// The place of what it holds, once it has this one. With an alignment, the guides of the content count.
    struct Room { let rect: CGRect, proposal: ProposedViewSize; var alignment: Alignment? }
    func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room { Room(rect: rect, proposal: p) }
    override func measure(_ p: ProposedViewSize) -> CGSize { innerSize(p) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let room = room(rect, p)
        for kid in kids { put(kid, room.alignment ?? .center, in: room.rect, room.proposal, followsGuides: room.alignment != nil) }
    }
    /// The guides of what it holds are its own.
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        guard let inner else { return nil }
        let room = room(CGRect(origin: .zero, size: size), p)
        guard let value = inner.guide(guide, inner.size(room.proposal), room.proposal) else { return nil }
        let corner = corner(inner, room.alignment ?? .center, in: room.rect, room.proposal, followsGuides: room.alignment != nil)
        return value + (guide.isAcross ? corner.x : corner.y)
    }
}

/// The top of a tree: the whole screen, or a sheet.
final class LayerBox: Box {
    weak var layer: Layer?
    override func measure(_ p: ProposedViewSize) -> CGSize { layer == nil ? p.replacingUnspecifiedDimensions() : kids.first?.size(p) ?? .zero }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let safe = isScreen ? node.host.safeRect : rect
        for kid in kids { put(kid, .center, in: safe, ProposedViewSize(safe.size)) }
    }
    private var isScreen: Bool { node === node.host.root || layer?.kind == .cover }
    override var pageMargins: (inside: CGRect, whole: CGRect)? {
        if isScreen { return (node.host.safeRect, CGRect(origin: .zero, size: node.host.size)) }
        // A phone sheet goes below the system bar, not its content.
        return layer.map { (frame, $0.frame) }
    }
    /// Without a bar, what goes up under the clock is blurred, more and more.
    override func draw(_ r: Renderer) {
        let safe = node.host.safeRect
        guard isScreen, safe.minY > 0, isScrolled(under: safe.minY) else { return super.draw(r) }
        r.glass(.clock, CGRect(x: 0, y: 0, width: node.host.size.width, height: safe.minY), over: Color.page(env, in: layer)) { super.draw(r) }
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
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room {
        Room(rect: CGRect(x: rect.minX + insets.leading, y: rect.minY + insets.top, width: rect.width - insets.leading - insets.trailing, height: rect.height - insets.top - insets.bottom), proposal: less(p))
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
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room { Room(rect: rect, proposal: inner(p), alignment: alignment) }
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
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room {
        Room(rect: rect, proposal: ProposedViewSize(width: p.width == nil && maxWidth == nil && minWidth == nil ? inner(p).width : rect.width, height: p.height == nil && maxHeight == nil && minHeight == nil ? inner(p).height : rect.height), alignment: alignment)
    }
}

final class FixedSizeBox: Wrap {
    var horizontal = true, vertical = true
    private func free(_ p: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: horizontal ? nil : p.width, height: vertical ? nil : p.height) }
    override func measure(_ p: ProposedViewSize) -> CGSize { innerSize(free(p)) }
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room { Room(rect: rect, proposal: free(p)) }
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
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room { Room(rect: rect, proposal: inner(p)) }
}

final class PositionBox: Wrap {
    var point = CGPoint.zero
    override func measure(_ p: ProposedViewSize) -> CGSize { let size = innerSize(p); return CGSize(width: p.width ?? size.width, height: p.height ?? size.height) }
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room { Room(rect: CGRect(x: rect.minX + point.x, y: rect.minY + point.y, width: 0, height: 0), proposal: p) }
}

final class PriorityBox: Wrap { var value = 0.0; override var priority: Double { value } }
final class TagBox: Wrap { var value: AnyHashable?; override var tag: AnyHashable? { value } }
final class AnchorBox: Wrap { var id: AnyHashable? }
/// A sign next to a text, whose own line does not count.
final class SignBox: Wrap { override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { nil } }
/// A control without a text: for Apple, its first line is its top, and its last one its bottom.
final class ControlBox: Wrap {
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { guide == Guide(.firstTextBaseline) ? 0 : guide == Guide(.lastTextBaseline) ? size.height : nil }
}
/// What `alignmentGuide` says of a view. Several of them, one after the other, are as many boxes.
final class GuideBox: Wrap {
    var guides: [Guide: (ViewDimensions) -> CGFloat] = [:]
    /// What a guide reads, itself included, is as it was before.
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        guard let value = guides[guide], let inner = kids.first else { return super.measure(guide, size, p) }
        return value(ViewDimensions(box: inner, size: size, proposal: p))
    }
}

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
        // The guides of the view say where to put what is added to it. Several views are first centered on each other.
        let extra = extra, whole = ProposedViewSize(rect.size), d = ViewDimensions(box: self, size: rect.size, proposal: p), h = alignment.horizontal, v = alignment.vertical
        let line = CGRect(x: rect.minX + d[h], y: rect.minY + d[v], width: 0, height: 0)
        guard extra.count > 1 else { extra.first.map { put($0, alignment, in: line, whole, followsGuides: true) }; return }
        let group = extra.map { $0.size(whole) }.reduce(CGSize.zero) { CGSize(width: max($0.width, $1.width), height: max($0.height, $1.height)) }
        for box in extra { put(box, .center, in: CGRect(x: line.minX - group.width * h.part, y: line.minY - group.height * v.part, width: group.width, height: group.height), whole) }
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
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { main.first?.guide(guide, size, p) }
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
        var rect = rect, edges = edges, node = self.node.parent
        while let current = node {
            if let margins = current.box?.pageMargins { rect = Self.grown(rect, from: margins.inside, to: margins.whole, edges) }
            // What scrolls has these margins inside itself: nothing is left of them for its content.
            if let scroll = current.box as? ScrollBox { edges.subtract(scroll.axis2 == .vertical ? .vertical : .horizontal) }
            if current.box is LayerBox || current.isDetached { break }
            node = current.parent
        }
        return rect
    }
    /// Has a page that starts at this height been scrolled up, behind what is above it?
    func isScrolled(under top: CGFloat) -> Bool {
        if let scroll = self as? ScrollBox { return scroll.axis2 == .vertical && scroll.offset > 0 && scroll.frame.minY > top - 0.6 && scroll.extended(scroll.frame, .top).minY < top - 0.6 }
        if let navigation = self as? NavigationBox, navigation.showsBar { return false }
        return kids.contains { !$0.node.isHidden && $0.isScrolled(under: top) }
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
/// A bar at the edge of a view, which gives up that much room but can go on under it.
final class InsetBox: Box {
    var edge = VerticalEdge.bottom, alignment = HorizontalAlignment.center, spacing: CGFloat = 0
    private var main: [Box] { node.children.first?.items ?? [] }
    private var bar: [Box] { node.children.count > 1 ? node.children[1].items : [] }
    private var inside = CGRect.zero
    override var pageMargins: (inside: CGRect, whole: CGRect)? { (inside, frame) }
    override var isPresent: Bool { !main.isEmpty }
    private func size(_ boxes: [Box], _ p: ProposedViewSize) -> CGSize { boxes.reduce(.zero) { let s = $1.size(p); return CGSize(width: max($0.width, s.width), height: max($0.height, s.height)) } }
    /// What the bar takes, and what is left.
    private func shares(_ p: ProposedViewSize) -> (bar: CGFloat, rest: ProposedViewSize) {
        let height = bar.isEmpty ? 0 : size(bar, ProposedViewSize(width: p.width, height: nil)).height + spacing
        return (height, ProposedViewSize(width: p.width, height: p.height.map { max($0 - height, 0) }))
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let (height, rest) = shares(p), content = size(main, rest)
        return CGSize(width: max(content.width, size(bar, ProposedViewSize(width: p.width, height: nil)).width), height: content.height + height)
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let (height, rest) = shares(p)
        inside = CGRect(x: rect.minX, y: rect.minY + (edge == .top ? height : 0), width: rect.width, height: max(rect.height - height, 0))
        for box in main { put(box, .center, in: inside, rest) }
        for box in bar { put(box, Alignment(horizontal: alignment, vertical: edge == .top ? .top : .bottom), in: rect, ProposedViewSize(width: p.width, height: nil)) }
    }
    override func draw(_ r: Renderer) { for box in main + bar { box.draw(r) } }
    override func hit(_ p: CGPoint) -> Box? { for box in (main + bar).reversed() { if let hit = box.hit(p) { return hit } }; return nil }
}
final class SafeAreaBox: Wrap {
    var edges = Edge.Set.all
    override func room(_ rect: CGRect, _ p: ProposedViewSize) -> Room {
        let full = extended(rect, edges)
        return Room(rect: full, proposal: full == rect ? p : ProposedViewSize(full.size))
    }
    /// Its content may be larger than itself: Apple keeps its guides inside.
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { nil }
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
        for kid in kids { kid.axis = direction }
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

    /// Where each view goes across the stack. Alone, it is the stack.
    private func lines(_ kids: [Box], _ shares: [ProposedViewSize]) -> Lineup {
        Lineup(zip(kids, shares).map { kid, share in
            let size = kid.size(share), d = ViewDimensions(box: kid, size: size, proposal: share)
            return direction == .horizontal ? (d[alignment.vertical], size.height) : (d[alignment.horizontal], size.width)
        }, startsAtTheLine: kids.count > 1)
    }

    override func measure(_ p: ProposedViewSize) -> CGSize {
        let kids = kids, shares = shares(kids, p), line = lines(kids, shares)
        let length = zip(kids, shares).reduce(0) { $0 + along($1.0.size($1.1)) } + zip(kids, kids.dropFirst()).reduce(0) { $0 + gap($1.0, $1.1) }
        return direction == .horizontal ? CGSize(width: length, height: line.before + line.after) : CGSize(width: line.before + line.after, height: length)
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let kids = kids, shares = shares(kids, p), line = lines(kids, shares)
        var at = direction == .horizontal ? rect.minX : rect.minY
        for (index, kid) in kids.enumerated() {
            let size = kid.size(shares[index]), across = line.before - line.each[index]
            kid.arrange(in: direction == .horizontal ? CGRect(x: at, y: rect.minY + across, width: size.width, height: size.height) : CGRect(x: rect.minX + across, y: at, width: size.width, height: size.height), shares[index])
            at += along(size) + (index + 1 < kids.count ? gap(kid, kids[index + 1]) : 0)
        }
    }
    /// With several views, only the lines of texts are left.
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        let kids = kids
        guard guide.isText || kids.count == 1 else { return nil }
        let shares = shares(kids, p), line = lines(kids, shares)
        var values: [CGFloat] = [], top: CGFloat = 0
        for (index, kid) in kids.enumerated() {
            let size = kid.size(shares[index])
            if let value = kid.guide(guide, size, shares[index]) { values.append(value + (kids.count == 1 ? 0 : direction == .horizontal ? line.before - line.each[index] : top)) }
            top += size.height + (index + 1 < kids.count ? gap(kid, kids[index + 1]) : 0)
        }
        return guide.merged(values)
    }
}

final class ZStackBox: Box {
    var alignment = Alignment.center
    override var isPresent: Bool { !kids.isEmpty }
    /// Its views share a line in both directions: guides can push them apart, and make it larger than each of them.
    private func lines(_ kids: [Box], _ p: ProposedViewSize) -> (across: Lineup, down: Lineup) {
        let all = kids.map { ViewDimensions(box: $0, size: $0.size(p), proposal: p) }
        return (Lineup(all.map { ($0[alignment.horizontal], $0.width) }, startsAtTheLine: false), Lineup(all.map { ($0[alignment.vertical], $0.height) }, startsAtTheLine: false))
    }
    override func measure(_ p: ProposedViewSize) -> CGSize { let (across, down) = lines(kids, p); return CGSize(width: across.before + across.after, height: down.before + down.after) }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let kids = kids, (across, down) = lines(kids, p)
        for (index, kid) in kids.enumerated() { kid.arrange(in: CGRect(origin: CGPoint(x: rect.minX + across.before - across.each[index], y: rect.minY + down.before - down.each[index]), size: kid.size(p)), p) }
    }
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        let kids = kids
        guard guide.isText || kids.count == 1 else { return nil }
        let down = guide.isText ? lines(kids, p).down : nil
        return guide.merged(kids.enumerated().compactMap { index, kid in kid.guide(guide, kid.size(p), p).map { $0 + (down.map { $0.before - $0.each[index] } ?? 0) } })
    }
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
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { choice(p)?.guide(guide, size, p) }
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
    /// To know where it would go, without placing it.
    var note: ((CGRect, ProposedViewSize) -> Void)?
    public func sizeThatFits(_ p: ProposedViewSize) -> CGSize { box.size(p) }
    public func dimensions(in p: ProposedViewSize) -> ViewDimensions { ViewDimensions(box: box, size: box.size(p), proposal: p) }
    public func place(at point: CGPoint, anchor: UnitPoint = .topLeading, proposal: ProposedViewSize) {
        let size = box.size(proposal)
        let rect = CGRect(x: point.x - size.width * anchor.x, y: point.y - size.height * anchor.y, width: size.width, height: size.height)
        if let note { note(rect, proposal) } else { box.arrange(in: rect, proposal) }
    }
}
public typealias LayoutSubviews = [LayoutSubview]
final class CustomBox: Box {
    var sizer: ((ProposedViewSize, LayoutSubviews) -> CGSize)?, placer: ((CGRect, ProposedViewSize, LayoutSubviews) -> Void)?
    override func measure(_ p: ProposedViewSize) -> CGSize { sizer?(p, kids.map { LayoutSubview(box: $0) }) ?? .zero }
    override func place(in rect: CGRect, _ p: ProposedViewSize) { placer?(rect, p, kids.map { LayoutSubview(box: $0) }) }
    /// Only its own code knows where its texts go.
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        guard guide.isText else { return nil }
        var values: [CGFloat] = []
        placer?(CGRect(origin: .zero, size: size), p, kids.map { kid in LayoutSubview(box: kid) { rect, proposal in if let value = kid.guide(guide, rect.size, proposal) { values.append(value + rect.minY) } } })
        return guide.merged(values)
    }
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
    /// Each cell, the room it has, and what it is offered.
    private func cells(in rect: CGRect, _ p: ProposedViewSize) -> [(box: Box, alignment: Alignment, room: CGRect, proposal: ProposedViewSize)] {
        let (widths, heights) = solve(p)
        var y = rect.minY, result: [(box: Box, alignment: Alignment, room: CGRect, proposal: ProposedViewSize)] = []
        for (index, kid) in kids.enumerated() {
            var x = rect.minX
            let height = heights[index]
            if let row = kid as? RowBox {
                let kids = row.kids, down = row.alignment ?? alignment.vertical, isText = Guide(down).isText
                func offer(_ column: Int) -> ProposedViewSize { ProposedViewSize(width: widths[column], height: isText ? nil : height) }
                // On a line of text, the cell that goes the lowest ends with the row. The bottom of the room is that line.
                let line = !isText ? height : height - Lineup(kids.enumerated().map { index, cell in
                    let d = ViewDimensions(box: cell, size: cell.size(offer(index)), proposal: offer(index))
                    return (d[down], d.height)
                }, startsAtTheLine: false).after
                for (column, cell) in kids.enumerated() {
                    result.append((cell, Alignment(horizontal: alignment.horizontal, vertical: down), CGRect(x: x, y: y, width: widths[column], height: line), offer(column)))
                    x += widths[column] + horizontal
                }
            } else { result.append((kid, alignment, CGRect(x: x, y: y, width: rect.width, height: height), ProposedViewSize(width: rect.width, height: height))) }
            y += height + vertical
        }
        return result
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let heights = solve(p).heights
        var y = rect.minY
        for (kid, height) in zip(kids, heights) { if kid is RowBox { kid.arrange(in: CGRect(x: rect.minX, y: y, width: rect.width, height: height), p) }; y += height + vertical }
        for cell in cells(in: rect, p) { put(cell.box, cell.alignment, in: cell.room, cell.proposal, followsGuides: true) }
    }
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        guard guide.isText else { return nil }
        return guide.merged(cells(in: CGRect(origin: .zero, size: size), p).compactMap { cell in
            cell.box.guide(guide, cell.box.size(cell.proposal), cell.proposal).map { $0 + corner(cell.box, cell.alignment, in: cell.room, cell.proposal, followsGuides: true).y }
        })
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
