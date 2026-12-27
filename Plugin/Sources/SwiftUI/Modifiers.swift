import CoreGraphics

extension View {
    // Layout
    public func padding(_ insets: EdgeInsets) -> some View { boxed(PaddingBox.self) { $0.insets = insets } }
    public func padding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
        let d = length ?? 16
        return padding(EdgeInsets(top: edges.contains(.top) ? d : 0, leading: edges.contains(.leading) ? d : 0, bottom: edges.contains(.bottom) ? d : 0, trailing: edges.contains(.trailing) ? d : 0))
    }
    public func padding(_ length: CGFloat) -> some View { padding(.all, length) }
    public func frame(width: CGFloat? = nil, height: CGFloat? = nil, alignment: Alignment = .center) -> some View { boxed(FrameBox.self) { ($0.width, $0.height, $0.alignment) = (width, height, alignment) } }
    public func frame(minWidth: CGFloat? = nil, idealWidth: CGFloat? = nil, maxWidth: CGFloat? = nil, minHeight: CGFloat? = nil, idealHeight: CGFloat? = nil, maxHeight: CGFloat? = nil, alignment: Alignment = .center) -> some View {
        boxed(FlexFrameBox.self) {
            ($0.minWidth, $0.idealWidth, $0.maxWidth) = (minWidth, idealWidth, maxWidth)
            ($0.minHeight, $0.idealHeight, $0.maxHeight, $0.alignment) = (minHeight, idealHeight, maxHeight, alignment)
        }
    }
    public func fixedSize() -> some View { fixedSize(horizontal: true, vertical: true) }
    public func fixedSize(horizontal: Bool, vertical: Bool) -> some View { boxed(FixedSizeBox.self) { ($0.horizontal, $0.vertical) = (horizontal, vertical) } }
    public func aspectRatio(_ ratio: CGFloat? = nil, contentMode: ContentMode) -> some View { boxed(RatioBox.self) { ($0.ratio, $0.fills) = (ratio, contentMode == .fill) } }
    public func scaledToFit() -> some View { aspectRatio(contentMode: .fit) }
    public func scaledToFill() -> some View { aspectRatio(contentMode: .fill) }
    public func position(_ p: CGPoint) -> some View { boxed(PositionBox.self) { $0.point = p } }
    public func position(x: CGFloat = 0, y: CGFloat = 0) -> some View { position(CGPoint(x: x, y: y)) }
    public func layoutPriority(_ value: Double) -> some View { boxed(PriorityBox.self) { $0.value = value } }
    public func alignmentGuide(_ guide: HorizontalAlignment, computeValue: @escaping @MainActor (ViewDimensions) -> CGFloat) -> some View { boxed(GuideBox.self) { $0.guides[Guide(guide)] = computeValue } }
    public func alignmentGuide(_ guide: VerticalAlignment, computeValue: @escaping @MainActor (ViewDimensions) -> CGFloat) -> some View { boxed(GuideBox.self) { $0.guides[Guide(guide)] = computeValue } }
    public func ignoresSafeArea(_ regions: SafeAreaRegions = .all, edges: Edge.Set = .all) -> some View { boxed(SafeAreaBox.self) { $0.edges = regions == .keyboard ? [] : edges } }
    public func safeAreaInset<V: View>(edge: VerticalEdge, alignment: HorizontalAlignment = .center, spacing: CGFloat? = nil, @ViewBuilder content: () -> V) -> some View {
        Inset(content: self, bar: content(), edge: edge, alignment: alignment, spacing: spacing ?? 0)
    }
    public func onGeometryChange<T: Equatable & Sendable>(for type: T.Type, of value: @escaping @MainActor (GeometryProxy) -> T, action: @escaping @MainActor (T) -> Void) -> some View {
        boxed(GeometryBox.self) { box in
            let last = box.node.slot(0) { Known<T>() }
            box.onPlace = { proxy in
                let new = value(proxy)
                guard last.value != new else { return }
                last.value = new
                box.node.host.later { action(new) }
            }
        }
    }

    // Drawing
    public func offset(_ d: CGSize) -> some View { boxed(EffectBox.self) { $0.offset = d } }
    public func offset(x: CGFloat = 0, y: CGFloat = 0) -> some View { offset(CGSize(width: x, height: y)) }
    public func opacity(_ value: Double) -> some View { boxed(EffectBox.self) { $0.opacity = value } }
    public func scaleEffect(_ s: CGFloat, anchor: UnitPoint = .center) -> some View { scaleEffect(x: s, y: s, anchor: anchor) }
    public func scaleEffect(x: CGFloat = 1, y: CGFloat = 1, anchor: UnitPoint = .center) -> some View { boxed(EffectBox.self) { ($0.scale, $0.anchor) = (CGSize(width: x, height: y), anchor) } }
    public func rotationEffect(_ angle: Angle, anchor: UnitPoint = .center) -> some View { boxed(EffectBox.self) { ($0.angle, $0.anchor) = (angle, anchor) } }
    public func transition(_ t: AnyTransition) -> some View {
        boxed(EffectBox.self) { ($0.anchor, $0.entrance) = (t.anchor, t.isIdentity ? nil : EffectBox.values(t.offset, CGSize(width: t.scale, height: t.scale), 0, t.opacity)) }
    }
    public func hidden() -> some View { boxed(HiddenBox.self) { _ in } }
    public func clipped() -> some View { boxed(ClipBox.self) { $0.shape = { Path($0) } } }
    public func clipShape<S: Shape>(_ shape: S) -> some View { boxed(ClipBox.self) { $0.shape = shape.path } }
    public func contentShape<S: Shape>(_ shape: S) -> some View { boxed(ContentShapeBox.self) { $0.shape = shape.path } }
    public func allowsHitTesting(_ isOn: Bool) -> some View { boxed(NoTouchBox.self) { $0.isOff = !isOn } }
    public func blendMode(_ mode: BlendMode) -> some View { boxed(BlendBox.self) { _ in } }
    public func shadow(color: Color = .black.opacity(0.33), radius: CGFloat, x: CGFloat = 0, y: CGFloat = 0) -> some View { self }
    public func symbolEffect(_ effect: SymbolEffect, options: SymbolEffectOptions = .init(), isActive: Bool = true) -> some View { SymbolMotion(content: self, effect: effect, isActive: isActive) }
    public func contentTransition(_ t: ContentTransition) -> some View { self }

    public func background<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { Layered(content: self, extra: content(), alignment: alignment, isBehind: true) }
    public func background<V: View>(_ view: V, alignment: Alignment = .center) -> some View { Layered(content: self, extra: view, alignment: alignment, isBehind: true) }
    @_disfavoredOverload public func background<S: ShapeStyle>(_ style: S, ignoresSafeAreaEdges: Edge.Set = .all) -> some View { boxed(ShapeBackBox.self) { ($0.shape, $0.style, $0.ignoresSafeArea) = ({ Path($0) }, style, !ignoresSafeAreaEdges.isEmpty) } }
    public func background(_ color: Color) -> some View { boxed(ShapeBackBox.self) { ($0.shape, $0.style, $0.ignoresSafeArea) = ({ Path($0) }, color, true) } }
    public func background<S: ShapeStyle, T: Shape>(_ style: S, in shape: T, fillStyle: FillStyle = FillStyle()) -> some View { boxed(ShapeBackBox.self) { ($0.shape, $0.style) = (shape.path, style) } }
    public func overlay<V: View>(alignment: Alignment = .center, @ViewBuilder content: () -> V) -> some View { Layered(content: self, extra: content(), alignment: alignment, isBehind: false) }
    public func overlay<V: View>(_ view: V, alignment: Alignment = .center) -> some View { Layered(content: self, extra: view, alignment: alignment, isBehind: false) }

    // Text and colors
    public func font(_ font: Font?) -> some View { touched { $0.font = font } }
    public func foregroundStyle<S: ShapeStyle>(_ style: S) -> some View { touched { env in
        if let level = style as? HierarchicalShapeStyle { env.foreground = Foreground(style: level.style(env)) } else { env.foreground = Foreground(style: style) } } }
    public func foregroundStyle<S: ShapeStyle, T: ShapeStyle>(_ style: S, _ second: T) -> some View { foregroundStyle(style) }
    public func tint(_ color: Color?) -> some View { touched { $0.tint = color } }
    public func lineLimit(_ count: Int?) -> some View { touched { $0.lineLimit = count } }
    public func lineLimit(_ range: ClosedRange<Int>) -> some View { touched { $0.lineLimit = range.upperBound } }
    public func lineLimit(_ count: Int, reservesSpace: Bool) -> some View { touched { $0.lineLimit = count } }
    public func minimumScaleFactor(_ scale: CGFloat) -> some View { touched { $0.minimumScale = scale } }
    public func multilineTextAlignment(_ alignment: TextAlignment) -> some View { touched { $0.textAlignment = alignment } }
    public func monospacedDigit() -> some View { touched { $0.hasFixedDigits = true } }
    public func fontWeight(_ weight: Font.Weight?) -> some View { touched { $0.font = ($0.font ?? .body).weight(weight ?? .regular) } }
    public func bold() -> some View { fontWeight(.bold) }
    public func dynamicTypeSize(_ range: PartialRangeThrough<DynamicTypeSize>) -> some View { touched { $0.dynamicTypeSize = min($0.dynamicTypeSize, range.upperBound); $0.textScale = min($0.textScale, range.upperBound.scale) } }
    public func dynamicTypeSize(_ range: ClosedRange<DynamicTypeSize>) -> some View { dynamicTypeSize(...range.upperBound) }
    public func dynamicTypeSize(_ size: DynamicTypeSize) -> some View { touched { $0.dynamicTypeSize = size; $0.textScale = size.scale } }
    public func preferredColorScheme(_ scheme: ColorScheme?) -> some View {
        _Touched(content: self, before: { node, _ in node.slot(0) { SchemeWish(node) }.scheme = scheme })
    }
    public func disabled(_ isOff: Bool) -> some View { touched { if isOff { $0.isEnabled = false } } }
    public func controlSize(_ size: ControlSize) -> some View { touched { $0.controlSize = size } }
    public func labelsHidden() -> some View { touched { $0.hidesLabels = true } }

    // Scrolling and typing
    public func scrollIndicators(_ v: ScrollIndicatorVisibility) -> some View { touched { $0.hidesScrollBars = v == .hidden || v == .never } }
    public func scrollBounceBehavior(_ b: ScrollBounceBehavior, axes: Axis.Set = .vertical) -> some View { self }
    public func scrollDismissesKeyboard(_ mode: ScrollDismissesKeyboardMode) -> some View { self }
    public func contentMargins(_ edges: Edge.Set = .all, _ length: CGFloat?, for placement: ContentMarginPlacement = .automatic) -> some View { touched { env in
        let d = length ?? 0
        if edges.contains(.top) { env.contentMargins.top = d }; if edges.contains(.leading) { env.contentMargins.leading = d }
        if edges.contains(.bottom) { env.contentMargins.bottom = d }; if edges.contains(.trailing) { env.contentMargins.trailing = d } } }
    public func contentMargins(_ length: CGFloat, for placement: ContentMarginPlacement = .automatic) -> some View { contentMargins(.all, length) }
    public func focused(_ binding: FocusState<Bool>.Binding) -> some View { touched { $0.focus = binding.source } }
    public func submitLabel(_ label: SubmitLabel) -> some View { self }
    public func onSubmit(_ action: @escaping @MainActor () -> Void) -> some View { touched { $0.submit = action } }
    public func autocorrectionDisabled(_ isOff: Bool = true) -> some View { self }
    public func textInputAutocapitalization(_ mode: TextInputAutocapitalization?) -> some View { self }

    // Lifecycle
    public func id<ID: Hashable>(_ id: ID) -> some View { Identified(content: self, id: id) }
    public func tag<V: Hashable>(_ value: V) -> some View { boxed(TagBox.self) { $0.value = AnyHashable(value) } }
    public func onAppear(perform action: (@MainActor () -> Void)? = nil) -> some View { _Touched(content: self, after: { node in node.slot(0) { Lifecycle(node) }.onAppear = action }) }
    public func onDisappear(perform action: (@MainActor () -> Void)? = nil) -> some View { _Touched(content: self, after: { node in node.slot(0) { Lifecycle(node) }.onDisappear = action }) }
    public func task(priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @isolated(any) @Sendable () async -> Void) -> some View { task(id: 0, action) }
    public func task<T: Hashable>(id: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @isolated(any) @Sendable () async -> Void) -> some View {
        _Touched(content: self, after: { node in
            let life = node.slot(0) { Lifecycle(node) }
            life.makeTask = { Task { @MainActor in await action() } }
            life.restart(AnyHashable(id))
        })
    }
    public func task<T: Equatable>(id: T, priority: TaskPriority = .userInitiated, @_inheritActorContext _ action: @escaping @isolated(any) @Sendable () async -> Void) -> some View {
        _Touched(content: self, after: { node in
            let life = node.slot(0) { Lifecycle(node) }, last = node.slot(1) { Known<T>() }
            life.makeTask = { Task { @MainActor in await action() } }
            if last.value != id { last.count += 1; last.value = id }
            life.restart(AnyHashable(last.count))
        })
    }
    public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping @MainActor (V, V) -> Void) -> some View {
        _Touched(content: self, after: { node in
            let last = node.slot(0) { Known<V>() }
            guard let old = last.value else {
                last.value = value
                if initial { node.host.later { action(value, value) } }
                return
            }
            guard old != value else { return }
            last.value = value
            node.host.later { action(old, value) }
        })
    }
    public func onChange<V: Equatable>(of value: V, initial: Bool = false, _ action: @escaping @MainActor () -> Void) -> some View { onChange(of: value, initial: initial) { _, _ in action() } }
    public func animation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        _Touched(content: self, before: { node, _ in
            let last = node.slot(0) { Known<V>() }, saved = node.slot(1) { Known<Animation?>() }
            saved.value = .some(node.host.animation)
            if let old = last.value, old != value { node.host.animation = animation }
            last.value = value
        }, after: { node in node.host.animation = node.slot(1) { Known<Animation?>() }.value ?? nil })
    }

    // A value that travels up
    public func anchorPreference<A, K: PreferenceKey>(key: K.Type = K.self, value: Anchor<A>.Source, transform: @escaping (Anchor<A>) -> K.Value) -> some View {
        boxed(PreferenceBox.self) { $0.preferences[ObjectIdentifier(K.self)] = transform(value.make($0)) }
    }
    public func overlayPreferenceValue<K: PreferenceKey, V: View>(_ key: K.Type = K.self, alignment: Alignment = .center, @ViewBuilder _ content: @escaping (K.Value) -> V) -> some View {
        PreferenceOverlay<Self, K, V>(content: self, make: content)
    }

    // Android's accessibility does not read these screens yet.
    public func accessibilityLabel(_ label: Text) -> some View { self }
    public func accessibilityLabel(_ label: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func accessibilityLabel(_ label: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload public func accessibilityLabel(_ label: some StringProtocol) -> some View { self }
    public func accessibilityValue(_ value: Text) -> some View { self }
    public func accessibilityValue(_ value: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func accessibilityValue(_ value: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload public func accessibilityValue(_ value: some StringProtocol) -> some View { self }
    public func accessibilityHint(_ hint: Text) -> some View { self }
    public func accessibilityHint(_ hint: LocalizedStringKey) -> some View { self }
    @_disfavoredOverload public func accessibilityHint(_ hint: LocalizedStringResource) -> some View { self }
    @_disfavoredOverload public func accessibilityHint(_ hint: some StringProtocol) -> some View { self }
    public func accessibilityHidden(_ hidden: Bool) -> some View { self }
    public func accessibilityElement(children: AccessibilityChildBehavior = .ignore) -> some View { self }
    public func accessibilityAddTraits(_ traits: AccessibilityTraits) -> some View { self }
    public func accessibilityRemoveTraits(_ traits: AccessibilityTraits) -> some View { self }
    public func accessibilityRespondsToUserInteraction(_ responds: Bool = true) -> some View { self }
    public func accessibilityAction(_ action: @escaping @MainActor () -> Void) -> some View { self }
    public func accessibilityAction(named name: LocalizedStringKey, _ action: @escaping @MainActor () -> Void) -> some View { self }
    public func accessibilityAdjustableAction(_ action: @escaping @MainActor (AccessibilityAdjustmentDirection) -> Void) -> some View { self }
    public func accessibilitySortPriority(_ priority: Double) -> some View { self }
}

final class Known<T> { var value: T?; var count = 0; init() {} }
final class PreferenceBox: Wrap, @preconcurrency Equatable { static func == (a: PreferenceBox, b: PreferenceBox) -> Bool { a === b }; var preferences: [ObjectIdentifier: Any] = [:] }
public protocol PreferenceKey { associatedtype Value; static var defaultValue: Value { get }; static func reduce(value: inout Value, nextValue: () -> Value) }

struct PreferenceOverlay<Content: View, K: PreferenceKey, V: View>: Primitive {
    let content: Content, make: (K.Value) -> V
    static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? LayeredBox ?? LayeredBox(node)
        node.box = box
        box.isBehind = false
        node.setChild(0, view.content)
        let sources = node.slot(0) { Sources() }
        if !sources.isWatched {
            sources.isWatched = true
            node.host.readers.append(.init(node: node) { node in find(node) != sources.found })
        }
        node.refresh = { node in fill(node, view, sources) }
        fill(node, view, sources)
    }
    private static func fill(_ node: Node, _ view: Self, _ sources: Sources) {
        sources.found = find(node)
        var value = K.defaultValue
        for box in sources.found { if let known = box.preferences[ObjectIdentifier(K.self)] as? K.Value { K.reduce(value: &value) { known } } }
        node.setChild(1, node.tracking { view.make(value) })
    }
    /// The visible ones: in a `ViewThatFits`, only the chosen version counts, and it is only known once everything is placed.
    private static func find(_ node: Node) -> [PreferenceBox] {
        var found: [PreferenceBox] = []
        func collect(_ node: Node) {
            guard !node.isHidden else { return }
            if let box = node.box as? PreferenceBox, box.preferences[ObjectIdentifier(K.self)] != nil { found.append(box) }
            node.children.forEach { if !$0.isDetached { collect($0) } }
        }
        if let first = node.children.first { collect(first) }
        return found
    }
}
@MainActor private final class Sources { var found: [PreferenceBox] = [], isWatched = false }
struct Layered<Content: View, Extra: View>: Primitive {
    let content: Content, extra: Extra, alignment: Alignment, isBehind: Bool
    static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? LayeredBox ?? LayeredBox(node)
        node.box = box
        (box.alignment, box.isBehind) = (view.alignment, view.isBehind)
        node.setChild(0, view.content)
        node.setChild(1, view.extra)
    }
}
struct Inset<Content: View, Bar: View>: Primitive {
    let content: Content, bar: Bar, edge: VerticalEdge, alignment: HorizontalAlignment, spacing: CGFloat
    static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? InsetBox ?? InsetBox(node)
        node.box = box
        (box.edge, box.alignment, box.spacing) = (view.edge, view.alignment, view.spacing)
        node.setChild(0, view.content)
        node.setChild(1, view.bar)
    }
}
struct Identified<Content: View>: Primitive {
    let content: Content, id: AnyHashable
    init<ID: Hashable>(content: Content, id: ID) { (self.content, self.id) = (content, AnyHashable(id)) }
    static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? AnchorBox ?? AnchorBox(node)
        node.box = box
        box.id = view.id
        node.setChild(0, view.content, key: view.id)
    }
}
struct SymbolMotion<Content: View>: View {
    let content: Content, effect: SymbolEffect, isActive: Bool
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !isActive)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let bounce = max(sin(t.truncatingRemainder(dividingBy: 1.6) / 0.5 * .pi), 0) * (t.truncatingRemainder(dividingBy: 1.6) < 0.5 ? 1 : 0)
            content.opacity(isActive && effect.isPulse ? 0.65 + 0.35 * cos(t * 3.2) : 1).offset(y: isActive && !effect.isPulse ? -5 * bounce : 0)
        }
    }
}

