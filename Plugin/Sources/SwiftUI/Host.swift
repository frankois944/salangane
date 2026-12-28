import CoreGraphics

// The host holds the tree, rebuilds what changed once per frame, lays it out again, then redraws.

/// What Kotlin can do and we cannot.
@MainActor public final class Platform {
    public static let shared = Platform()
    public struct TextMeasure { public var id: Int32, width, height, firstBaseline, lastBaseline: CGFloat, isCut: Bool
        public init(id: Int32, width: CGFloat, height: CGFloat, firstBaseline: CGFloat, lastBaseline: CGFloat, isCut: Bool) { (self.id, self.width, self.height, self.firstBaseline, self.lastBaseline, self.isCut) = (id, width, height, firstBaseline, lastBaseline, isCut) }
    }
    /// `style`: 1 italic, 2 fixed-width digits, 8 serif; for a custom font only, 4 when bold is asked for by `bold()`, 16 when italic comes before it. A custom font has its number starting at bit 8, and a weight of 0 when none is asked for: its own.
    /// `leading`: from a line to the next one, for the styles where Apple chose it. Otherwise 0, and the font decides.
    public struct TextRun: Hashable { public var text: String, size: CGFloat, weight: Int32, style: Int32, color: Int32, leading: CGFloat = 0 }
    public var measureText: (_ runs: [TextRun], _ width: CGFloat, _ maxLines: Int, _ alignment: Int) -> TextMeasure = { _, _, _, _ in .init(id: 0, width: 0, height: 0, firstBaseline: 0, lastBaseline: 0, isCut: false) }
    public var forgetText: (_ id: Int32) -> Void = { _ in }
    public var openURL: (URL) -> Void = { _ in }
    public var keepAwake: (Bool) -> Void = { _ in }
    public var share: ([URL]) -> Void = { _ in }
    /// Asks the system for a text field on top of the page, or removes it.
    public var editText: (_ id: Int, _ text: String, _ prompt: String, _ frame: CGRect, _ size: CGFloat, _ color: Int32, _ promptColor: Int32) -> Void = { _, _, _, _, _, _, _ in }
    public var stopEditing: (_ id: Int) -> Void = { _ in }
    public var requestFrame: () -> Void = {}
    /// The theme the app imposes, which the system bars must follow. `nil`: the device's.
    public var forceTheme: (ColorScheme?) -> Void = { _ in }
    /// Announces a custom font, before the first text that uses it.
    public var nameFont: (_ id: Int32, _ name: String) -> Void = { _, _ in }
    /// An image of the app, in points. `isTemplate`: its catalog says that only its shape counts.
    public struct ImageMeasure: Sendable { public var id: Int32, width, height: CGFloat, isTemplate: Bool
        public init(id: Int32, width: CGFloat, height: CGFloat, isTemplate: Bool) { (self.id, self.width, self.height, self.isTemplate) = (id, width, height, isTemplate) }
    }
    /// Looks for an image in the app's resources, in its light or dark version. `nil`: there is none of this name.
    public var findImage: (_ name: String, _ isDark: Bool) -> ImageMeasure? = { _, _ in nil } { didSet { images = [:] } }
    private struct ImageKey: Hashable { let name: String, isDark: Bool }
    private var images: [ImageKey: ImageMeasure?] = [:]
    func image(_ name: String, isDark: Bool) -> ImageMeasure? {
        let key = ImageKey(name: name, isDark: isDark)
        if let known = images[key] { return known }
        let found = findImage(name, isDark)
        images[key] = .some(found)
        return found
    }
    /// A view of Android in the page. `matrix`: from its own points to those of the screen.
    public struct PlacedView: Equatable { public let id: Int32, matrix: CGAffineTransform, size: CGSize }
    public var measureView: (_ id: Int32, ProposedViewSize) -> CGSize = { _, _ in .zero }
    /// Those that are on the screen: the others are hidden.
    public var placeViews: ([PlacedView]) -> Void = { _ in }
    public var removeView: (_ id: Int32) -> Void = { _ in }
    /// Gives the finger that has just been put down to a view, which can refuse it.
    public var giveFinger: (_ view: Int32, _ finger: Int) -> Bool = { _, _ in false }
    /// Takes all its fingers back from a view.
    public var takeFingers: (_ view: Int32) -> Void = { _ in }
    private var fonts: [String: Int32] = [:]
    func fontID(_ name: String) -> Int32 {
        if let id = fonts[name] { return id }
        let id = Int32(fonts.count + 1)
        fonts[name] = id
        nameFont(id, name)
        return id
    }
}

