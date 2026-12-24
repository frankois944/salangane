import CoreGraphics

// Un tout petit morceau d'UIKit : des vues qui suivent plusieurs doigts, et la feuille de partage.

@MainActor public final class UITouch: Hashable {
    var location = CGPoint.zero
    init() {}
    public nonisolated static func == (a: UITouch, b: UITouch) -> Bool { a === b }
    public nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
    public func location(in view: UIView?) -> CGPoint {
        guard let box = view?.box else { return location }
        let p = box.local(location)
        return CGPoint(x: p.x - box.frame.minX, y: p.y - box.frame.minY)
    }
}
@MainActor public final class UIEvent { public func coalescedTouches(for touch: UITouch) -> [UITouch]? { nil } }
public struct NSCoder {}
public struct UIAccessibilityTraits: Sendable { public static let allowsDirectInteraction = Self() }
public struct UIColor: Sendable {
    let color: Color
    public static let clear = UIColor(.clear)
    public init(_ color: Color) { self.color = color }
    public var cgColor: Color { color }
    public func getRed(_ r: UnsafeMutablePointer<CGFloat>?, green: UnsafeMutablePointer<CGFloat>?, blue: UnsafeMutablePointer<CGFloat>?, alpha: UnsafeMutablePointer<CGFloat>?) -> Bool {
        r?.pointee = color.red; green?.pointee = color.green; blue?.pointee = color.blue; alpha?.pointee = color.alpha
        return true
    }
}

@MainActor open class UIView {
    weak var box: ViewBox?
    public let layer = CALayer()
    public var isMultipleTouchEnabled = false, isUserInteractionEnabled = true, backgroundColor: UIColor?
    public var isAccessibilityElement = false, accessibilityLabel: String?, accessibilityTraits = UIAccessibilityTraits()
    public init(frame: CGRect = .zero) {}
    public required init?(coder: NSCoder) {}
    public var bounds: CGRect { CGRect(origin: .zero, size: box?.frame.size ?? .zero) }
    public var window: UIWindow? { box == nil ? nil : .main }
    open var superview: UIView? { box?.node.ancestorBox(ScrollBox.self)?.proxy }
    open func didMoveToWindow() {}
    open func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {}
    open func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {}
}
@MainActor public final class UIScrollView: UIView {
    @MainActor public final class Pan { unowned let scroll: ScrollBox; init(_ s: ScrollBox) { scroll = s }; public var minimumNumberOfTouches: Int { get { scroll.minimumTouches } set { scroll.minimumTouches = newValue } } }
    public let panGestureRecognizer: Pan
    public var delaysContentTouches = true
    init(_ box: ScrollBox) { panGestureRecognizer = Pan(box); super.init(frame: .zero) }
    public required init?(coder: NSCoder) { nil }
    public override var superview: UIView? { nil }
}
@MainActor open class CALayer { var sublayers: [CALayer] = []; weak var parent: CALayer?; var onChange: (() -> Void)?
    public func addSublayer(_ layer: CALayer) { sublayers.append(layer); layer.parent = self }
    func changed() { onChange?(); parent?.changed() } }
@MainActor public final class CAShapeLayer: CALayer {
    public override init() {}
    public var path: CGPath? { didSet { changed() } }
    public var strokeColor: Color?, fillColor: Color?, lineWidth: CGFloat = 1, lineCap = CGLineCap.butt, lineJoin = CGLineJoin.miter
}
@MainActor public enum CATransaction { public static func begin() {}; public static func commit() {}; public static func setDisableActions(_ off: Bool) {} }

