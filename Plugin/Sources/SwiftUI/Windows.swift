import CoreGraphics

// What opens on top of the page: sheets, popovers, alerts, menus. Then navigation and its bar.

@MainActor final class Layer: Moving {
    enum Kind { case sheet, cover, popover, alert, menu }
    let node: Node, kind: Kind
    var box: Box { node.box! }
    var dismiss: () -> Void = {}
    weak var source: Node?
    var background: (any ShapeStyle)?, scheme: ColorScheme?, sizing: (any PresentationSizing)?, canDismiss = true
    private(set) var frame = CGRect.zero
    private var start: TimeInterval?, appearance = 0.0

    init(_ node: Node, _ kind: Kind) { (self.node, self.kind) = (node, kind); node.host.layers.append(self); node.host.move(self); node.host.repaint(); node.host.touches.cancel() }
    func remove() { node.host.layers.removeAll { $0 === self }; node.host.repaint() }
    func advance(to time: TimeInterval) -> Bool {
        let begin = start ?? time
        start = begin
        appearance = min((time - begin) / 0.22, 1)
        return appearance < 1
    }

    private var isNarrow: Bool { node.host.size.width < 600 }

    func arrange() {
        let host = node.host, safe = host.safeRect, old = frame
        switch kind {
        case .cover: frame = CGRect(origin: .zero, size: host.size)
        case .sheet where isNarrow:
            // On a phone, the sheet rises from the bottom and takes the full width.
            frame = CGRect(x: 0, y: safe.minY, width: host.size.width, height: host.size.height - safe.minY)
        case .sheet:
            let room = CGSize(width: safe.width - 40, height: safe.height - 32)
            let wanted = sizing?.proposedSize(for: PresentationSizingRoot(box: box), context: PresentationSizingContext()) ?? ProposedViewSize(width: 704, height: 860)
            let size = CGSize(width: min(wanted.width ?? 704, room.width), height: min(wanted.height ?? 860, room.height))
            frame = CGRect(x: safe.midX - size.width / 2, y: safe.midY - size.height / 2, width: size.width, height: size.height)
        case .alert:
            let size = box.size(ProposedViewSize(width: 340, height: nil))
            frame = CGRect(x: safe.midX - size.width / 2, y: safe.midY - size.height / 2, width: size.width, height: min(size.height, safe.height))
        case .popover, .menu:
            let from = source?.items.first?.globalFrame ?? safe, ideal = box.size(.unspecified)
            let width = min(ideal.width, safe.width - 24)
            let height = min(ideal.width > width ? box.size(ProposedViewSize(width: width, height: nil)).height : ideal.height, safe.height - 24)
            let below = safe.maxY - from.maxY - 12, above = from.minY - safe.minY - 12
            let x = min(max(from.midX - width / 2, safe.minX + 12), safe.maxX - 12 - width)
            let y = below >= height ? from.maxY + 10 : above >= height ? from.minY - 10 - height : min(max(from.midY - height / 2, safe.minY + 12), safe.maxY - 12 - height)
            frame = CGRect(x: x, y: y, width: width, height: height)
        }
        if frame != old { host.repaint() }
        // The background of a phone sheet goes below the system bar, not its content.
        let place = kind == .sheet && isNarrow ? CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: max(safe.maxY - frame.minY, 0)) : frame
        box.arrange(in: place, ProposedViewSize(place.size))
    }

    func draw(_ r: Renderer) {
        let host = node.host, ease = 1 - (1 - appearance) * (1 - appearance)
        if kind == .sheet || kind == .alert { r.fill(Path(CGRect(origin: .zero, size: host.size)), .color(.black.opacity(0.42 * ease))) }
        r.save()
        if ease < 1 { r.translate(0, kind == .sheet || kind == .cover ? 60 * (1 - ease) : 0); r.layer(opacity: ease) }
        var env = node.env
        env.colorScheme = scheme ?? env.colorScheme
        let shape = Path(roundedRect: frame, cornerRadius: kind == .cover ? 0 : kind == .menu ? 16 : 26)
        r.fill(shape, (background ?? Color.standardPage(env, isLayer: true))._paint(env, frame).paint)
        r.save(); r.clip(shape)
        box.draw(r)
        r.restore()
        if ease < 1 { r.restore() }
        r.restore()
    }
}