/// What the device imposes on the whole app.
public struct SystemLook: Equatable, Sendable {
    let isDark: Bool, reducesMotion: Bool, textScale: CGFloat, hasLiquidGlass: Bool
    /// `hasLiquidGlass`: without it, the page follows the design of iOS 18.
    public init(isDark: Bool, reducesMotion: Bool, textScale: CGFloat, hasLiquidGlass: Bool = true) { (self.isDark, self.reducesMotion, self.textScale, self.hasLiquidGlass) = (isDark, reducesMotion, textScale, hasLiquidGlass) }
}

/// The app found at launch (`App.main()`).
@MainActor public enum Launch { public internal(set) static var root: AnyView? }

@MainActor public final class Host {
    var root: Node!
    private var dirty: [ObjectIdentifier: Node] = [:]
    private(set) var now: TimeInterval = 0
    var animation: Animation?
    private var pendingAnimation: Animation?
    private var moving: [ObjectIdentifier: Moving] = [:]
    private var timelines: [ObjectIdentifier: Timeline] = [:]
    var lifecycles: [ObjectIdentifier: Lifecycle] = [:]
    var checksLifecycle = false
    var layers: [Layer] = []
    var actions: [() -> Void] = []
    struct Watcher { weak var box: GeometryBox? }
    var geometries: [Watcher] = []
    /// A view built from the place of others: to rebuild if, once everything is placed, that place is no longer the same.
    struct Reader { weak var node: Node?; let isOutdated: @MainActor (Node) -> Bool }
    var readers: [Reader] = []
    var checksGeometry = false
    /// The views of Android, by number, then those the last frame shows, and where Kotlin was told to put them.
    var systemViews: [Int32: SystemViewBox] = [:], shownViews: [Platform.PlacedView] = [], placedViews: [Platform.PlacedView] = []
    var placesViews = false
    /// Without a page, no view can be made: these wait for the next one.
    var hasPage = true, waitingViews: [Node] = []
    /// Those that changed size by themselves.
    var resized: [Node] = []
    private var needsPaint = true
    public private(set) var size = CGSize.zero
    public private(set) var safeArea = EdgeInsets()
    let renderer = Renderer()
    lazy var touches = Touches(self)
    public var fingers: Touches { touches }
    public static private(set) var current: Host!
    private var isUpdating = false

    private struct Timeline { let node: Node; let interval: TimeInterval; var last: TimeInterval }

    private var look: SystemLook
    /// The theme the page asks for comes before the device's.
    var scheme: ColorScheme?, barsScheme: ColorScheme?
    var deviceScheme: ColorScheme { look.isDark ? .dark : .light }
    var wishes: [ObjectIdentifier: SchemeWish] = [:]
    var checksTheme = false

    public init<V: View>(_ view: V, size: CGSize, safeArea: EdgeInsets, look: SystemLook, environment: (inout EnvironmentValues) -> Void) {
        (self.size, self.safeArea, self.look) = (size, safeArea, look)
        Host.current = self
        var env = EnvironmentValues()
        env.openURL = OpenURLAction { Platform.shared.openURL($0) }
        apply(look, to: &env)
        environment(&env)
        root = Node(RootView.self, env, nil, self)
        root.box = LayerBox(root)
        root.refresh = { $0.setChild(0, view) }
        root.setChild(0, view)
    }
    private struct RootView {}
    private func apply(_ look: SystemLook, to env: inout EnvironmentValues) {
        env.colorScheme = scheme ?? deviceScheme
        env.hasLiquidGlass = look.hasLiquidGlass
        env.accessibilityReduceMotion = look.reducesMotion
        env.textScale = look.textScale
        env.dynamicTypeSize = DynamicTypeSize.allCases.last { $0.scale <= look.textScale + 0.01 } ?? .xSmall
    }
    public func follow(_ look: SystemLook) {
        guard look != self.look else { return }
        self.look = look
        update { apply(look, to: &$0) }
    }