public enum ContentMode: Sendable { case fit, fill }
public struct SafeAreaRegions: Equatable, Sendable { let id: Int; public static let all = Self(id: 0), container = Self(id: 1), keyboard = Self(id: 2) }
public struct AnyTransition: Sendable {
    var offset = CGSize.zero, scale: CGFloat = 1, opacity = 1.0, anchor = UnitPoint.center, isIdentity = false
    public static let identity = AnyTransition(isIdentity: true), opacity = AnyTransition(opacity: 0), scale = AnyTransition(scale: 0.01)
    public static func scale(scale: CGFloat, anchor: UnitPoint = .center) -> AnyTransition { AnyTransition(scale: scale, anchor: anchor) }
    public static func move(edge: Edge) -> AnyTransition {
        let d: CGFloat = 140
        return switch edge { case .top: AnyTransition(offset: CGSize(width: 0, height: -d), opacity: 0); case .bottom: AnyTransition(offset: CGSize(width: 0, height: d), opacity: 0)
        case .leading: AnyTransition(offset: CGSize(width: -d, height: 0), opacity: 0); case .trailing: AnyTransition(offset: CGSize(width: d, height: 0), opacity: 0) }
    }
    public func combined(with other: AnyTransition) -> AnyTransition {
        AnyTransition(offset: CGSize(width: offset.width + other.offset.width, height: offset.height + other.offset.height), scale: scale * other.scale, opacity: opacity * other.opacity, anchor: anchor == .center ? other.anchor : anchor)
    }
}
public struct SymbolEffect: Sendable { let isPulse: Bool; public var up: SymbolEffect { self }; public static let pulse = Self(isPulse: true), bounce = Self(isPulse: false) }
public struct SymbolEffectOptions: Sendable {
    public init() {}
    public struct Repeat: Sendable { public static func periodic(_ count: Int? = nil, delay: Double? = nil) -> Repeat { Repeat() } }
    public static func `repeat`(_ r: Repeat) -> Self { Self() }
}
public struct ContentTransition: Sendable { public static func numericText(value: Double) -> Self { Self() }; public static func numericText(countsDown: Bool = false) -> Self { Self() }; public static let identity = Self(), opacity = Self() }
public enum ScrollIndicatorVisibility: Sendable { case automatic, visible, hidden, never }
public enum ScrollBounceBehavior: Sendable { case automatic, always, basedOnSize }
public enum ScrollDismissesKeyboardMode: Sendable { case automatic, immediately, interactively, never }
public enum ContentMarginPlacement: Sendable { case automatic, scrollContent, scrollIndicators }
public enum SubmitLabel: Sendable { case done, go, search, send, next, `return`, `continue` }
public enum TextInputAutocapitalization: Sendable { case never, words, sentences, characters }
public enum AccessibilityChildBehavior: Sendable { case ignore, combine, contain }
public enum AccessibilityAdjustmentDirection: Sendable { case increment, decrement }
public struct AccessibilityTraits: OptionSet, Sendable { public let rawValue: Int; public init(rawValue: Int) { self.rawValue = rawValue }
    public static let isButton = Self(rawValue: 1), isSelected = Self(rawValue: 2), isHeader = Self(rawValue: 4), isImage = Self(rawValue: 8), updatesFrequently = Self(rawValue: 16), isModal = Self(rawValue: 32), isStaticText = Self(rawValue: 64), startsMediaSession = Self(rawValue: 128), allowsDirectInteraction = Self(rawValue: 256), isToggle = Self(rawValue: 512) }
extension GeometryProxy {
    public struct NamedSpace: Sendable { public static let scrollView = NamedSpace() }
    /// What is visible of the scrolling page, in the coordinates of this view.
    public func bounds(of space: NamedSpace) -> CGRect? {
        guard let scroll = box.node.ancestorBox(ScrollBox.self) else { return nil }
        let a = scroll.globalFrame, b = box.globalFrame
        return a.offsetBy(dx: -b.minX, dy: -b.minY)
    }
}