@MainActor public final class UIWindow { static let main = UIWindow(); public var rootViewController: UIViewController? = UIViewController() }
@MainActor open class UIViewController {
    public init() {}
    public var presentedViewController: UIViewController? { nil }
    public var isBeingDismissed: Bool { false }
    public var popoverPresentationController: Popover? { nil }
    @MainActor public final class Popover { public var sourceView: UIView?, sourceRect = CGRect.zero }
    public func present(_ controller: UIViewController, animated: Bool) { if let sheet = controller as? UIActivityViewController { Platform.shared.share(sheet.files) } }
}
@MainActor public final class UIActivityViewController: UIViewController { let files: [URL]; public init(activityItems: [Any], applicationActivities: [Any]?) { files = activityItems.compactMap { $0 as? URL }; super.init() } }
@MainActor public final class UIApplication {
    public static let shared = UIApplication()
    /// Reconnue par Android, qui ouvre la page de l'app dans les réglages du système.
    public nonisolated static let openSettingsURLString = "app-settings:"
    public var isIdleTimerDisabled = false { didSet { Platform.shared.keepAwake(isIdleTimerDisabled) } }
}

@MainActor @preconcurrency public struct UIViewRepresentableContext<R> { public let environment: EnvironmentValues }
@MainActor @preconcurrency public protocol UIViewRepresentable: Primitive {
    associatedtype UIViewType: UIView
    associatedtype Coordinator = Void
    typealias Context = UIViewRepresentableContext<Self>
    func makeUIView(context: Context) -> UIViewType
    func updateUIView(_ view: UIViewType, context: Context)
    static func dismantleUIView(_ view: UIViewType, coordinator: Coordinator)
}
extension UIViewRepresentable {
    public static func dismantleUIView(_ view: UIViewType, coordinator: Coordinator) {}
    public static func _update(_ node: Node, _ view: Self) {
        var view = view
        Fields.of(Self.self).install(&view, node, from: 1)
        let context = UIViewRepresentableContext<Self>(environment: node.env), box: ViewBox
        if let known = node.box as? ViewBox { box = known } else {
            box = ViewBox(node)
            node.box = box
            let made = view.makeUIView(context: context)
            box.view = made
            made.box = box
            made.layer.onChange = { [weak node] in node?.host.repaint() }
            node.onRemove.append { if let nothing = () as? Coordinator { dismantleUIView(made, coordinator: nothing) } }
            node.host.later { if !node.isGone { made.didMoveToWindow() } }
        }
        if let known = box.view as? UIViewType { view.updateUIView(known, context: context) }
    }
}
final class ViewBox: Box {
    var view: UIView! = nil
    override func measure(_ p: ProposedViewSize) -> CGSize { p.replacingUnspecifiedDimensions(by: .zero) }
    override func hit(_ p: CGPoint) -> Box? { view.isUserInteractionEnabled && frame.contains(p) ? self : nil }
    override func draw(_ r: Renderer) {
        for case let layer as CAShapeLayer in view.layer.sublayers {
            guard let path = layer.path else { continue }
            r.save()
            r.translate(frame.minX, frame.minY)
            if let fill = layer.fillColor { r.fill(path.path, .color(fill)) }
            if let stroke = layer.strokeColor { r.stroke(path.path, .color(stroke), StrokeStyle(lineWidth: layer.lineWidth, lineCap: layer.lineCap, lineJoin: layer.lineJoin)) }
            r.restore()
        }
    }
}

// L'app elle-même

@MainActor @preconcurrency public protocol App { associatedtype Body: Scene; init(); @SceneBuilder var body: Body { get } }
@MainActor @preconcurrency public protocol Scene { var _view: AnyView { get } }
@resultBuilder public enum SceneBuilder { public static func buildBlock<S: Scene>(_ scene: S) -> S { scene } }
public struct WindowGroup<Content: View>: Scene { let content: () -> Content; public init(@ViewBuilder content: @escaping () -> Content) { self.content = content }; public var _view: AnyView { AnyView(content()) } }
extension App {
    /// Android décide du moment : il n'y a pas de boucle à lancer ici, seulement l'app à retenir.
    public static func main() { Launch.root = AnyView(AppRoot(app: Self())) }
}
/// L'app se refait comme une vue : ses `@State` et ce qu'elle lit sont suivis.
struct AppRoot<A: App>: Primitive {
    let app: A
    static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }
    private static func evaluate(_ node: Node, _ view: Self) {
        var app = view.app
        Fields.of(A.self).install(&app, node)
        node.setChild(0, node.tracking { app.body._view })
    }
}