    public func resize(_ size: CGSize, safeArea: EdgeInsets) {
        guard size != self.size || safeArea != self.safeArea else { return }
        (self.size, self.safeArea) = (size, safeArea)
        root.box?.forget()
        layers.forEach { $0.box.forget() }
        needsLayout = true
        wake()
    }
    var needsLayout = true

    /// The root view changes environment: the app goes to the background, or the system settings change.
    public func update(_ change: (inout EnvironmentValues) -> Void) {
        change(&root.env)
        // From the top: a part of the page that chose its own theme or text size keeps it.
        mark(root)
    }

    func wake() { Platform.shared.requestFrame() }
    func mark(_ node: Node) {
        dirty[ObjectIdentifier(node)] = node
        if let animation = Transaction.current { pendingAnimation = animation }
        wake()
    }
    func clean(_ node: Node) { dirty[ObjectIdentifier(node)] = nil }
    /// A new screen has not received anything yet, even if nothing changed.
    public func redraw() { placesViews = true; Platform.shared.forceTheme(barsScheme); repaint() }
    func repaint() { needsPaint = true; wake() }
    /// After the current update: an action must not change what is being computed.
    func later(_ action: @escaping () -> Void) { actions.append(action); wake() }

    func move(_ item: Moving) { moving[ObjectIdentifier(item)] = item; wake() }
    func tick(_ node: Node, every interval: TimeInterval?) {
        guard let interval else { timelines[ObjectIdentifier(node)] = nil; return }
        timelines[ObjectIdentifier(node)] = Timeline(node: node, interval: interval, last: timelines[ObjectIdentifier(node)]?.last ?? now)
        wake()
    }

    var safeRect: CGRect { CGRect(x: safeArea.leading, y: safeArea.top, width: size.width - safeArea.leading - safeArea.trailing, height: size.height - safeArea.top - safeArea.bottom) }

    /// A frame. Returns what to draw, or `nil` if nothing changed, and whether another frame is needed right away.
    public func frame(at time: TimeInterval) -> (drawing: [Int32]?, goesOn: Bool) {
        now = time
        for (id, timeline) in timelines {
            if timeline.node.isGone { timelines[id] = nil } else if time - timeline.last >= timeline.interval - 0.004, timeline.node.isVisible {
                timelines[id]!.last = time
                dirty[id] = timeline.node
            }
        }
        for (id, item) in moving { if !item.advance(to: time) { moving[id] = nil }; needsPaint = true }
        touches.advance(to: time)
        var rounds = 0
        repeat {
            update()
            let actions = actions
            self.actions = []
            actions.forEach { $0() }
            rounds += 1
        } while (!dirty.isEmpty || !actions.isEmpty || needsLayout) && rounds < 12
        guard needsPaint else { return (nil, goesOn) }
        needsPaint = false
        renderer.begin()
        shownViews = []
        TextCache.nextImage()
        // The window's background, white or black, as on iPad.
        renderer.fill(Path(CGRect(origin: .zero, size: size)), .color(Color.standardPage(root.env, isLayer: false)))
        root.box?.draw(renderer)
        layers.forEach { $0.draw(renderer) }
        placeViews()
        return (renderer.words, goesOn)
    }
    /// Applies right away what is waiting for the next frame: in the background, there are none.
    public func catchUp() { _ = frame(at: now); repaint() }
    private var goesOn: Bool { !moving.isEmpty || !dirty.isEmpty || !actions.isEmpty || touches.isMoving || timelines.values.contains { $0.node.isVisible } }

