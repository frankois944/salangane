@_spi(Reflection) import Swift

// L'arbre des vues. Une vue SwiftUI n'est qu'une description, refaite à chaque changement ; `Node` est ce qui dure :
// son état, ses enfants, sa place à l'écran.

@MainActor @preconcurrency public protocol View {
    associatedtype Body: View
    @ViewBuilder @MainActor @preconcurrency var body: Body { get }
    static func _update(_ node: Node, _ view: Self)
}

extension Never: View { public var body: Never { fatalError() } }
/// Une vue que ce module dessine lui-même : elle n'a pas de `body`.
@MainActor public protocol Primitive: View where Body == Never {}
extension Primitive { public var body: Never { fatalError() } }

extension View {
    public static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }

    private static func evaluate(_ node: Node, _ view: Self) {
        var view = view
        let fields = Fields.of(Self.self)
        fields.install(&view, node)
        if fields.isAnimatable { view = animated(view, node) }
        let body = node.tracking { view.body }
        node.setChild(0, body)
    }

    private static func animated(_ view: Self, _ node: Node) -> Self {
        func open<A: Animatable>(_ value: A) -> A {
            var value = value
            let slot = node.motion(A.AnimatableData.self)
            value.animatableData = slot.follow(value.animatableData, node)
            return value
        }
        guard let animatable = view as? any Animatable else { return view }
        return open(animatable) as! Self
    }
}

/// Où se trouvent, dans une vue, ses `@State`, `@Environment`…
@MainActor struct Fields {
    private var items: [(offset: Int, type: any DynamicProperty.Type)] = []
    var isAnimatable = false
    private static var known: [ObjectIdentifier: Fields] = [:]

    static func of<V>(_ type: V.Type) -> Fields {
        if let fields = known[ObjectIdentifier(type)] { return fields }
        var fields = Fields()
        fields.isAnimatable = type is any Animatable.Type
        _ = _forEachField(of: type) { _, offset, kind, _ in
            if let property = kind as? any DynamicProperty.Type { fields.items.append((offset, property)) }
            return true
        }
        known[ObjectIdentifier(type)] = fields
        return fields
    }

    func install<V>(_ view: inout V, _ node: Node, from slot: Int = 0) {
        guard !items.isEmpty else { return }
        withUnsafeMutablePointer(to: &view) { pointer in
            let raw = UnsafeMutableRawPointer(pointer)
            for (index, item) in items.enumerated() { Self.install(item.type, raw + item.offset, node, slot + index) }
        }
    }

    private static func install<P: DynamicProperty>(_ type: P.Type, _ raw: UnsafeMutableRawPointer, _ node: Node, _ slot: Int) {
        raw.assumingMemoryBound(to: P.self).pointee._install(node, slot)
    }
}

@MainActor @preconcurrency public protocol DynamicProperty { mutating func _install(_ node: Node, _ slot: Int) }
extension DynamicProperty { public mutating func _install(_ node: Node, _ slot: Int) {} }

@MainActor public final class Node {
    unowned let host: Host
    private(set) weak var parent: Node?
    var children: [Node] = []
    let viewType: Any.Type
    var env: EnvironmentValues
    var refresh: ((Node) -> Void)?
    /// Ce qui se mesure et se dessine. Sans boîte, un nœud laisse ses enfants à son parent, comme un `Group`.
    var box: Box?
    /// Un enfant montré ailleurs : une feuille, une bulle.
    var isDetached = false
    /// Le nœud qui place un enfant montré ailleurs, comme un bouton de la barre du haut.
    weak var owner: Node?
    var isHidden = false { didSet { if isHidden != oldValue { host.checksLifecycle = true } } }
    var key: AnyHashable?
    private var slots: [Int: AnyObject] = [:]
    private var motionSlot: AnyObject?
    var onRemove: [() -> Void] = []
    var isGone = false
    private var knownItems: [Box]?
    private var trackingCount = 0
    let depth: Int

    init(_ type: Any.Type, _ env: EnvironmentValues, _ parent: Node?, _ host: Host) {
        (viewType, self.env, self.parent, self.host) = (type, env, parent, host)
        depth = (parent?.depth ?? 0) + 1
    }

