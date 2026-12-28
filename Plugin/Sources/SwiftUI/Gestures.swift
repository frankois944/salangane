import CoreGraphics

// Fingers. Each one is followed separately: it presses a button, drags something, or scrolls, never two at once.

@MainActor public final class Touches {
    private unowned let host: Host
    init(_ host: Host) { self.host = host }

    @MainActor private final class Finger {
        let start: CGPoint, startTime: TimeInterval
        var last: CGPoint, lastTime: TimeInterval, velocity = CGVector.zero
        var press: PressBox?, taps: [PressBox] = [], drag: DragBox?, scroll: ScrollBox?, scrolls: [ScrollBox] = [], raw: ViewBox?, system: SystemViewBox?, field: FieldBox?
        var isDragging = false, isScrolling = false
        let touch = UITouch()
        init(_ p: CGPoint, _ time: TimeInterval) { (start, last, startTime, lastTime) = (p, p, time, time) }
    }
    private var fingers: [Int: Finger] = [:]
    /// An Android view asked to keep its fingers, whatever the page around it would do.
    private var areKept = false
    private var flying: [ObjectIdentifier: ScrollBox] = [:]
    var isMoving: Bool { !flying.isEmpty }

    public func down(_ id: Int, _ p: CGPoint, at time: TimeInterval) {
        let finger = Finger(p, time)
        if fingers.isEmpty { areKept = false }
        fingers[id] = finger
        var top: Box? = host.root.box
        if let layer = host.layers.last {
            if !layer.frame.contains(p), layer.kind != .cover { if layer.canDismiss { host.later { layer.dismiss() } }; host.wake(); return }
            top = layer.box
        }
        guard let hit = top?.hit(p) else { FieldBox.current?.resign(); return }
        var node: Node? = hit.node
        while let current = node {
            if let box = current.box {
                if box.env.isEnabled, finger.system == nil {
                    // A view that does nothing of a finger, such as a text, leaves it to what is around it.
                    if let box = box as? SystemViewBox, let view = box.id, finger.raw == nil, finger.press == nil, finger.drag == nil, Platform.shared.giveFinger(view, id) { finger.system = box }
                    if let box = box as? PressBox, box.isActive { if box.isSimultaneous { finger.taps.append(box) } else if finger.press == nil, finger.raw == nil { finger.press = box } }
                    if let box = box as? DragBox, box.isActive, finger.drag == nil, finger.raw == nil { finger.drag = box }
                    if let box = box as? ViewBox, finger.raw == nil, finger.press == nil { finger.raw = box }
                    if let box = box as? FieldBox { finger.field = box }
                }
                if let box = box as? ScrollBox { finger.scrolls.append(box) }
            }
            node = current.isDetached ? current.owner : current.parent
        }
        finger.scroll = finger.scrolls.first
        if finger.field == nil { FieldBox.current?.resign() }
        for scroll in finger.scrolls { flying[ObjectIdentifier(scroll)] = nil }
        finger.press?.setPressed(true)
        if let raw = finger.raw {
            finger.touch.location = p
            let others = fingers.values.filter { $0.raw === raw }
            if let scroll = finger.scroll, scroll.minimumTouches > 1, others.count >= scroll.minimumTouches {
                // Enough fingers to scroll: the view gives them all back.
                raw.view.touchesCancelled(Set(others.filter { $0 !== finger }.map(\.touch)), with: nil)
                for other in others { other.raw = nil; other.isScrolling = other === finger }
            } else { raw.view.touchesBegan([finger.touch], with: UIEvent()) }
        }
        if let drag = finger.drag, drag.minimum <= 0 { finger.isDragging = true; drag.change(finger.start, p, finger.velocity, time) }
        host.wake()
    }