    private func update() {
        animation = pendingAnimation
        pendingAnimation = nil
        let resized = resized
        self.resized = []
        for node in resized where !node.isGone { settle(node); needsPaint = true }
        var rounds = 0
        while !dirty.isEmpty, rounds < 40 {
            rounds += 1
            let nodes = dirty.values.sorted { $0.depth < $1.depth }
            for node in nodes where dirty.removeValue(forKey: ObjectIdentifier(node)) != nil && !node.isGone {
                node.refresh?(node)
                settle(node)
            }
            needsPaint = true
        }
        if needsLayout {
            needsLayout = false
            needsPaint = true
            root.box?.arrange(in: CGRect(origin: .zero, size: size), ProposedViewSize(size))
        }
        for layer in layers { layer.arrange() }
        if checksGeometry { checksGeometry = false; geometries = geometries.filter { $0.box?.node.isGone == false }; geometries.forEach { $0.box?.report() } }
        if !readers.isEmpty {
            readers.removeAll { $0.node?.isGone != false }
            for reader in readers { if let node = reader.node, reader.isOutdated(node) { mark(node) } }
        }
        animation = nil
        if checksTheme { checksTheme = false; chooseThemes() }
        if checksLifecycle {
            checksLifecycle = false
            // The outermost first, then the last of its content, as on Apple's side: the reverse of the order in which they were created.
            for item in lifecycles.values.sorted(by: { $0.rank > $1.rank }) { item.check() }
        }
    }

    /// A node has just been rebuilt. If its size and its guides have not changed, nothing moves around it: only this node is laid out again.
    private func settle(_ node: Node) {
        var current: Node? = node
        while let node = current {
            node.forgetItems()
            guard let box = node.box else {
                current = node.isDetached ? node.owner : node.parent
                continue
            }
            if box is LayerBox { box.forget(); if node === root { needsLayout = true }; return }
            if box.measuresHold() {
                if box.isPlaced { box.arrange(in: box.frame, box.proposal) }
                return
            }
            current = node.isDetached ? node.owner : node.parent
        }
    }
}

/// What moves by itself between two updates.
@MainActor protocol Moving: AnyObject { func advance(to time: TimeInterval) -> Bool }

/// What starts when a view appears, and ends when it goes away.
@MainActor final class Lifecycle {
    weak var node: Node?
    var onAppear: (() -> Void)?, onDisappear: (() -> Void)?
    var makeTask: (() -> Task<Void, Never>)?
    var taskID: AnyHashable?
    private var task: Task<Void, Never>?
    private var isShown = false
    let rank: Int
    private static var count = 0
    init(_ node: Node) {
        self.node = node
        Self.count += 1
        rank = Self.count
        let host = node.host, id = ObjectIdentifier(self)
        host.lifecycles[id] = self
        host.checksLifecycle = true
        node.onRemove.append { [unowned host] in host.lifecycles[id] = nil; host.later { self.set(false) } }
    }
    func check() { if let node { set(node.isVisible) } }
    private func set(_ shows: Bool) {
        guard shows != isShown else { return }
        isShown = shows
        if shows {
            if let onAppear { node?.host.later(onAppear) }
            if let makeTask { node?.host.later { [weak self] in if self?.isShown == true { self?.task = makeTask() } } }
        } else { onDisappear?(); task?.cancel(); task = nil }
    }
    func restart(_ id: AnyHashable) {
        guard let old = taskID, old != id else { taskID = id; return }
        taskID = id
        guard isShown, let node else { return }
        task?.cancel()
        node.host.later { [weak self] in self?.task = self?.makeTask?() }
    }
}

// MARK: Animation

public protocol VectorArithmetic: Equatable {
    static var zero: Self { get }
    static func + (a: Self, b: Self) -> Self
    static func - (a: Self, b: Self) -> Self
    mutating func scale(by factor: Double)
}
extension Double: VectorArithmetic { public mutating func scale(by factor: Double) { self *= factor } }
extension CGFloat: VectorArithmetic { public mutating func scale(by factor: Double) { self *= CGFloat(factor) } }
public struct AnimatablePair<A: VectorArithmetic, B: VectorArithmetic>: VectorArithmetic {
    public var first: A, second: B
    public init(_ first: A, _ second: B) { (self.first, self.second) = (first, second) }
    public static var zero: Self { Self(.zero, .zero) }
    public static func + (a: Self, b: Self) -> Self { Self(a.first + b.first, a.second + b.second) }
    public static func - (a: Self, b: Self) -> Self { Self(a.first - b.first, a.second - b.second) }
    public mutating func scale(by factor: Double) { first.scale(by: factor); second.scale(by: factor) }
}
public struct EmptyAnimatableData: VectorArithmetic {
    public init() {}
    public static var zero: Self { Self() }
    public static func + (a: Self, b: Self) -> Self { a }
    public static func - (a: Self, b: Self) -> Self { a }
    public mutating func scale(by factor: Double) {}
}
public protocol Animatable { associatedtype AnimatableData: VectorArithmetic; var animatableData: AnimatableData { get set } }