extension Node {
    /// The window this node is in, or `nil` if it is in the starting page.
    var layer: Layer? {
        var node: Node? = self
        while let current = node { if let box = current.box as? LayerBox { return box.layer }; node = current.parent }
        return nil
    }
}

/// A view that asks for a theme (`preferredColorScheme`), for the whole window it is in.
@MainActor final class SchemeWish {
    weak var node: Node?
    var scheme: ColorScheme? { didSet { if scheme != oldValue { node?.host.checksTheme = true } } }
    init(_ node: Node) {
        self.node = node
        let host = node.host, id = ObjectIdentifier(self)
        host.wishes[id] = self
        host.checksTheme = true
        node.onRemove.append { [unowned host] in host.wishes[id] = nil; host.checksTheme = true }
    }
    /// The children to go through from the top of the page: in this order, a view comes before what it contains and what follows it.
    var path: [Int] {
        var path: [Int] = [], node = node
        while let current = node, let parent = current.parent { path.append(parent.children.firstIndex { $0 === current } ?? 0); node = parent }
        return path.reversed()
    }
}
extension Host {
    /// The theme a window must have, `nil` for the device's. Like Apple: the outermost view decides, even to ask for nothing; side by side, the first one that asks for something.
    private func wished(in layer: Layer?) -> ColorScheme? {
        let wishes = wishes.values.filter { $0.node?.isVisible == true && $0.node?.layer === layer }.map { (path: $0.path, scheme: $0.scheme) }
        let outermost = wishes.filter { wish in !wishes.contains { $0.path.count < wish.path.count && wish.path.starts(with: $0.path) } }
        return outermost.sorted { $0.path.lexicographicallyPrecedes($1.path) }.first { $0.scheme != nil }?.scheme
    }
    func chooseThemes() {
        let page = wished(in: nil)
        if page != scheme { scheme = page; update { $0.colorScheme = page ?? deviceScheme } }
        for layer in layers {
            let wish = wished(in: layer)
            if wish != layer.scheme { layer.scheme = wish; mark(layer.node) }
        }
        // The clock and the battery are on top of the page, or of what covers all of it.
        let bars = layers.last { $0.kind == .cover }?.scheme ?? page
        if bars != barsScheme { barsScheme = bars; Platform.shared.forceTheme(bars) }
    }
}

struct Presented<Content: View, Inside: View>: Primitive {
    let content: Content, kind: Layer.Kind, isPresented: Bool, key: AnyHashable?, close: () -> Void, onDismiss: (() -> Void)?
    var canDismiss = true
    let inside: () -> Inside
    private final class Shown { var layer: Layer?; var onDismiss: (() -> Void)? }

    static func _update(_ node: Node, _ view: Self) {
        node.setChild(0, view.content)
        node.refresh = { node in show(node, view) }
        show(node, view)
    }
    private static func show(_ node: Node, _ view: Self) {
        let shown = node.slot(0) { Shown() }
        if let layer = shown.layer, !view.isPresented || layer.node.key != view.key { layer.remove(); shown.layer = nil; node.trimChildren(to: 1); if let action = shown.onDismiss { node.host.later(action) } }
        shown.onDismiss = view.onDismiss
        guard view.isPresented else { return }
        var env = node.env
        env.dismiss = DismissAction(view.close)
        (env.font, env.foreground, env.tint, env.lineLimit, env.minimumScale, env.textAlignment, env.isEnabled) = (nil, nil, nil, nil, 1, .leading, true)
        (env.buttonStyle, env.labelStyle, env.toggleStyle, env.navigation, env.page, env.hidesLabels, env.afterButton, env.isInMenu, env.focus) = (nil, nil, nil, nil, nil, false, nil, view.kind == .menu, nil)
        (env.contentMargins, env.hidesScrollBars, env.hasFixedDigits, env.isInList, env.isInForm) = (EdgeInsets(), false, false, false, false)
        node.setChild(1, LayerContent(content: node.tracking { view.inside() }, kind: view.kind, close: view.close, canDismiss: view.canDismiss, source: node, keep: { shown.layer = $0 }), env, key: view.key, detached: true)
    }
}
struct LayerContent<Content: View>: Primitive {
    let content: Content, kind: Layer.Kind, close: () -> Void, canDismiss: Bool, source: Node, keep: (Layer) -> Void
    static func _update(_ node: Node, _ view: Self) {
        node.isDetached = true
        let box: LayerBox
        if let known = node.box as? LayerBox { box = known } else {
            box = LayerBox(node)
            node.box = box
            let layer = Layer(node, view.kind)
            layer.source = view.source
            box.layer = layer
            view.keep(layer)
            node.onRemove.append { [weak layer] in layer?.remove() }
        }
        box.layer?.dismiss = view.close
        if !view.canDismiss { box.layer?.canDismiss = false }
        node.refresh = { node in fill(node, view, box) }
        fill(node, view, box)
    }
    private static func fill(_ node: Node, _ view: Self, _ box: LayerBox) {
        var env = node.env
        env.colorScheme = box.layer?.scheme ?? env.colorScheme
        node.setChild(0, view.content, env)
        box.forget()
    }
}