    func slot<T: AnyObject>(_ index: Int, _ make: () -> T) -> T {
        if let known = slots[index] as? T { return known }
        let made = make()
        slots[index] = made
        return made
    }

    func motion<Value: VectorArithmetic>(_ type: Value.Type) -> Motion<Value> {
        if let known = motionSlot as? Motion<Value> { return known }
        let made = Motion<Value>()
        motionSlot = made
        return made
    }

    func setChild<V: View>(_ index: Int, _ view: V, _ env: EnvironmentValues? = nil, key: AnyHashable? = nil, detached: Bool = false) {
        let env = env ?? self.env
        let node: Node
        if index < children.count, children[index].viewType == V.self, children[index].key == key {
            node = children[index]
            node.env = env
        } else {
            node = Node(V.self, env, self, host)
            node.key = key
            node.isDetached = detached
            if index < children.count { children[index].remove(); children[index] = node } else { children.append(node) }
        }
        node.host.clean(node)
        V._update(node, view)
        node.forgetItems()
        // Son contenu a pu changer : les tailles gardées ne valent plus rien.
        node.box?.forget()
    }

    func trimChildren(to count: Int) {
        while children.count > count { children.removeLast().remove() }
    }

    func remove() {
        guard !isGone else { return }
        isGone = true
        host.clean(self)
        children.forEach { $0.remove() }
        onRemove.forEach { $0() }
        onRemove = []
        refresh = nil
        box = nil
        knownItems = nil
    }

    /// Ce que lit `body` sera surveillé : au prochain changement, ce nœud se refait.
    func tracking<T>(_ body: () -> T) -> T {
        trackingCount += 1
        let count = trackingCount
        return withObservationTracking(body) { [weak self] in
            // Appelé juste avant le changement, d'où qu'il vienne.
            if Thread.isMainThread {
                MainActor.assumeIsolated { if let self, self.trackingCount == count { self.setNeedsUpdate() } }
            } else {
                DispatchQueue.main.async { [weak self] in MainActor.assumeIsolated { if let self, self.trackingCount == count { self.setNeedsUpdate() } } }
            }
        }
    }

    func setNeedsUpdate() { if !isGone { host.mark(self) } }

    var items: [Box] {
        if let knownItems { return knownItems }
        let items: [Box] = if let box { box.isPresent ? [box] : [] } else { children.flatMap { $0.isDetached ? [] : $0.items } }
        knownItems = items
        return items
    }
    /// Les boîtes des enfants, pour un nœud qui en a une.
    var kids: [Box] { children.count == 1 && !children[0].isDetached ? children[0].items : children.flatMap { $0.isDetached ? [] : $0.items } }

    func forgetItems() { knownItems = nil }
    func invalidateUp() {
        var node: Node? = self
        while let current = node {
            current.knownItems = nil
            current.box?.forget()
            node = current.isDetached ? current.owner : current.parent
        }
    }

    var isVisible: Bool {
        var node: Node? = self
        while let current = node { if current.isHidden || current.isGone { return false }; node = current.parent }
        return true
    }
    func ancestorBox<B: Box>(_ type: B.Type) -> B? {
        var node = parent
        while let current = node { if let box = current.box as? B { return box }; node = current.parent }
        return nil
    }
}

// MARK: Composer des vues

@resultBuilder public enum ViewBuilder {
    public static func buildBlock() -> EmptyView { EmptyView() }
    public static func buildBlock<C: View>(_ content: C) -> C { content }
    public static func buildBlock<each C: View>(_ content: repeat each C) -> TupleView<repeat each C> { TupleView(content: (repeat each content)) }
    public static func buildExpression<C: View>(_ content: C) -> C { content }
    public static func buildIf<C: View>(_ content: C?) -> C? { content }
    public static func buildEither<A: View, B: View>(first: A) -> _ConditionalContent<A, B> { _ConditionalContent(storage: .first(first)) }
    public static func buildEither<A: View, B: View>(second: B) -> _ConditionalContent<A, B> { _ConditionalContent(storage: .second(second)) }
    public static func buildLimitedAvailability<C: View>(_ content: C) -> AnyView { AnyView(content) }
}