public struct Animation: Equatable, Sendable {
    enum Curve: Equatable, Sendable { case linear, easeIn, easeOut, easeInOut, spring(bounce: Double) }
    var curve: Curve, duration: Double, wait = 0.0
    public static let `default` = smooth
    public static func linear(duration: Double) -> Animation { Animation(curve: .linear, duration: duration) }
    public static func easeIn(duration: Double) -> Animation { Animation(curve: .easeIn, duration: duration) }
    public static func easeOut(duration: Double) -> Animation { Animation(curve: .easeOut, duration: duration) }
    public static func easeInOut(duration: Double) -> Animation { Animation(curve: .easeInOut, duration: duration) }
    public static let linear = linear(duration: 0.35), easeIn = easeIn(duration: 0.35), easeOut = easeOut(duration: 0.35), easeInOut = easeInOut(duration: 0.35)
    public static func spring(duration: Double = 0.5, bounce: Double = 0, blendDuration: Double = 0) -> Animation { Animation(curve: .spring(bounce: bounce), duration: duration) }
    public static func smooth(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { spring(duration: duration, bounce: extraBounce) }
    public static func snappy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { spring(duration: duration, bounce: 0.15 + extraBounce) }
    public static func bouncy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation { spring(duration: duration, bounce: 0.3 + extraBounce) }
    public static let spring = spring(), smooth = smooth(), snappy = snappy(), bouncy = bouncy()
    public func delay(_ delay: Double) -> Animation { var copy = self; copy.wait += delay; return copy }

    /// How far along it is, from 0 to 1 (a bounce goes slightly over), or `nil` when it is finished.
    func progress(_ elapsed: Double) -> Double? {
        let t = elapsed - wait
        guard t > 0 else { return 0 }
        if case .spring(let bounce) = curve {
            guard t < duration * (1 + 3 * max(bounce, 0)) + 0.35 else { return nil }
            let omega = 2 * Double.pi / max(duration, 0.01), zeta = 1 - min(max(bounce, 0), 0.95)
            if zeta >= 0.999 { return 1 - exp(-omega * t) * (1 + omega * t) }
            let damped = omega * (1 - zeta * zeta).squareRoot()
            return 1 - exp(-zeta * omega * t) * (cos(damped * t) + zeta * omega / damped * sin(damped * t))
        }
        guard t < duration else { return nil }
        let x = t / duration
        return switch curve {
        case .easeIn: Self.bezier(0.42, 1, x)
        case .easeOut: Self.bezier(0, 0.58, x)
        case .easeInOut: Self.bezier(0.42, 0.58, x)
        default: x
        }
    }
    /// The same curves as Apple: from (0, 0) to (1, 1), with the control points (a, 0) and (b, 1).
    private static func bezier(_ a: Double, _ b: Double, _ x: Double) -> Double {
        var low = 0.0, high = 1.0
        // The curve gives x and y from a third number, looked for by halves: 20 times is finer than a pixel.
        for _ in 0..<20 {
            let t = (low + high) / 2, u = 1 - t
            if 3 * u * u * t * a + 3 * u * t * t * b + t * t * t < x { low = t } else { high = t }
        }
        return low * low * (3 - 2 * low)
    }
}

@MainActor enum Transaction { static var current: Animation? }
@MainActor @discardableResult public func withAnimation<T>(_ animation: Animation? = .default, _ body: () throws -> T) rethrows -> T {
    let old = Transaction.current
    Transaction.current = animation
    defer { Transaction.current = old }
    return try body()
}

/// A value that gradually reaches the one requested.
@MainActor final class Motion<Value: VectorArithmetic> {
    private var from: Value?, target: Value?, start = 0.0, animation: Animation?
    var isMoving: Bool { from != nil }