@MainActor @preconcurrency public protocol PresentationSizing { func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize }
@MainActor public struct PresentationSizingRoot { let box: Box; public func sizeThatFits(_ p: ProposedViewSize) -> CGSize { box.size(p) } }
public struct PresentationSizingContext { init() {} }
public struct FormPresentationSizing: PresentationSizing { public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(width: 640, height: 720) } }
public struct PagePresentationSizing: PresentationSizing { public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(width: 860, height: 1040) } }
public struct FittedPresentationSizing: PresentationSizing { public func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize { ProposedViewSize(root.sizeThatFits(.unspecified)) } }
extension PresentationSizing where Self == FormPresentationSizing { public static var form: Self { Self() } }
extension PresentationSizing where Self == PagePresentationSizing { public static var page: Self { Self() } }
extension PresentationSizing where Self == FittedPresentationSizing { public static var fitted: Self { Self() } }
public enum PresentationAdaptation: Sendable { case automatic, none, popover, sheet, fullScreenCover }

extension View {
    public func sheet<V: View>(isPresented: Binding<Bool>, onDismiss: (@MainActor () -> Void)? = nil, @ViewBuilder content: @escaping () -> V) -> some View {
        Presented(content: self, kind: .sheet, isPresented: isPresented.wrappedValue, key: nil, close: { isPresented.wrappedValue = false }, onDismiss: onDismiss, inside: content)
    }
    public func sheet<Item: Identifiable, V: View>(item: Binding<Item?>, onDismiss: (@MainActor () -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> V) -> some View { itemLayer(.sheet, item, onDismiss, content) }
    public func fullScreenCover<V: View>(isPresented: Binding<Bool>, onDismiss: (@MainActor () -> Void)? = nil, @ViewBuilder content: @escaping () -> V) -> some View {
        Presented(content: self, kind: .cover, isPresented: isPresented.wrappedValue, key: nil, close: { isPresented.wrappedValue = false }, onDismiss: onDismiss, inside: content)
    }
    public func fullScreenCover<Item: Identifiable, V: View>(item: Binding<Item?>, onDismiss: (@MainActor () -> Void)? = nil, @ViewBuilder content: @escaping (Item) -> V) -> some View { itemLayer(.cover, item, onDismiss, content) }
    private func itemLayer<Item: Identifiable, V: View>(_ kind: Layer.Kind, _ item: Binding<Item?>, _ onDismiss: (() -> Void)?, _ content: @escaping (Item) -> V) -> some View {
        let value = item.wrappedValue
        return Presented(content: self, kind: kind, isPresented: value != nil, key: value.map { AnyHashable($0.id) }, close: { item.wrappedValue = nil }, onDismiss: onDismiss, inside: { value.map(content) })
    }
    public func popover<V: View>(isPresented: Binding<Bool>, arrowEdge: Edge = .top, @ViewBuilder content: @escaping () -> V) -> some View {
        Presented(content: self, kind: .popover, isPresented: isPresented.wrappedValue, key: nil, close: { isPresented.wrappedValue = false }, onDismiss: nil, inside: content)
    }
    public func popover<Item: Identifiable, V: View>(item: Binding<Item?>, arrowEdge: Edge = .top, @ViewBuilder content: @escaping (Item) -> V) -> some View { itemLayer(.popover, item, nil, content) }

    public func alert<A: View, M: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        Presented(content: self, kind: .alert, isPresented: isPresented.wrappedValue, key: nil, close: { isPresented.wrappedValue = false }, onDismiss: nil, canDismiss: false,
                  inside: { AlertCard(title: Text(title), actions: actions(), message: message(), close: { isPresented.wrappedValue = false }) })
    }
    public func alert<A: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View { alert(title, isPresented: isPresented, actions: actions, message: { EmptyView() }) }
    public func alert<T, A: View, M: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        alert(title, isPresented: isPresented, actions: { data.map(actions) }, message: { data.map(message) })
    }
    public func alert<T, A: View>(_ title: LocalizedStringKey, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A) -> some View { alert(title, isPresented: isPresented, actions: { data.map(actions) }) }
    @_disfavoredOverload public func alert<A: View, M: View>(_ title: LocalizedStringResource, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A, @ViewBuilder message: @escaping () -> M) -> some View {
        Presented(content: self, kind: .alert, isPresented: isPresented.wrappedValue, key: nil, close: { isPresented.wrappedValue = false }, onDismiss: nil, canDismiss: false,
                  inside: { AlertCard(title: Text(title), actions: actions(), message: message(), close: { isPresented.wrappedValue = false }) })
    }
    @_disfavoredOverload public func alert<A: View>(_ title: LocalizedStringResource, isPresented: Binding<Bool>, @ViewBuilder actions: @escaping () -> A) -> some View { alert(title, isPresented: isPresented, actions: actions, message: { EmptyView() }) }
    @_disfavoredOverload public func alert<T, A: View, M: View>(_ title: LocalizedStringResource, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A, @ViewBuilder message: @escaping (T) -> M) -> some View {
        alert(title, isPresented: isPresented, actions: { data.map(actions) }, message: { data.map(message) })
    }
    @_disfavoredOverload public func alert<T, A: View>(_ title: LocalizedStringResource, isPresented: Binding<Bool>, presenting data: T?, @ViewBuilder actions: @escaping (T) -> A) -> some View { alert(title, isPresented: isPresented, actions: { data.map(actions) }) }

    public func presentationSizing(_ sizing: some PresentationSizing) -> some View { _Touched(content: self, before: { node, _ in node.layer?.sizing = sizing }) }
    public func presentationBackground<S: ShapeStyle>(_ style: S) -> some View { _Touched(content: self, before: { node, _ in node.layer?.background = style }) }
    public func presentationCompactAdaptation(_ a: PresentationAdaptation) -> some View { self }
    public func interactiveDismissDisabled(_ isOff: Bool = true) -> some View { _Touched(content: self, before: { node, _ in node.layer?.canDismiss = !isOff }) }
}