public struct EmptyView: Primitive {
    public nonisolated init() {}
    public static func _update(_ node: Node, _ view: EmptyView) {}
}

public struct TupleView<each C: View>: Primitive {
    let content: (repeat each C)
    nonisolated init(content: (repeat each C)) { self.content = content }
    public static func _update(_ node: Node, _ view: Self) {
        var index = 0
        func set<V: View>(_ child: V) { node.setChild(index, child); index += 1 }
        repeat set(each view.content)
    }
}

public struct _ConditionalContent<A: View, B: View>: Primitive {
    enum Storage { case first(A), second(B) }
    let storage: Storage
    nonisolated init(storage: Storage) { self.storage = storage }
    public static func _update(_ node: Node, _ view: Self) {
        switch view.storage {
        case .first(let a): node.setChild(0, a, key: 0)
        case .second(let b): node.setChild(0, b, key: 1)
        }
    }
}

extension Optional: View where Wrapped: View {
    public var body: Never { fatalError() }
    public static func _update(_ node: Node, _ view: Self) {
        if let view { node.setChild(0, view) } else { node.trimChildren(to: 0) }
    }
}

public struct Group<Content: View>: Primitive {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public static func _update(_ node: Node, _ view: Self) { node.setChild(0, view.content) }
}

public struct AnyView: Primitive {
    let update: @MainActor (Node) -> Void
    public nonisolated init<V: View>(_ view: V) { nonisolated(unsafe) let view = view; update = { $0.setChild(0, view) } }
    public static func _update(_ node: Node, _ view: Self) { view.update(node) }
}

public struct ForEach<Data: RandomAccessCollection, ID: Hashable, Content> {
    public let data: Data, content: (Data.Element) -> Content
    let id: (Data.Element) -> ID
    /// Pour ce qui n'est pas une vue, comme les points d'une courbe.
    public init(plain data: Data, id: KeyPath<Data.Element, ID>, content: @escaping (Data.Element) -> Content) {
        (self.data, self.content) = (data, content)
        self.id = { $0[keyPath: id] }
    }
}
extension ForEach: View, Primitive where Content: View {
    public typealias Body = Never
    public init(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder content: @escaping (Data.Element) -> Content) {
        (self.data, self.content) = (data, content)
        self.id = { $0[keyPath: id] }
    }
    public static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }
    @MainActor private static func evaluate(_ node: Node, _ view: Self) {
        let ids = view.data.map { AnyHashable(view.id($0)) }
        // Une valeur lue seulement dans une ligne doit refaire la liste.
        let rows = node.tracking { view.data.map(view.content) }
        // Une ligne qui a bougé garde son état.
        if node.children.map(\.key) != ids.map(Optional.some) {
            var known: [AnyHashable: Node] = [:]
            for child in node.children { if let key = child.key, known[key] == nil { known[key] = child } else { child.remove() } }
            node.children = []
            for (id, row) in zip(ids, rows) {
                if let child = known.removeValue(forKey: id) { node.children.append(child) }
                node.setChild(node.children.count - (node.children.last?.key == id ? 1 : 0), row, key: id)
            }
            known.values.forEach { $0.remove() }
        } else {
            for (index, row) in rows.enumerated() { node.setChild(index, row, key: ids[index]) }
        }
    }
}
extension ForEach where Data.Element: Identifiable, ID == Data.Element.ID, Content: View {
    public init(_ data: Data, @ViewBuilder content: @escaping (Data.Element) -> Content) { self.init(data, id: \.id, content: content) }
}
extension ForEach where Data == Range<Int>, ID == Int, Content: View {
    public init(_ data: Range<Int>, @ViewBuilder content: @escaping (Int) -> Content) { self.init(data, id: \.self, content: content) }
}