    func value(at time: TimeInterval) -> Value {
        guard let target else { return .zero }
        guard let from, let progress = animation?.progress(time - start) else { self.from = nil; return target }
        var step = target - from
        step.scale(by: progress)
        return from + step
    }
    func aim(_ value: Value, _ host: Host, from first: Value? = nil) {
        if target == nil, let first, let animation = host.animation { (from, target, start, self.animation) = (first, value, host.now, animation); return }
        guard let target, target != value else { self.target = value; return }
        if let animation = host.animation { (from, start, self.animation) = (self.value(at: host.now), host.now, animation) } else { from = nil }
        self.target = value
    }
    func follow(_ value: Value, _ node: Node) -> Value {
        aim(value, node.host)
        if isMoving { node.host.move(Refresher.of(node)) }
        return self.value(at: node.host.now)
    }
}
/// Rebuilds a node on every frame as long as its value moves.
@MainActor private final class Refresher: Moving {
    weak var node: Node?
    init(_ node: Node) { self.node = node }
    static func of(_ node: Node) -> Refresher { node.slot(-1) { Refresher(node) } }
    func advance(to time: TimeInterval) -> Bool { if let node, !node.isGone { node.host.mark(node) }; return false }
}

// MARK: Drawing

/// The sequence of commands Kotlin replays on the screen. 32-bit integers, in which floating-point numbers keep their bits.
@MainActor final class Renderer {
    private(set) var words: [Int32] = []
    /// The texts of a kept drawing, not to be forgotten while it is in use.
    var texts: Set<TextCache.Key> = []
    enum Order: Int32 { case save = 1, restore, matrix, clip, layer, fill, stroke, text, image, glass, view }

    func begin() { words.removeAll(keepingCapacity: true) }
    func put(_ value: CGFloat) { words.append(Int32(bitPattern: Float(value).bitPattern)) }
    func put(_ value: Int32) { words.append(value) }
    func put(_ order: Order) { words.append(order.rawValue) }
    func append(_ other: ArraySlice<Int32>) { words += other }