    public func move(_ moved: [(id: Int, p: CGPoint)], at time: TimeInterval) {
        var raws: [ObjectIdentifier: (ViewBox, Set<UITouch>)] = [:]
        for (id, p) in moved {
            guard let finger = fingers[id], p != finger.last else { continue }
            let old = finger.last, dt = max(time - finger.lastTime, 0.001)
            finger.velocity = CGVector(dx: finger.velocity.dx * 0.4 + (p.x - old.x) / dt * 0.6, dy: finger.velocity.dy * 0.4 + (p.y - old.y) / dt * 0.6)
            (finger.last, finger.lastTime) = (p, time)
            if let raw = finger.raw { finger.touch.location = p; raws[ObjectIdentifier(raw), default: (raw, [])].1.insert(finger.touch); continue }
            if let system = finger.system, areKept || system.interaction == .nonCooperative { continue }
            if finger.isDragging { finger.drag?.change(finger.start, p, finger.velocity, time); continue }
            if finger.isScrolling { finger.scroll?.scroll(by: CGVector(dx: old.x - p.x, dy: old.y - p.y)); continue }
            let dx = p.x - finger.start.x, dy = p.y - finger.start.y, distance = hypot(dx, dy)
            guard distance > 8 else { continue }
            // The nearest one that goes this way: a row that scrolls sideways lets the page around it go up and down.
            let scroll = finger.scrolls.first { $0.canScroll && $0.minimumTouches < 2 && ($0.axis2 == .vertical ? abs(dy) > abs(dx) : abs(dx) > abs(dy)) }, canScroll = scroll != nil
            if let scroll { finger.scroll = scroll }
            let canDrag = finger.drag.map { distance >= $0.minimum } ?? false
            if canDrag, !canScroll || finger.drag!.node.depth > finger.scroll!.node.depth {
                finger.isDragging = true; cancelPress(finger); finger.drag?.change(finger.start, p, finger.velocity, time)
            } else if canScroll {
                finger.isScrolling = true; cancelPress(finger); takeBack(finger); FieldBox.current?.resign()
            } else if let press = finger.press, !press.isNear(p) { cancelPress(finger) }
        }
        for (raw, touches) in raws.values { raw.view.touchesMoved(touches, with: UIEvent()) }
        host.wake()
    }

    public func up(_ id: Int, _ p: CGPoint, at time: TimeInterval) {
        guard let finger = fingers.removeValue(forKey: id) else { return }
        if let raw = finger.raw { finger.touch.location = p; raw.view.touchesEnded([finger.touch], with: UIEvent()) }
        if finger.isDragging { finger.drag?.end(finger.start, p, finger.velocity, time) }
        if finger.isScrolling, let scroll = finger.scroll {
            if time - finger.lastTime > 0.08 { finger.velocity = .zero }
            if scroll.fling(finger.velocity) { flying[ObjectIdentifier(scroll)] = scroll }
        }
        if !finger.isDragging, !finger.isScrolling {
            for box in finger.taps where hypot(p.x - finger.start.x, p.y - finger.start.y) < 12 { box.act(p) }
            if let press = finger.press { press.setPressed(false); if press.isNear(p) { press.act(p) } }
            finger.field?.focus()
        }
        host.wake()
    }
    public func cancel() {
        for finger in fingers.values {
            cancelPress(finger)
            takeBack(finger)
            if let raw = finger.raw { raw.view.touchesCancelled([finger.touch], with: nil) }
            if finger.isDragging { finger.drag?.cancel() }
        }
        fingers = [:]
        host.wake()
    }
    public func keep(_ areKept: Bool) { self.areKept = areKept }
    /// The page takes the fingers of an Android view, all of them: it hears that they are cancelled.
    private func takeBack(_ finger: Finger) {
        guard let system = finger.system else { return }
        for other in fingers.values where other.system === system { other.system = nil }
        if let id = system.id { Platform.shared.takeFingers(id) }
    }
    private func cancelPress(_ finger: Finger) { finger.press?.setPressed(false); finger.press = nil; finger.taps = []; finger.field = nil }

    func advance(to time: TimeInterval) { for (id, box) in flying where !box.advance(to: time) { flying[id] = nil } }
}

/// A button, or a place that can be touched.
final class PressBox: Wrap {
    var isActive = true, isSimultaneous = false, isButton = false
    var action: ((CGPoint) -> Void)?, onPress: ((Bool) -> Void)?
    /// In a list, a button alone on its row responds over the whole row.
    var reach: CGRect?
    func setPressed(_ pressed: Bool) { onPress?(pressed) }
    func isNear(_ p: CGPoint) -> Bool { (reach ?? frame).insetBy(dx: -30, dy: -30).contains(local(p)) }
    func act(_ p: CGPoint) {
        guard env.isEnabled, !node.isGone else { return }
        let q = local(p)
        action?(CGPoint(x: q.x - frame.minX, y: q.y - frame.minY))
    }
    /// A button responds over its whole surface, even between its words.
    override func hit(_ p: CGPoint) -> Box? { super.hit(p) ?? (isButton && (reach ?? frame).contains(p) ? self : nil) }
}