@MainActor @preconcurrency public protocol ViewModifier {
    associatedtype Body: View
    typealias Content = _ViewModifier_Content<Self>
    @ViewBuilder func body(content: Content) -> Body
}
public struct _ViewModifier_Content<M>: Primitive {
    let view: AnyView
    public static func _update(_ node: Node, _ view: Self) { view.view.update(node) }
}
public struct ModifiedContent<Content: View, Modifier: ViewModifier>: Primitive {
    let content: Content, modifier: Modifier
    public static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }
    private static func evaluate(_ node: Node, _ view: Self) {
        var modifier = view.modifier
        Fields.of(Modifier.self).install(&modifier, node)
        let content = _ViewModifier_Content<Modifier>(view: AnyView(view.content))
        node.setChild(0, node.tracking { modifier.body(content: content) })
    }
}
extension View { public func modifier<M: ViewModifier>(_ modifier: M) -> ModifiedContent<Self, M> { ModifiedContent(content: self, modifier: modifier) } }

/// Une vue avec quelque chose autour : une marge, un fond, un geste…
public struct _Modified<Content: View, B: Box>: Primitive {
    let content: Content
    var change: ((inout EnvironmentValues) -> Void)?
    let configure: @MainActor (B) -> Void
    public static func _update(_ node: Node, _ view: Self) {
        let box: B
        if let known = node.box as? B { box = known } else { box = B(node); node.box = box }
        view.configure(box)
        var env = node.env
        view.change?(&env)
        node.setChild(0, view.content, env)
        box.didUpdate()
    }
}
extension View {
    func boxed<B: Box>(_ type: B.Type, _ configure: @escaping @MainActor (B) -> Void) -> _Modified<Self, B> { _Modified(content: self, configure: configure) }
}

/// Change l'environnement, ou suit la vie d'une vue, sans rien prendre à l'écran.
public struct _Touched<Content: View>: Primitive {
    let content: Content
    var before: @MainActor (Node, inout EnvironmentValues) -> Void = { _, _ in }
    var after: @MainActor (Node) -> Void = { _ in }
    public static func _update(_ node: Node, _ view: Self) {
        var env = node.env
        view.before(node, &env)
        node.setChild(0, view.content, env)
        view.after(node)
    }
}

// MARK: État

@MainActor final class StateBox<Value> {
    var value: Value { didSet { changed(oldValue) } }
    weak var node: Node?
    init(_ value: Value) { self.value = value }
    private func changed(_ old: Value) {
        if let old = old as? any Equatable, isEqual(old, value) { return }
        node?.setNeedsUpdate()
    }
}
func isEqual<E: Equatable>(_ a: E, _ b: Any) -> Bool { (b as? E) == a }

@propertyWrapper public struct State<Value>: DynamicProperty {
    private let initial: Value
    private var box: StateBox<Value>?
    public nonisolated init(wrappedValue: Value) { initial = wrappedValue }
    public nonisolated init(initialValue: Value) { initial = initialValue }
    public var wrappedValue: Value {
        get { box?.value ?? initial }
        nonmutating set { box?.value = newValue }
    }
    public var projectedValue: Binding<Value> { let state = self; return Binding(get: { state.wrappedValue }, set: { state.wrappedValue = $0 }) }
    public mutating func _install(_ node: Node, _ slot: Int) {
        box = node.slot(slot) { StateBox(initial) }
        box?.node = node
    }
}
extension State where Value: ExpressibleByNilLiteral { public nonisolated init() { self.init(wrappedValue: nil) } }

@propertyWrapper @dynamicMemberLookup public struct Binding<Value>: DynamicProperty {
    let get: @MainActor () -> Value, set: @MainActor (Value) -> Void
    public nonisolated init(get: @escaping @MainActor () -> Value, set: @escaping @MainActor (Value) -> Void) { (self.get, self.set) = (get, set) }
    public init(projectedValue: Binding<Value>) { self = projectedValue }
    public static func constant(_ value: Value) -> Binding { Binding(get: { value }, set: { _ in }) }
    public var wrappedValue: Value { get { get() } nonmutating set { set(newValue) } }
    public var projectedValue: Binding<Value> { self }
    public subscript<T>(dynamicMember path: WritableKeyPath<Value, T>) -> Binding<T> {
        let base = self
        return Binding<T>(get: { base.wrappedValue[keyPath: path] }, set: { var value = base.wrappedValue; value[keyPath: path] = $0; base.wrappedValue = value })
    }
    public func animation(_ animation: Animation? = .default) -> Binding<Value> { let base = self; return Binding(get: base.get, set: { value in withAnimation(animation) { base.set(value) } }) }
    /// Une valeur qui a disparu entre-temps garde la dernière connue.
    public init?(_ base: Binding<Value?>) {
        guard let value = base.wrappedValue else { return nil }
        self.init(get: { base.wrappedValue ?? value }, set: { base.wrappedValue = $0 })
    }
}

