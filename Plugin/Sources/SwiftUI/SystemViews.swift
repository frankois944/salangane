import CoreGraphics

// Views of Android in the middle of a page. This module knows no Java: a view is a number, given by Kotlin (`HostedViews.kt`).
// `AndroidViewRepresentable`, in `SalanganeKotlin`, is what an app writes.

/// Who gets the fingers put down on an Android view, when the page around it can scroll.
public enum AndroidViewInteraction: Sendable {
    /// The view, until the page scrolls: it is then told that its fingers are cancelled. A view that asks Android to keep them (`requestDisallowInterceptTouchEvent`), as a slider does, keeps them.
    case cooperative
    /// The view alone. For what moves in every direction: a map, a web page.
    case nonCooperative
}

@MainActor @preconcurrency public struct SystemViewContext<Representable: SystemViewRepresentable> {
    public let coordinator: Representable.Coordinator, environment: EnvironmentValues
}

/// Everything `AndroidViewRepresentable` does, but the way a view gets its number.
@MainActor @preconcurrency public protocol SystemViewRepresentable: Primitive {
    associatedtype AndroidViewType
    associatedtype Coordinator = Void
    /// Not `Context`, as Apple calls it: that is a class of Android, which these files import.
    typealias ViewContext = SystemViewContext<Self>
    /// Called once, and again when Android creates its page again: the old view cannot live in the new one.
    func makeView(context: ViewContext) -> AndroidViewType
    /// Called after `makeView`, then each time a value it reads changes.
    func updateView(_ view: AndroidViewType, context: ViewContext)
    /// The view has left the page for good.
    static func dismantleView(_ view: AndroidViewType, coordinator: Coordinator)
    func makeCoordinator() -> Coordinator
    /// `nil`: Android measures the view.
    func sizeThatFits(_ proposal: ProposedViewSize, view: AndroidViewType, context: ViewContext) -> CGSize?
    var interaction: AndroidViewInteraction { get }
    /// Puts the view in the page, and gives its number.
    static func _add(_ view: AndroidViewType) -> Int32
}
extension SystemViewRepresentable where Coordinator == Void { public func makeCoordinator() {} }
extension SystemViewRepresentable {
    public static func dismantleView(_ view: AndroidViewType, coordinator: Coordinator) {}
    public func sizeThatFits(_ proposal: ProposedViewSize, view: AndroidViewType, context: ViewContext) -> CGSize? { nil }
    public var interaction: AndroidViewInteraction { .cooperative }

    public static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }
    private static func evaluate(_ node: Node, _ view: Self) {
        var view = view
        Fields.of(Self.self).install(&view, node)
        let box: SystemViewBox
        if let known = node.box as? SystemViewBox { box = known } else {
            box = SystemViewBox(node)
            node.box = box
            node.onRemove.append { box.release() }
        }
        let made: Made<Self>
        if let known = box.made as? Made<Self> { made = known } else {
            // The app goes on without a page: the view will be made in the next one.
            guard node.host.hasPage else { node.host.waitingViews.append(node); return }
            let coordinator = view.makeCoordinator()
            made = Made(view: view.makeView(context: ViewContext(coordinator: coordinator, environment: node.env)), coordinator: coordinator)
            box.keep(made, id: _add(made.view)) { dismantleView(made.view, coordinator: made.coordinator) }
        }
        let context = ViewContext(coordinator: made.coordinator, environment: node.env)
        box.interaction = view.interaction
        box.sizer = { view.sizeThatFits($0, view: made.view, context: context) }
        node.tracking { view.updateView(made.view, context: context) }
        node.host.placesViews = true
    }
}
private final class Made<R: SystemViewRepresentable> {
    let view: R.AndroidViewType, coordinator: R.Coordinator
    init(view: R.AndroidViewType, coordinator: R.Coordinator) { (self.view, self.coordinator) = (view, coordinator) }
}

final class SystemViewBox: Box {
    private(set) var id: Int32?, made: AnyObject?
    private var dismantle: () -> Void = {}
    var interaction = AndroidViewInteraction.cooperative
    var sizer: (ProposedViewSize) -> CGSize? = { _ in nil }

    func keep(_ made: AnyObject, id: Int32, dismantle: @escaping () -> Void) {
        (self.made, self.id, self.dismantle) = (made, id, dismantle)
        node.host.systemViews[id] = self
    }
    func release() {
        guard let id else { return }
        node.host.systemViews[id] = nil
        Platform.shared.removeView(id)
        dismantle()
        // Nothing here may hold the view any more: it would hold its page.
        (self.id, made, dismantle, sizer) = (nil, nil, {}, { _ in nil })
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        if let size = sizer(p) { return size }
        // Android notes what it measures in the view itself: its real size has to be said again.
        node.host.placesViews = true
        return id.map { Platform.shared.measureView($0, p) } ?? .zero
    }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
    override func draw(_ r: Renderer) {
        guard let id else { return }
        r.view(id, frame.origin)
        node.host.shownViews.append(.init(id: id, matrix: matrix, size: frame.size))
    }
    /// From its own coordinates to those of the screen.
    private var matrix: CGAffineTransform {
        let o = global(.zero), x = global(CGPoint(x: 1, y: 0)), y = global(CGPoint(x: 0, y: 1))
        return CGAffineTransform(a: x.x - o.x, b: x.y - o.y, c: y.x - o.x, d: y.y - o.y, tx: o.x, ty: o.y)
    }
    private func global(_ p: CGPoint) -> CGPoint { screen(CGPoint(x: frame.minX + p.x, y: frame.minY + p.y)) }
}

extension Host {
    /// An Android view changed its size by itself, after a new text for example. `updateView` has nothing to do with it.
    public func viewResized(_ id: Int32) { if let box = systemViews[id] { resized.append(box.node); wake() } }
    /// Android closes the page: its views go with it, and the state of the app stays.
    public func releaseViews() {
        hasPage = false
        for box in Array(systemViews.values) { box.release(); waitingViews.append(box.node) }
    }
    /// Android has a new page: the views are made again there. The old one can still be open.
    public func remakeViews() {
        releaseViews()
        hasPage = true
        waitingViews.forEach { $0.setNeedsUpdate() }
        waitingViews = []
    }
    /// Once everything is drawn: Kotlin puts each view where its drawing expects it, and hides the others.
    func placeViews() {
        if placesViews || shownViews != placedViews { Platform.shared.placeViews(shownViews) }
        (placedViews, placesViews) = (shownViews, false)
    }
}