final class DragBox: Wrap {
    var isActive = true, minimum: CGFloat = 10, takesAll = false
    var onChange: ((DragGesture.Value) -> Void)?, onEnd: ((DragGesture.Value) -> Void)?, onReset: (() -> Void)?
    private func value(_ start: CGPoint, _ p: CGPoint, _ v: CGVector, _ time: TimeInterval) -> DragGesture.Value {
        let a = local(start), b = local(p)
        return DragGesture.Value(startLocation: CGPoint(x: a.x - frame.minX, y: a.y - frame.minY), location: CGPoint(x: b.x - frame.minX, y: b.y - frame.minY), velocity: CGSize(width: v.dx, height: v.dy))
    }
    func change(_ start: CGPoint, _ p: CGPoint, _ v: CGVector, _ time: TimeInterval) { if !node.isGone { onChange?(value(start, p, v, time)) } }
    func end(_ start: CGPoint, _ p: CGPoint, _ v: CGVector, _ time: TimeInterval) { if !node.isGone { onEnd?(value(start, p, v, time)); onReset?() } }
    func cancel() { onReset?() }
    override func hit(_ p: CGPoint) -> Box? { super.hit(p) ?? (takesAll && frame.contains(p) ? self : nil) }
}

public struct Transaction2 {}
@MainActor @preconcurrency public protocol Gesture { associatedtype Value; func _install(_ box: DragBoxes) }
/// What it takes to configure a gesture without exposing the boxes.
@MainActor public struct DragBoxes { let drag: DragBox?, tap: PressBox? }

@MainActor @preconcurrency public struct DragGesture: Gesture {
    public struct Value: Equatable, Sendable {
        public var startLocation, location: CGPoint, velocity: CGSize
        public var translation: CGSize { CGSize(width: location.x - startLocation.x, height: location.y - startLocation.y) }
        public var predictedEndTranslation: CGSize { CGSize(width: translation.width + velocity.width * 0.25, height: translation.height + velocity.height * 0.25) }
        public var predictedEndLocation: CGPoint { CGPoint(x: startLocation.x + predictedEndTranslation.width, y: startLocation.y + predictedEndTranslation.height) }
    }
    let minimum: CGFloat
    private var changed: [@MainActor (Value) -> Void] = [], ended: [@MainActor (Value) -> Void] = [], reset: [@MainActor () -> Void] = []
    public init(minimumDistance: CGFloat = 10, coordinateSpace: CoordinateSpace = .local) { minimum = minimumDistance }
    public func onChanged(_ action: @escaping @MainActor (Value) -> Void) -> DragGesture { var g = self; g.changed.append(action); return g }
    public func onEnded(_ action: @escaping @MainActor (Value) -> Void) -> DragGesture { var g = self; g.ended.append(action); return g }
    public func updating<S>(_ state: GestureState<S>, body: @escaping @MainActor (Value, inout S, inout Transaction2) -> Void) -> DragGesture {
        var g = self
        g.changed.append { value in guard let box = state.box else { return }; var s = box.value, t = Transaction2(); body(value, &s, &t); box.value = s }
        g.reset.append { state.box?.value = state.initial }
        return g
    }
    public func _install(_ boxes: DragBoxes) {
        guard let box = boxes.drag else { return }
        box.minimum = minimum
        box.onChange = { value in changed.forEach { $0(value) } }
        box.onEnd = { value in ended.forEach { $0(value) } }
        box.onReset = { reset.forEach { $0() } }
    }
}
@MainActor @preconcurrency public struct SpatialTapGesture: Gesture {
    public struct Value: Equatable, Sendable { public var location: CGPoint }
    private var ended: [@MainActor (Value) -> Void] = []
    public init(count: Int = 1, coordinateSpace: CoordinateSpace = .local) {}
    public func onEnded(_ action: @escaping @MainActor (Value) -> Void) -> SpatialTapGesture { var g = self; g.ended.append(action); return g }
    public func _install(_ boxes: DragBoxes) { boxes.tap?.action = { p in ended.forEach { $0(Value(location: p)) } } }
}