private struct AlertCard<A: View, M: View>: View {
    let title: Text, actions: A, message: M, close: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            title.font(.system(size: 19, weight: .bold)).multilineTextAlignment(.center)
            message.font(.system(size: 16)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 8) { actions }.buttonStyle(AlertButtonStyle()).touched { $0.afterButton = close }
        }
        .padding(22)
        .frame(width: 340)
        .foregroundStyle(Color.primary)
    }
}
private struct AlertButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 17, weight: .semibold)).foregroundStyle(configuration.role == .destructive ? Color.red : .blue)
            .frame(maxWidth: .infinity, minHeight: 46).background(Color.primary.opacity(configuration.isPressed ? 0.2 : 0.08), in: .capsule)
    }
}

// MARK: Navigation

@MainActor final class Page {
    var title: Text?, items: [Item] = [], isBarHidden = false
    struct Item { weak var node: Node?; let placement: ToolbarItemPlacement }
}
@MainActor final class Navigation {
    var destinations: [ObjectIdentifier: (AnyHashable) -> AnyView] = [:]
    var path: [AnyHashable] = [], pages: [Page] = [Page()], setPath: (([AnyHashable]) -> Void)?
    var isUpdating = false
    weak var node: Node?
    func push(_ value: AnyHashable) { change(path + [value]) }
    func pop() { if !path.isEmpty { change(Array(path.dropLast())) } }
    private func change(_ new: [AnyHashable]) { path = new; setPath?(new); node?.setNeedsUpdate() }
    func contentChanged() { if !isUpdating { node?.setNeedsUpdate() } }
}