@propertyWrapper @dynamicMemberLookup public struct Bindable<Value: AnyObject> {
    public var wrappedValue: Value
    public nonisolated init(wrappedValue: Value) { self.wrappedValue = wrappedValue }
    public nonisolated init(_ value: Value) { wrappedValue = value }
    public var projectedValue: Bindable<Value> { self }
    @MainActor public subscript<T>(dynamicMember path: ReferenceWritableKeyPath<Value, T>) -> Binding<T> {
        let object = wrappedValue
        return Binding(get: { object[keyPath: path] }, set: { object[keyPath: path] = $0 })
    }
}

@propertyWrapper public struct Environment<Value>: DynamicProperty {
    private let read: @MainActor (EnvironmentValues) -> Value
    private var value: Value?
    public nonisolated init(_ path: KeyPath<EnvironmentValues, Value>) { nonisolated(unsafe) let path = path; read = { $0[keyPath: path] } }
    public nonisolated init(_ type: Value.Type) where Value: AnyObject { read = { $0.object(type) } }
    public var wrappedValue: Value { value ?? read(EnvironmentValues()) }
    public mutating func _install(_ node: Node, _ slot: Int) { value = read(node.env) }
}

@propertyWrapper public struct FocusState<Value: Hashable>: DynamicProperty {
    private var box: StateBox<Value>?
    private let initial: Value
    public nonisolated init() where Value == Bool { initial = false }
    public var wrappedValue: Value { get { box?.value ?? initial } nonmutating set { box?.value = newValue } }
    public var projectedValue: Binding { let state = self; return Binding(source: SwiftUI.Binding(get: { state.wrappedValue }, set: { state.wrappedValue = $0 })) }
    public mutating func _install(_ node: Node, _ slot: Int) { box = node.slot(slot) { StateBox(initial) }; box?.node = node }
    @propertyWrapper public struct Binding {
        let source: SwiftUI.Binding<Value>
        init(source: SwiftUI.Binding<Value>) { self.source = source }
        public var wrappedValue: Value { get { MainActor.assumeIsolated { source.wrappedValue } } nonmutating set { MainActor.assumeIsolated { source.wrappedValue = newValue } } }
        public var projectedValue: Binding { self }
    }
}

@propertyWrapper public struct GestureState<Value>: DynamicProperty {
    let initial: Value
    var box: StateBox<Value>?
    public nonisolated init(wrappedValue: Value) { initial = wrappedValue }
    public var wrappedValue: Value { box?.value ?? initial }
    public var projectedValue: GestureState<Value> { self }
    public mutating func _install(_ node: Node, _ slot: Int) { box = node.slot(slot) { StateBox(initial) }; box?.node = node }
}

@propertyWrapper public struct AppStorage<Value>: DynamicProperty {
    private let key: String, initial: Value, read: (String) -> Value?, write: (String, Value) -> Void
    private var box: StateBox<Value>?
    public nonisolated init(wrappedValue: Value, _ key: String) where Value: RawRepresentable, Value.RawValue == String {
        (self.key, initial) = (key, wrappedValue)
        read = { SavedDefaults.standard.string(forKey: $0).flatMap(Value.init(rawValue:)) }
        write = { SavedDefaults.standard.set($1.rawValue, forKey: $0) }
    }
    public var wrappedValue: Value { get { box?.value ?? initial } nonmutating set { write(key, newValue); box?.value = newValue } }
    public var projectedValue: Binding<Value> { let state = self; return Binding(get: { state.wrappedValue }, set: { state.wrappedValue = $0 }) }
    public mutating func _install(_ node: Node, _ slot: Int) { box = node.slot(slot) { StateBox(read(key) ?? initial) }; box?.node = node }
}