extension View {
    @ViewBuilder public func gesture<G: Gesture>(_ gesture: G, isEnabled: Bool = true) -> some View {
        if G.self == DragGesture.self { boxed(DragBox.self) { $0.isActive = isEnabled; gesture._install(DragBoxes(drag: $0, tap: nil)) } }
        else { boxed(PressBox.self) { $0.isActive = isEnabled; gesture._install(DragBoxes(drag: nil, tap: $0)) } }
    }
    public func simultaneousGesture<G: Gesture>(_ gesture: G, isEnabled: Bool = true) -> some View {
        boxed(PressBox.self) { $0.isActive = isEnabled; $0.isSimultaneous = true; gesture._install(DragBoxes(drag: nil, tap: $0)) }
    }
    public func onTapGesture(count: Int = 1, perform action: @escaping @MainActor () -> Void) -> some View { boxed(PressBox.self) { $0.action = { _ in action() } } }
}

// MARK: Scrolling

final class ScrollBox: Box {
    var axis2 = Axis.vertical, showsBar = true, minimumTouches = 1, bounces = true
    private(set) var offset: CGFloat = 0
    private var length: CGFloat = 0, speed: CGFloat = 0, lastTime: TimeInterval?, goal: CGFloat?, shownUntil: TimeInterval = 0
    lazy var proxy = UIScrollView(self)
    /// For the cards of a list, left and right.
    var cardMargins: (CGFloat, CGFloat) = (0, 0)
    private var margins: EdgeInsets { var margins = env.contentMargins; margins.leading += cardMargins.0; margins.trailing += cardMargins.1; return margins }
    private var isVertical: Bool { axis2 == .vertical }
    private var before: CGFloat { isVertical ? margins.top : margins.leading }
    private var after: CGFloat { isVertical ? margins.bottom : margins.trailing }
    private var sides: CGFloat { isVertical ? margins.leading + margins.trailing : margins.top + margins.bottom }
    private func ask(_ p: ProposedViewSize) -> ProposedViewSize {
        isVertical ? ProposedViewSize(width: p.width.map { max($0 - sides, 0) }, height: nil) : ProposedViewSize(width: nil, height: p.height.map { max($0 - sides, 0) })
    }
    private func content(_ p: ProposedViewSize) -> CGSize { kids.reduce(.zero) { let s = $1.size(ask(p)); return isVertical ? CGSize(width: max($0.width, s.width), height: $0.height + s.height) : CGSize(width: $0.width + s.width, height: max($0.height, s.height)) } }
    private var room: CGFloat { isVertical ? frame.height : frame.width }
    private var highest: CGFloat { max(length - room, 0) }
    var canScroll: Bool { highest > 0.5 }