final class NavigationBox: Box {
    weak var navigation: Navigation?
    private(set) var pageFrame = CGRect.zero
    private var page: Page? { navigation?.pages.last }
    var showsBar: Bool { guard let page else { return false }; return !page.isBarHidden && (page.title != nil || (navigation?.pages.count ?? 0) > 1 || page.items.contains { $0.node?.isGone == false }) }
    /// The buttons are 44 points high, with 10 points under them. A sheet, whose corners are round, has some room above them too.
    private static let button: CGFloat = 44
    private var above: CGFloat { node.layer?.kind == .sheet ? 16 : 0 }
    private var height: CGFloat { showsBar ? above + Self.button + 10 : 0 }
    override var pageMargins: (inside: CGRect, whole: CGRect)? { (pageFrame, frame) }
    /// The bar, with what is above it and beside it up to the edges of the screen.
    private var barArea: CGRect? { showsBar ? extended(CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: height), [.top, .horizontal]) : nil }
    private var content: Box? { node.children.last?.items.first }
    private var bar: [Box] { showsBar ? node.children[0].items + node.children[1].items + (page?.items.flatMap { $0.node?.items ?? [] } ?? []) : [] }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let size = content?.size(ProposedViewSize(width: p.width, height: p.height.map { max($0 - height, 0) })) ?? .zero
        return CGSize(width: p.width ?? size.width, height: p.height ?? size.height + height)
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        pageFrame = CGRect(x: rect.minX, y: rect.minY + height, width: rect.width, height: max(rect.height - height, 0))
        for (index, child) in node.children.enumerated().dropFirst(2) { child.isHidden = index != node.children.count - 1 }
        if let content { put(content, .center, in: pageFrame, ProposedViewSize(pageFrame.size)) }
        guard showsBar, let page else { return }
        let row = CGRect(x: rect.minX + 20, y: rect.minY + above, width: rect.width - 40, height: Self.button)
        // The button that goes back has nothing around it: it starts a little before the others.
        var left = row.minX - (node.children[0].items.isEmpty ? 0 : 4), right = row.maxX
        func set(_ box: Box, leading: Bool) {
            let ask = ProposedViewSize(width: row.width / 2, height: row.height), size = box.size(ask)
            box.arrange(in: CGRect(x: leading ? left : right - size.width, y: row.midY - size.height / 2, width: size.width, height: size.height), ask)
            if leading { left += size.width + 10 } else { right -= size.width + 10 }
        }
        node.children[0].items.forEach { set($0, leading: true) }
        var middle: [Box] = []
        for item in page.items { for box in item.node?.items ?? [] { switch item.placement.side { case 0: set(box, leading: true); case 1: middle.append(box); default: break } } }
        for item in page.items.reversed() where item.placement.side == 2 { for box in item.node?.items ?? [] { set(box, leading: false) } }
        for box in middle.isEmpty ? node.children[1].items : middle {
            // In the middle of the bar if there is room, otherwise between the buttons.
            let half = min(row.midX - left, right - row.midX), wide = box.size(ProposedViewSize(width: max(right - left, 0), height: row.height))
            let isCentered = wide.width <= 2 * half
            let area = isCentered ? CGRect(x: row.midX - half, y: row.minY, width: 2 * half, height: row.height) : CGRect(x: left, y: row.minY, width: max(right - left, 0), height: row.height)
            put(box, .center, in: area, ProposedViewSize(area.size))
        }
        if !middle.isEmpty { node.children[1].isHidden = true }
    }
    override func draw(_ r: Renderer) {
        if let area = barArea, let content, content.isScrolled(under: pageFrame.minY) {
            // Nothing at rest. As soon as the page goes up, it is blurred behind the bar, which ends with a thin line.
            let isDark = env.colorScheme == .dark, line: CGFloat = 1.0 / 3
            r.glass(isDark ? .dark : .light, area, over: Color.page(env, in: node.layer)) { content.draw(r) }
            r.fill(Path(CGRect(x: area.minX, y: area.maxY - line, width: area.width, height: line)), .color((isDark ? Color.white : .black).opacity(0.1)))
        } else { content?.draw(r) }
        let hasMiddle = page?.items.contains { $0.placement.side == 1 && $0.node?.isGone == false } ?? false
        for box in bar where !(hasMiddle && node.children[1].items.contains { $0 === box }) { box.draw(r) }
    }
    /// Between its buttons, the bar keeps the fingers for itself: what is blurred behind it cannot be touched.
    override func hit(_ p: CGPoint) -> Box? { for box in bar.reversed() { if let hit = box.hit(p) { return hit } }; return barArea?.contains(p) == true ? self : content?.hit(p) }
}