@propertyWrapper public struct ScaledMetric<Value: BinaryFloatingPoint>: DynamicProperty {
    private let base: Value
    private var scale: CGFloat = 1
    public nonisolated init(wrappedValue: Value, relativeTo style: Font.TextStyle = .body) { base = wrappedValue }
    public var wrappedValue: Value { base * Value(scale) }
    public mutating func _install(_ node: Node, _ slot: Int) { scale = node.env.textScale }
}

// MARK: Environnement

public protocol EnvironmentKey { associatedtype Value; static var defaultValue: Value { get } }

public struct EnvironmentValues: @unchecked Sendable {
    private var values: [ObjectIdentifier: Any] = [:]
    public init() {}
    public subscript<K: EnvironmentKey>(_ key: K.Type) -> K.Value {
        get { values[ObjectIdentifier(key)] as? K.Value ?? K.defaultValue }
        set { values[ObjectIdentifier(key)] = newValue }
    }
    func object<T: AnyObject>(_ type: T.Type) -> T {
        guard let object = values[ObjectIdentifier(type)] as? T else { fatalError("\(type) manque dans l'environnement") }
        return object
    }
    mutating func set<T: AnyObject>(_ object: T) { values[ObjectIdentifier(T.self)] = object }

    // Les plus lues, rangées à part : elles passent par tous les textes.
    var font: Font?
    var foreground: Foreground?
    var tint: Color?
    var lineLimit: Int?
    var minimumScale: CGFloat = 1
    var textAlignment = TextAlignment.leading
    var textScale: CGFloat = 1
    var hasFixedDigits = false
    public var colorScheme = ColorScheme.dark
    public var isEnabled = true
    public var accessibilityReduceMotion = false
    public var scenePhase = ScenePhase.active
    public var dynamicTypeSize = DynamicTypeSize.large
    public var dismiss = DismissAction {}
    public var openURL = OpenURLAction { _ in }
    public var locale = Locale.current
    var buttonStyle: (any ButtonStyle)?
    var labelStyle: (any LabelStyle)?
    var toggleStyle: (any ToggleStyle)?
    var pickerKind = 0
    var controlSize = ControlSize.regular
    var hidesLabels = false
    var navigation: Navigation?
    var contentMargins = EdgeInsets()
    var hidesScrollBars = false
    var isInMenu = false
    var isInList = false
    var page: Page?
    var focus: Binding<Bool>?
    /// Dans une alerte ou un menu, un bouton ferme aussi la fenêtre.
    var afterButton: (() -> Void)?
    var submit: (() -> Void)?
}
public enum ScenePhase: Sendable { case background, inactive, active }
public enum ControlSize: Sendable { case mini, small, regular, large, extraLarge }
public enum DynamicTypeSize: Int, Comparable, CaseIterable, Sendable {
    case xSmall, small, medium, large, xLarge, xxLarge, xxxLarge, accessibility1, accessibility2, accessibility3, accessibility4, accessibility5
    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }
    public var isAccessibilitySize: Bool { self >= .accessibility1 }
    var scale: CGFloat { [0.82, 0.88, 0.94, 1, 1.12, 1.24, 1.35, 1.6, 1.9, 2.35, 2.75, 3.1][rawValue] }
}
@MainActor public struct DismissAction { let action: @MainActor () -> Void; nonisolated init(_ action: @escaping @MainActor () -> Void) { self.action = action }; public func callAsFunction() { action() } }
@MainActor public struct OpenURLAction { let action: @MainActor (URL) -> Void; nonisolated init(_ action: @escaping @MainActor (URL) -> Void) { self.action = action }; public func callAsFunction(_ url: URL) { action(url) } }

extension View {
    func touched(_ change: @escaping @MainActor (inout EnvironmentValues) -> Void) -> _Touched<Self> { _Touched(content: self, before: { change(&$1) }) }
    public func environment<V>(_ path: WritableKeyPath<EnvironmentValues, V>, _ value: V) -> some View { touched { $0[keyPath: path] = value } }
    public func environment<T: AnyObject & Observable>(_ object: T) -> some View { touched { $0.set(object) } }
}

/// Range une valeur dans l'environnement (`EntryMacros/Entry.swift`).
@attached(accessor) @attached(peer, names: prefixed(__Key_)) public macro Entry() = #externalMacro(module: "EntryMacros", type: "EntryMacro")