    override func measure(_ p: ProposedViewSize) -> CGSize {
        let size = content(p)
        return isVertical ? CGSize(width: size.width + sides, height: p.height ?? size.height + before + after) : CGSize(width: p.width ?? size.width + before + after, height: size.height + sides)
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let size = content(p)
        length = (isVertical ? size.height : size.width) + before + after
        var at = before
        for kid in kids {
            let s = kid.size(ask(p))
            kid.arrange(in: isVertical ? CGRect(x: rect.minX + margins.leading + (rect.width - sides - s.width) / 2, y: rect.minY + at, width: s.width, height: s.height)
                                       : CGRect(x: rect.minX + at, y: rect.minY + margins.top + (rect.height - sides - s.height) / 2, width: s.width, height: s.height), ask(p))
            at += isVertical ? s.height : s.width
        }
        offset = min(offset, highest)
    }
    func set(_ value: CGFloat) {
        let value = min(max(value, 0), highest)
        guard value != offset else { return }
        offset = value
        shownUntil = node.host.now + 1
        node.host.checksGeometry = true
        node.host.repaint()
    }
    func scroll(by d: CGVector) { goal = nil; set(offset + (isVertical ? d.dy : d.dx)) }
    func fling(_ v: CGVector) -> Bool { speed = -(isVertical ? v.dy : v.dx); lastTime = nil; return abs(speed) > 60 }
    func advance(to time: TimeInterval) -> Bool {
        let dt = min(time - (lastTime ?? time), 0.05)
        lastTime = time
        if let goal {
            let step = goal - offset
            if abs(step) < 0.7 { set(goal); self.goal = nil; return false }
            set(offset + step * min(CGFloat(dt) * 10, 1))
            return true
        }
        let old = offset
        set(offset + speed * dt)
        speed *= CGFloat(exp(-2.4 * dt))
        return abs(speed) > 12 && (dt == 0 || offset != old)
    }
    func show(_ box: Box, _ anchor: UnitPoint?, animated: Bool) {
        // Its place, not counting the scrolling already done.
        let a = box.globalFrame, b = globalFrame
        let start = (isVertical ? a.minY - b.minY : a.minX - b.minX) + offset, side = isVertical ? a.height : a.width
        let wanted: CGFloat
        if let anchor { let part = isVertical ? anchor.y : anchor.x; wanted = start + side * part - room * part }
        else if start < offset { wanted = start } else if start + side > offset + room { wanted = start + side - room } else { return }
        if animated { goal = min(max(wanted, 0), highest); lastTime = nil; node.host.move(Follower(self)) } else { set(wanted) }
    }
    private final class Follower: Moving {
        weak var box: ScrollBox?
        init(_ box: ScrollBox) { self.box = box }
        func advance(to time: TimeInterval) -> Bool { guard let box, !box.node.isGone, box.goal != nil else { return false }; return box.advance(to: time) }
    }
    override func draw(_ r: Renderer) {
        r.startsScrolling()
        r.save()
        if canScroll { r.clip(Path(shown)) }
        r.translate(isVertical ? 0 : -offset, isVertical ? -offset : 0)
        super.draw(r)
        r.restore()
        guard showsBar, canScroll, node.host.now < shownUntil else { return }
        let share = room / length, at = offset / length * room, bar = max(room * share - 8, 24)
        let rect = isVertical ? CGRect(x: frame.maxX - 6, y: frame.minY + at + 4, width: 3, height: bar) : CGRect(x: frame.minX + at + 4, y: frame.maxY - 6, width: bar, height: 3)
        r.fill(Path(roundedRect: rect, cornerRadius: 1.5), .color(Color.primary.resolved(in: env).opacity(0.35)))
    }
    override func inside(_ p: CGPoint) -> CGPoint { isVertical ? CGPoint(x: p.x, y: p.y + offset) : CGPoint(x: p.x + offset, y: p.y) }
    override func outside(_ p: CGPoint) -> CGPoint { isVertical ? CGPoint(x: p.x, y: p.y - offset) : CGPoint(x: p.x - offset, y: p.y) }
    override func hit(_ p: CGPoint) -> Box? { shown.contains(p) ? super.hit(inside(p)) ?? self : nil }
    /// It starts and stops in its frame, but what goes past it stays on the screen as far as the edge, under the bars.
    private var shown: CGRect { extended(frame, .all) }
}

public struct ScrollView<Content: View>: Primitive {
    let holder: Holder<VStack<Content>, ScrollBox>
    public init(_ axes: Axis.Set = .vertical, showsIndicators: Bool = true, @ViewBuilder content: () -> Content) {
        holder = Holder(content: VStack(spacing: 8, content: content)) { ($0.axis2, $0.showsBar) = (axes.contains(.vertical) ? .vertical : .horizontal, showsIndicators && !$0.env.hidesScrollBars) }
    }
    public static func _update(_ node: Node, _ view: Self) { Holder._update(node, view.holder) }
}
@MainActor public struct ScrollViewProxy {
    let node: Node
    public func scrollTo<ID: Hashable>(_ id: ID, anchor: UnitPoint? = nil) {
        let isAnimated = Transaction.current != nil
        // After layout: what we are looking for may have just arrived.
        node.host.later {
            @MainActor func find(_ node: Node) -> Box? {
                if let box = node.box as? AnchorBox, box.id == AnyHashable(id) { return box }
                if let key = node.key, key == AnyHashable(id), let box = node.items.first { return box }
                for child in node.children { if let box = find(child) { return box } }
                return nil
            }
            if let box = find(node) { box.node.ancestorBox(ScrollBox.self)?.show(box, anchor, animated: isAnimated) }
        }
    }
}
public struct ScrollViewReader<Content: View>: Primitive {
    let content: (ScrollViewProxy) -> Content
    public init(@ViewBuilder content: @escaping (ScrollViewProxy) -> Content) { self.content = content }
    public static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in node.setChild(0, node.tracking { view.content(ScrollViewProxy(node: node)) }) }
        node.setChild(0, node.tracking { view.content(ScrollViewProxy(node: node)) })
    }
}