public struct NavigationStack<Root: View>: Primitive {
    let root: Root, path: (() -> [AnyHashable])?, setPath: (([AnyHashable]) -> Void)?
    public init(@ViewBuilder root: () -> Root) { self.root = root(); path = nil; setPath = nil }
    public init<D: Hashable>(path: Binding<[D]>, @ViewBuilder root: () -> Root) {
        self.root = root()
        self.path = { path.wrappedValue.map { AnyHashable($0) } }
        setPath = { new in path.wrappedValue = new.compactMap { $0.base as? D } }
    }
    public static func _update(_ node: Node, _ view: Self) {
        let nav = node.slot(0) { Navigation() }, box = node.box as? NavigationBox ?? NavigationBox(node)
        node.box = box
        nav.node = node
        box.navigation = nav
        nav.setPath = view.setPath
        node.refresh = { node in evaluate(node, view, nav) }
        evaluate(node, view, nav)
    }
    private static func evaluate(_ node: Node, _ view: Self, _ nav: Navigation) {
        nav.isUpdating = true
        defer { nav.isUpdating = false }
        if let path = view.path { nav.path = node.tracking(path) }
        while nav.pages.count > nav.path.count + 1 { nav.pages.removeLast() }
        while nav.pages.count < nav.path.count + 1 { nav.pages.append(Page()) }
        // The bar first, to keep its place; it is filled once the page is known.
        if node.children.isEmpty { node.setChild(0, EmptyView()); node.setChild(1, EmptyView()) }
        var env = node.env
        env.navigation = nav
        (env.isInList, env.isInForm) = (false, false)
        env.page = nav.pages[0]
        node.setChild(2, view.root, env)
        for (index, value) in nav.path.enumerated() {
            env.page = nav.pages[index + 1]
            env.dismiss = DismissAction { nav.pop() }
            node.setChild(index + 3, nav.destinations[ObjectIdentifier(type(of: value.base))]?(value) ?? AnyView(EmptyView()), env, key: value)
        }
        node.trimChildren(to: nav.path.count + 3)
        var bar = node.env
        bar.font = .system(size: 17, weight: .semibold)
        bar.lineLimit = 1
        node.setChild(0, nav.path.isEmpty ? AnyView(EmptyView()) : AnyView(Button(action: nav.pop) { Image(systemName: "chevron.backward").font(.system(size: 20, weight: .bold)).frame(width: 44, height: 44).background(Color.primary.opacity(0.1), in: .circle) }.buttonStyle(.plain)), bar)
        node.setChild(1, nav.pages.last?.title.map { AnyView($0) } ?? AnyView(EmptyView()), bar)
        node.host.checksLifecycle = true
    }
}
public struct NavigationLink<Label: View>: View {
    let value: AnyHashable, label: Label
    @Environment(\.navigation) private var navigation
    public init<V: Hashable>(value: V, @ViewBuilder label: () -> Label) { (self.value, self.label) = (AnyHashable(value), label()) }
    @Environment(\.isInList) private var isInList
    public var body: some View {
        // In a list, the whole row can be touched, and an arrow says that it leads elsewhere.
        if isInList {
            Button { navigation?.push(value) } label: {
                HStack { label; Spacer(minLength: 8); Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.tertiaryText).padding(.trailing, 1.5) }
            }.buttonStyle(.plain)
        } else { Button { navigation?.push(value) } label: { label } }
    }
}
extension NavigationLink where Label == Text {
    public init<V: Hashable>(_ title: LocalizedStringKey, value: V) { self.init(value: value) { Text(title) } }
    @_disfavoredOverload public init<V: Hashable>(_ title: LocalizedStringResource, value: V) { self.init(value: value) { Text(title) } }
    @_disfavoredOverload public init<V: Hashable>(_ title: some StringProtocol, value: V) { self.init(value: value) { Text(title) } }
}
extension View {
    public func navigationDestination<D: Hashable, V: View>(for type: D.Type, @ViewBuilder destination: @escaping (D) -> V) -> some View {
        _Touched(content: self, after: { node in
            guard let nav = node.env.navigation else { return }
            nav.destinations[ObjectIdentifier(D.self)] = { AnyView(($0.base as? D).map(destination)) }
            if !nav.path.isEmpty { nav.contentChanged() }
        })
    }
    public func navigationTitle(_ title: Text) -> some View {
        _Touched(content: self, after: { node in if let page = node.env.page, page.title != title { page.title = title; node.env.navigation?.contentChanged() } })
    }
    public func navigationTitle(_ title: LocalizedStringKey) -> some View { navigationTitle(Text(title)) }
    @_disfavoredOverload public func navigationTitle(_ title: LocalizedStringResource) -> some View { navigationTitle(Text(title)) }
    @_disfavoredOverload public func navigationTitle(_ title: some StringProtocol) -> some View { navigationTitle(Text(title)) }
    public func navigationBarTitleDisplayMode(_ mode: NavigationBarItem.TitleDisplayMode) -> some View { self }
    public func toolbar<T: ToolbarContent>(@ToolbarContentBuilder content: () -> T) -> some View { WithToolbar(content: self, items: content()) }
    @_disfavoredOverload public func toolbar<V: View>(@ViewBuilder content: () -> V) -> some View { WithToolbar(content: self, items: ToolbarItem(content: content)) }
    public func toolbarVisibility(_ v: Visibility, for bars: ToolbarPlacement...) -> some View { _Touched(content: self, after: { $0.env.page?.isBarHidden = v == .hidden }) }
    public func toolbarBackground(_ v: Visibility, for bars: ToolbarPlacement...) -> some View { self }
}
public enum NavigationBarItem { public enum TitleDisplayMode: Sendable { case automatic, inline, large } }
public enum Visibility: Sendable { case automatic, visible, hidden }
public struct ToolbarPlacement: Sendable { public static let navigationBar = Self(), automatic = Self() }
public struct ToolbarItemPlacement: Sendable { let side: Int
    public static let automatic = Self(side: 2), topBarLeading = Self(side: 0), topBarTrailing = Self(side: 2), principal = Self(side: 1), confirmationAction = Self(side: 2), cancellationAction = Self(side: 0), primaryAction = Self(side: 2) }