    func save() { put(.save) }
    func restore() { put(.restore) }
    func matrix(_ t: CGAffineTransform) { put(.matrix); for v in [t.a, t.b, t.c, t.d, t.tx, t.ty] { put(v) } }
    func translate(_ x: CGFloat, _ y: CGFloat) { if x != 0 || y != 0 { matrix(CGAffineTransform(translationX: x, y: y)) } }
    func clip(_ path: Path, isInverse: Bool = false) { put(.clip); put(isInverse ? 1 : Int32(0)); put(path) }
    func layer(opacity: Double, multiplies: Bool = false) { put(.layer); put(CGFloat(opacity)); put(multiplies ? 1 : Int32(0)); if multiplies { hasMultiplied = true } }
    /// Colors mixed inside see nothing of what is already drawn under it.
    func layerApart() { put(.layer); put(CGFloat(1)); put(Int32(2)) }
    private(set) var hasMultiplied = false
    func text(_ id: Int32, _ x: CGFloat, _ y: CGFloat, opacity: Double) { put(.text); put(id); put(x); put(y); put(CGFloat(opacity)) }
    /// `tint`: what fills its shape, instead of its own colors.
    func image(_ id: Int32, _ rect: CGRect, _ tint: Paint?) {
        put(.image); put(id); put(rect.minX); put(rect.minY); put(rect.maxX); put(rect.maxY); put(tint == nil ? Int32(0) : 1)
        if let tint { put(tint, 1) }
    }
    /// A view of Android, which draws itself there.
    func view(_ id: Int32, _ corner: CGPoint) { put(.view); put(id); put(corner.x); put(corner.y) }
    /// Behind a bar, on a light or a dark page: under a veil of the color of the page. Under the clock: no veil, and less and less blurred towards the bottom.
    enum Glass: Int32 { case light, dark, clock }
    /// What `content` draws, then the same thing blurred in this rectangle, as behind the bars of an iPhone. `page`: what is under the content.
    func glass(_ glass: Glass, _ rect: CGRect, over page: Color, _ content: () -> Void) {
        put(.glass); put(rect.minX); put(rect.minY); put(rect.maxX); put(rect.maxY); put(glass.rawValue)
        // Known at the end: the color of the page, and where the content ends, because Kotlin goes through it twice.
        let start = words.count, outer = behind
        put(Int32(0)); put(Int32(0))
        behind = (rect, page, false)
        content()
        words[start] = behind!.color.argb
        words[start + 1] = Int32(words.count - start - 2)
        behind = outer
    }
    /// The last color that fills the whole place of a bar, before what scrolls: Apple gives it to the veil, however the page is written.
    private var behind: (place: CGRect, color: Color, isKnown: Bool)?
    func startsScrolling() { behind?.isKnown = true }
    func fill(_ path: Path, _ paint: Paint, opacity: Double = 1, evenOdd: Bool = false, blur: CGFloat = 0) {
        guard !path.isEmpty else { return }
        if let behind, !behind.isKnown, case .color(let color) = paint, case .rect(let rect) = path.simple, color.alpha * opacity == 1, rect.contains(behind.place) { self.behind!.color = color }
        put(.fill); put(paint, opacity); put(blur); put(evenOdd ? 1 : Int32(0)); put(path)
    }
    func stroke(_ path: Path, _ paint: Paint, _ style: StrokeStyle, opacity: Double = 1, blur: CGFloat = 0) {
        guard !path.isEmpty else { return }
        put(.stroke); put(paint, opacity); put(blur)
        put(style.lineWidth); put(style.lineCap.rawValue); put(style.lineJoin.rawValue); put(style.miterLimit)
        put(Int32(style.dash.count)); style.dash.forEach { put($0) }; put(style.dashPhase)
        put(path)
    }
    private func put(_ paint: Paint, _ opacity: Double) {
        func stops(_ gradient: Gradient) { put(Int32(gradient.stops.count)); for stop in gradient.stops { put(stop.location); put(stop.color.opacity(opacity).argb) } }
        switch paint {
        case .color(let color): put(Int32(0)); put(color.opacity(opacity).argb)
        case .linear(let gradient, let a, let b): put(Int32(1)); put(a.x); put(a.y); put(b.x); put(b.y); stops(gradient)
        case .radial(let gradient, let c, let r): put(Int32(2)); put(c.x); put(c.y); put(r); stops(gradient)
        }
    }
    /// 0: a sequence of segments; 1: a rectangle; 2: rounded corners; 3: an ellipse; 4: several outlines combined.
    private func put(_ path: Path) {
        func box(_ r: CGRect) { put(r.minX); put(r.minY); put(r.maxX); put(r.maxY) }
        if !path.removed.isEmpty {
            var whole = path
            whole.removed = []
            put(Int32(5)); put(Int32(path.removed.count + 1)); put(whole); path.removed.forEach { put($0) }
            return
        }
        if !path.united.isEmpty {
            var first = path
            first.united = []
            put(Int32(4)); put(Int32(path.united.count + 1)); put(first); path.united.forEach { put($0) }
            return
        }
        switch path.simple {
        case .rect(let r): put(Int32(1)); box(r)
        case .rounded(let r, let s): put(Int32(2)); box(r); put(s.width); put(s.height)
        case .ellipse(let r): put(Int32(3)); box(r)
        case nil:
            put(Int32(0)); put(Int32(path.elements.count))
            for element in path.elements {
                switch element {
                case .move(let p): put(Int32(0)); put(p.x); put(p.y)
                case .line(let p): put(Int32(1)); put(p.x); put(p.y)
                case .quadCurve(let p, let c): put(Int32(2)); put(c.x); put(c.y); put(p.x); put(p.y)
                case .curve(let p, let c, let d): put(Int32(3)); put(c.x); put(c.y); put(d.x); put(d.y); put(p.x); put(p.y)
                case .closeSubpath: put(Int32(4))
                }
            }
        }
    }
}