@MainActor @preconcurrency public protocol ToolbarContent: View {}
public typealias ToolbarContentBuilder = ViewBuilder
extension TupleView: ToolbarContent where repeat each C: ToolbarContent {}
extension _ConditionalContent: ToolbarContent where A: ToolbarContent, B: ToolbarContent {}
extension Optional: ToolbarContent where Wrapped: ToolbarContent {}
extension EmptyView: ToolbarContent {}
public struct ToolbarItem<Content: View>: Primitive, ToolbarContent {
    let placement: ToolbarItemPlacement, content: Content
    public init(placement: ToolbarItemPlacement = .automatic, @ViewBuilder content: () -> Content) { (self.placement, self.content) = (placement, content()) }
    public static func _update(_ node: Node, _ view: Self) {
        node.setChild(0, view.content, detached: true)
        guard let page = node.env.page, let nav = node.env.navigation else { return }
        let child = node.children[0]
        child.owner = nav.node
        page.items.removeAll { $0.node == nil || $0.node!.isGone || $0.node === child }
        page.items.append(.init(node: child, placement: view.placement))
        page.items.sort { ($0.node?.order ?? 0) < ($1.node?.order ?? 0) }
        nav.node?.box?.forget()
        nav.node?.host.needsLayout = true
    }
}
struct WithToolbar<Content: View, Items: View>: Primitive {
    let content: Content, items: Items
    static func _update(_ node: Node, _ view: Self) {
        node.setChild(0, view.content)
        node.setChild(1, view.items, detached: true)
        node.children[1].isDetached = true
    }
}
extension Node {
    /// The writing order: the place in the tree, among siblings.
    var order: Int { parent?.children.firstIndex { $0 === self } ?? 0 + (parent?.parent?.children.firstIndex { $0 === parent } ?? 0) }
}
