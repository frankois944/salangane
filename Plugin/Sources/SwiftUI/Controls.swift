import CoreGraphics

// Buttons, toggles, pickers, sliders, fields.

public struct ButtonRole: Equatable, Sendable { let id: Int; public static let destructive = Self(id: 0), cancel = Self(id: 1) }
@MainActor public struct ButtonStyleConfiguration {
    public struct Label: View { let view: AnyView; public var body: some View { view } }
    public let role: ButtonRole?, label: Label, isPressed: Bool
}
@MainActor @preconcurrency public protocol ButtonStyle { associatedtype Body: View; typealias Configuration = ButtonStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }

public struct DefaultButtonStyle: ButtonStyle { public func makeBody(configuration: Configuration) -> some View { PlainLabel(configuration: configuration, isTinted: true) } }
public struct PlainButtonStyle: ButtonStyle { public func makeBody(configuration: Configuration) -> some View { PlainLabel(configuration: configuration, isTinted: false) } }
public struct GlassProminentButtonStyle: ButtonStyle { public func makeBody(configuration: Configuration) -> some View { CapsuleLabel(configuration: configuration, isProminent: true) } }
public struct BorderedButtonStyle: ButtonStyle { public func makeBody(configuration: Configuration) -> some View { CapsuleLabel(configuration: configuration, isProminent: false) } }
/// The sizes and the colors of an iPhone.
private struct CapsuleLabel: View {
    let configuration: ButtonStyleConfiguration, isProminent: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tint) private var tint
    @Environment(\.colorScheme) private var scheme
    @Environment(\.controlSize) private var size
    var body: some View {
        let isSmall = size == .mini || size == .small, isLarge = size == .large || size == .extraLarge
        configuration.label.touched { if isSmall, $0.font == nil { $0.font = .subheadline } }
            .foregroundStyle(ink).padding(.horizontal, isSmall ? 10 : isLarge ? 20 : 12).padding(.vertical, isSmall ? 5 : isLarge ? 15 : 7)
            .background(fill, in: .capsule).opacity(configuration.isPressed ? 0.7 : 1)
    }
    private var color: Color { configuration.role == .destructive ? .red : tint ?? .accentColor }
    private var ink: Color { !isEnabled ? .textOff : isProminent ? .white : color }
    /// Red letters because of the role stay on gray, those of a tint on a little of that tint.
    private var fill: Color {
        if !isEnabled { return .buttonFill }
        if isProminent { return color }
        return configuration.role == .destructive ? .buttonFill : tint?.tintFill(scheme) ?? .buttonFill
    }
}
private struct PlainLabel: View {
    let configuration: ButtonStyleConfiguration, isTinted: Bool
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tint) private var tint
    var body: some View {
        // Off, a plain button fades. The others turn gray, but a color written in the label stays.
        if isTinted {
            configuration.label.foregroundStyle(!isEnabled ? Color.tertiaryText : configuration.role == .destructive ? .red : tint ?? .accentColor).opacity(configuration.isPressed ? 0.5 : 1)
        } else { configuration.label.opacity(configuration.isPressed || !isEnabled ? 0.5 : 1) }
    }
}
extension ButtonStyle where Self == DefaultButtonStyle { public static var automatic: Self { Self() }; public static var borderless: Self { Self() } }
extension ButtonStyle where Self == PlainButtonStyle { public static var plain: Self { Self() } }
extension ButtonStyle where Self == BorderedButtonStyle { public static var bordered: Self { Self() } }
extension ButtonStyle where Self == GlassProminentButtonStyle { public static var glassProminent: Self { Self() }; public static var borderedProminent: Self { Self() } }
extension View {
    public func buttonStyle<S: ButtonStyle>(_ style: S) -> some View { touched { $0.buttonStyle = style } }
    public func labelStyle<S: LabelStyle>(_ style: S) -> some View { touched { $0.labelStyle = style } }
    public func toggleStyle<S: ToggleStyle>(_ style: S) -> some View { touched { $0.toggleStyle = style } }
    public func pickerStyle(_ style: PickerStyle) -> some View { touched { $0.pickerKind = style.kind } }
}
public struct PickerStyle: Sendable { let kind: Int; public static let automatic = Self(kind: 0), menu = Self(kind: 0), segmented = Self(kind: 1), inline = Self(kind: 2) }

/// The style comes from the environment; it can itself read the environment.
@MainActor private func styled<S>(_ style: S, _ node: Node) -> S { var style = style; Fields.of(S.self).install(&style, node, from: 100); return style }

public struct Button<Label: View>: Primitive {
    let role: ButtonRole?, action: @MainActor () -> Void, label: Label
    public init(role: ButtonRole? = nil, action: @escaping @MainActor () -> Void, @ViewBuilder label: () -> Label) { (self.role, self.action, self.label) = (role, action, label()) }
    public static func _update(_ node: Node, _ view: Self) {
        let box = node.box as? PressBox ?? PressBox(node), pressed = node.slot(0) { StateBox(false) }
        node.box = box
        pressed.node = node
        box.isButton = true
        box.isActive = node.env.isEnabled
        box.onPress = { pressed.value = $0 }
        let after = node.env.afterButton
        box.action = { _ in view.action(); after?() }
        node.refresh = { node in evaluate(node, view, pressed) }
        evaluate(node, view, pressed)
    }
    private static func evaluate(_ node: Node, _ view: Self, _ pressed: StateBox<Bool>) {
        let configuration = ButtonStyleConfiguration(role: view.role, label: .init(view: AnyView(view.label)), isPressed: pressed.value)
        func open<S: ButtonStyle>(_ style: S) { let style = styled(style, node); node.setChild(0, node.tracking { style.makeBody(configuration: configuration) }, key: ObjectIdentifier(S.self)) }
        let style: any ButtonStyle = node.env.buttonStyle ?? (node.env.isInMenu ? MenuRowStyle() : DefaultButtonStyle())
        open(style)
    }
}
extension Button where Label == Text {
    public init(_ title: LocalizedStringKey, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { Text(title) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { Text(title) } }
    @_disfavoredOverload public init(_ title: some StringProtocol, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { Text(title) } }
}
extension Button where Label == SwiftUI.Label<Text, Image> {
    public init(_ title: LocalizedStringKey, systemImage: String, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { SwiftUI.Label(title, systemImage: systemImage) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, systemImage: String, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { SwiftUI.Label(title, systemImage: systemImage) } }
    public init(_ title: LocalizedStringKey, image: ImageResource, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { SwiftUI.Label(title, image: image) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, image: ImageResource, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { SwiftUI.Label(title, image: image) } }
    @_disfavoredOverload public init(_ title: some StringProtocol, image: ImageResource, role: ButtonRole? = nil, action: @escaping @MainActor () -> Void) { self.init(role: role, action: action) { SwiftUI.Label(title, image: image) } }
}
private struct MenuRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 18)).foregroundStyle(configuration.role == .destructive ? Color.red : .primary).lineLimit(1)
            .padding(.horizontal, 18).frame(minWidth: 220, maxWidth: .infinity, minHeight: 46, alignment: .leading).background(Color.primary.opacity(configuration.isPressed ? 0.12 : 0))
    }
}

@MainActor public struct LabelStyleConfiguration {
    public struct Title: View { let view: AnyView; public var body: some View { view } }
    public struct Icon: View { let view: AnyView; public var body: some View { view } }
    public let title: Title, icon: Icon
}
@MainActor @preconcurrency public protocol LabelStyle { associatedtype Body: View; typealias Configuration = LabelStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
public struct TitleAndIconLabelStyle: LabelStyle { public func makeBody(configuration: Configuration) -> some View { HStack(alignment: .capitals, spacing: 8) { configuration.icon; configuration.title } } }
public struct TitleOnlyLabelStyle: LabelStyle { public func makeBody(configuration: Configuration) -> some View { configuration.title } }
public struct IconOnlyLabelStyle: LabelStyle { public func makeBody(configuration: Configuration) -> some View { configuration.icon } }
/// On a row of a list: a larger icon, in a column of its own, that does not make the row higher.
private struct RowLabelStyle: LabelStyle {
    @Environment(\.tint) private var tint
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .capitals, spacing: 16) {
            configuration.icon.touched { $0.font = ($0.font ?? .body).larger(by: 1.27) }.foregroundStyle(tint ?? .accentColor).frame(width: 24, height: 0)
            configuration.title
        }
    }
}
extension LabelStyle where Self == TitleAndIconLabelStyle { public static var titleAndIcon: Self { Self() }; public static var automatic: Self { Self() } }
extension LabelStyle where Self == TitleOnlyLabelStyle { public static var titleOnly: Self { Self() } }
extension LabelStyle where Self == IconOnlyLabelStyle { public static var iconOnly: Self { Self() } }
public struct Label<Title: View, Icon: View>: Primitive {
    let title: Title, icon: Icon
    public init(@ViewBuilder title: () -> Title, @ViewBuilder icon: () -> Icon) { (self.title, self.icon) = (title(), icon()) }
    public static func _update(_ node: Node, _ view: Self) {
        let configuration = LabelStyleConfiguration(title: .init(view: AnyView(view.title)), icon: .init(view: AnyView(view.icon)))
        func open<S: LabelStyle>(_ style: S) { let style = styled(style, node); node.setChild(0, style.makeBody(configuration: configuration), key: ObjectIdentifier(S.self)) }
        let style: any LabelStyle = node.env.labelStyle ?? (node.env.isInList ? RowLabelStyle() : TitleAndIconLabelStyle())
        open(style)
    }
}
extension Label where Title == Text, Icon == Image {
    public init(_ title: LocalizedStringKey, systemImage: String) { self.init { Text(title) } icon: { Image(systemName: systemImage) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, systemImage: String) { self.init { Text(title) } icon: { Image(systemName: systemImage) } }
    @_disfavoredOverload public init(_ title: some StringProtocol, systemImage: String) { self.init { Text(title) } icon: { Image(systemName: systemImage) } }
    public init(_ title: LocalizedStringKey, image name: String) { self.init { Text(title) } icon: { Image(name) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, image name: String) { self.init { Text(title) } icon: { Image(name) } }
    @_disfavoredOverload public init(_ title: some StringProtocol, image name: String) { self.init { Text(title) } icon: { Image(name) } }
    public init(_ title: LocalizedStringKey, image: ImageResource) { self.init { Text(title) } icon: { Image(image) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, image: ImageResource) { self.init { Text(title) } icon: { Image(image) } }
    @_disfavoredOverload public init(_ title: some StringProtocol, image: ImageResource) { self.init { Text(title) } icon: { Image(image) } }
}

@MainActor public struct ToggleStyleConfiguration {
    public struct Label: View { let view: AnyView; public var body: some View { view } }
    public let label: Label
    let binding: Binding<Bool>
    public var isOn: Bool { get { binding.wrappedValue } nonmutating set { binding.wrappedValue = newValue } }
}
@MainActor @preconcurrency public protocol ToggleStyle { associatedtype Body: View; typealias Configuration = ToggleStyleConfiguration; @ViewBuilder func makeBody(configuration: Configuration) -> Body }
extension ToggleStyle where Self == SwitchToggleStyle { public static var `switch`: Self { Self() }; public static var automatic: Self { Self() } }
public struct SwitchToggleStyle: ToggleStyle {
    public init() {}
    public func makeBody(configuration: Configuration) -> some View { SwitchView(configuration: configuration) }
}
private struct SwitchView: View {
    let configuration: ToggleStyleConfiguration
    @Environment(\.hidesLabels) private var hidesLabels
    @Environment(\.tint) private var tint
    @Environment(\.isInList) private var isInList
    var body: some View {
        HStack(spacing: 0) {
            if !hidesLabels { configuration.label; Spacer(minLength: 8) }
            // Apple draws it two points wider than the place it takes. On a row of a list, only the label gives the height.
            Button { withAnimation(.smooth(duration: 0.2)) { configuration.isOn.toggle() } } label: {
                Capsule().fill(configuration.isOn ? tint ?? .green : .switchOff).frame(width: 63, height: 28)
                    .overlay(alignment: .leading) { Capsule().fill(.white).frame(width: 37, height: 24).offset(x: configuration.isOn ? 24 : 2) }
                    .frame(width: 61, height: isInList ? 0 : nil, alignment: .leading)
            }.buttonStyle(.plain).boxed(ControlBox.self) { _ in }
        }
    }
}
public struct Toggle<Label: View>: Primitive {
    let isOn: Binding<Bool>, label: Label
    public init(isOn: Binding<Bool>, @ViewBuilder label: () -> Label) { (self.isOn, self.label) = (isOn, label()) }
    public static func _update(_ node: Node, _ view: Self) {
        node.refresh = { node in evaluate(node, view) }
        evaluate(node, view)
    }
    private static func evaluate(_ node: Node, _ view: Self) {
        let configuration = ToggleStyleConfiguration(label: .init(view: AnyView(view.label)), binding: view.isOn)
        func open<S: ToggleStyle>(_ style: S) { let style = styled(style, node); node.setChild(0, node.tracking { style.makeBody(configuration: configuration) }, key: ObjectIdentifier(S.self)) }
        let style: any ToggleStyle = node.env.toggleStyle ?? SwitchToggleStyle()
        open(style)
    }
}
extension Toggle where Label == Text { public init(_ title: LocalizedStringKey, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(title) } } }
extension Toggle where Label == Text { @_disfavoredOverload public init(_ title: LocalizedStringResource, isOn: Binding<Bool>) { self.init(isOn: isOn) { Text(title) } } }

// MARK: Choosing

/// The choices of a `Picker`: side by side, one below the other, or only the selected one.
final class ChoicesBox: Box {
    enum Look { case segments, rows, chosen }
    var look = Look.segments, selection: AnyHashable?, choose: ((AnyHashable) -> Void)?
    private func isChosen(_ box: Box) -> Bool { box.tag.map { same($0, selection) } ?? false }
    private func same(_ a: AnyHashable, _ b: AnyHashable?) -> Bool {
        guard let b else { return false }
        func open(_ v: AnyHashable) -> Any? { let m = Mirror(reflecting: v.base); return m.displayStyle == .optional ? m.children.first?.value : v.base }
        return a == b || (open(a) as? AnyHashable).flatMap { x in (open(b) as? AnyHashable).map { $0 == x } } ?? false
    }
    /// The chosen segment is written bolder.
    private func emphasize() {
        for kid in kids {
            let isStrong = look == .segments && isChosen(kid)
            func visit(_ node: Node) -> Bool {
                var hasChanged = false
                for child in node.children where visit(child) { hasChanged = true }
                if let text = node.box as? TextBox, text.isStrong != isStrong { (text.isStrong, hasChanged) = (isStrong, true) }
                if hasChanged { node.box?.forget() }
                return hasChanged
            }
            _ = visit(kid.node)
        }
    }
    private var shown: [Box] { look == .chosen ? Array((kids.filter(isChosen) + kids).prefix(1)) : kids }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        emphasize()
        let sizes = shown.map { $0.size(look == .chosen ? p : .unspecified) }, width = sizes.map(\.width).max() ?? 0, count = CGFloat(sizes.count)
        switch look {
        case .chosen: return sizes.first ?? .zero
        case .segments: let ideal = max(width + 18.33, 32) * count; return CGSize(width: p.width.map { $0 == .infinity ? 2000 : $0 } ?? ideal, height: 31)
        case .rows: return CGSize(width: max(width + 64, 220), height: 46 * count)
        }
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let kids = shown, count = CGFloat(max(kids.count, 1))
        for (index, kid) in kids.enumerated() {
            switch look {
            case .chosen: put(kid, .center, in: rect, p)
            case .segments: let cell = CGRect(x: rect.minX + rect.width / count * CGFloat(index), y: rect.minY, width: rect.width / count, height: rect.height); put(kid, .center, in: cell, ProposedViewSize(width: cell.width - 8, height: cell.height))
            case .rows: put(kid, .leading, in: CGRect(x: rect.minX + 46, y: rect.minY + 46 * CGFloat(index), width: rect.width - 60, height: 46), ProposedViewSize(width: rect.width - 60, height: 46))
            }
        }
    }
    override func draw(_ r: Renderer) {
        let kids = shown, count = CGFloat(max(kids.count, 1))
        // Apple draws them a point lower than the place they take.
        let bar = CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height + 1)
        if look == .segments { r.fill(Path(roundedRect: bar, cornerRadius: bar.height / 2), .color(Color.segmentsFill.resolved(in: env))) }
        for (index, kid) in kids.enumerated() where look != .chosen && isChosen(kid) {
            if look == .segments {
                let cell = CGRect(x: bar.minX + bar.width / count * CGFloat(index), y: bar.minY, width: bar.width / count, height: bar.height).insetBy(dx: 2, dy: 2)
                r.fill(Path(roundedRect: cell, cornerRadius: cell.height / 2), .color(Color.segment.resolved(in: env)))
            } else {
                let y = frame.minY + 46 * CGFloat(index) + 23
                var mark = Path()
                mark.addLines([CGPoint(x: frame.minX + 18, y: y), CGPoint(x: frame.minX + 24, y: y + 6), CGPoint(x: frame.minX + 34, y: y - 7)])
                r.stroke(mark, .color(Color.primary.resolved(in: env)), StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
            }
        }
        kids.forEach { $0.draw(r) }
    }
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        guard guide.isText, let box = shown.first else { return nil }
        let s = box.size(p)
        return box.guide(guide, s, p).map { $0 + (size.height - s.height) / 2 }
    }
    override func hit(_ p: CGPoint) -> Box? { look != .chosen && frame.contains(p) ? self : nil }
    func touch(_ p: CGPoint) {
        let kids = shown, index = look == .segments ? Int(p.x / max(frame.width, 1) * CGFloat(kids.count)) : Int(p.y / 46)
        if kids.indices.contains(index), let tag = kids[index].tag { choose?(tag) }
    }
}
public struct Picker<Label: View, Selection: Hashable, Content: View>: View {
    let label: Label, selection: Binding<Selection>, content: Content
    @Environment(\.pickerKind) private var kind
    @Environment(\.isInMenu) private var isInMenu
    @Environment(\.isInList) private var isInList
    @Environment(\.hidesLabels) private var hidesLabels
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.afterButton) private var afterButton
    @State private var isOpen = false
    public init(selection: Binding<Selection>, @ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { (self.selection, self.content, self.label) = (selection, content(), label()) }
    public var body: some View {
        if isInMenu { choices(.rows) { afterButton?() } } else if kind == 1 {
            // Segments keep their size, whatever the font around them.
            choices(.segments) {}.font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Color.primary).opacity(isEnabled ? 1 : 0.5)
        } else if isInList {
            HStack(spacing: 0) {
                if !hidesLabels { label; Spacer(minLength: 8) }
                Button { isOpen = true } label: { chosen.foregroundStyle(isEnabled ? Color.secondary : .tertiaryText) }.popover(isPresented: $isOpen) { rows }
            }
        } else { Button { isOpen = true } label: { chosen.padding(.horizontal, 12).padding(.vertical, 7) }.popover(isPresented: $isOpen) { rows } }
    }
    /// Its value keeps the font of the system, whatever the one around it.
    private var chosen: some View { HStack(spacing: 4) { choices(.chosen) {}.font(.body).lineLimit(1); Image(systemName: "chevron.up.chevron.down").font(.system(size: 14)).frame(height: 0).boxed(SignBox.self) { _ in } } }
    private var rows: some View { ScrollView { choices(.rows) { isOpen = false }.font(.system(size: 18)).foregroundStyle(Color.primary).padding(.vertical, 8) } }
    private func choices(_ look: ChoicesBox.Look, then done: @escaping @MainActor () -> Void) -> some View {
        let value = selection.wrappedValue
        return Holder<Content, ChoicesBox>(content: content) { box in
            (box.look, box.selection) = (look, AnyHashable(value))
            box.choose = { tag in
                if let new = tag.base as? Selection { selection.wrappedValue = new } else if let new = tag as? Selection { selection.wrappedValue = new }
                done()
            }
        }
        .boxed(PressBox.self) { press in press.isActive = look != .chosen; press.action = { [unowned press] p in (press.inner as? ChoicesBox)?.touch(p) } }
    }
}
extension Picker where Label == Text { public init(_ title: LocalizedStringKey, selection: Binding<Selection>, @ViewBuilder content: () -> Content) { self.init(selection: selection, content: content) { Text(title) } } }
extension Picker where Label == Text { @_disfavoredOverload public init(_ title: LocalizedStringResource, selection: Binding<Selection>, @ViewBuilder content: () -> Content) { self.init(selection: selection, content: content) { Text(title) } } }

public struct Menu<Label: View, Content: View>: View {
    let content: Content, label: Label
    @State private var isOpen = false
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { (self.content, self.label) = (content(), label()) }
    public var body: some View {
        Button { isOpen = true } label: { label }.background {
            Presented(content: Color.clear, kind: .menu, isPresented: isOpen, key: nil, close: { isOpen = false }, onDismiss: nil) {
                ScrollView { VStack(alignment: .leading, spacing: 0) { content }.padding(.vertical, 8) }.touched { $0.afterButton = { isOpen = false } }
            }
        }
    }
}

public struct Slider<Label: View>: View {
    let value: Binding<Double>, range: ClosedRange<Double>, step: Double?, label: Label
    @Environment(\.tint) private var tint
    public init<V: BinaryFloatingPoint>(value: Binding<V>, in range: ClosedRange<V> = 0...1, step: V? = nil, @ViewBuilder label: () -> Label) {
        (self.value, self.range, self.step, self.label) = (Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = V($0) }), Double(range.lowerBound)...Double(range.upperBound), step.map { Double($0) }, label())
    }
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.isInList) private var isInList
    @Environment(\.isInForm) private var isInForm
    /// In a list, but not in a form, it is as low as its row lets it be.
    private var height: CGFloat { isInList && !isInForm ? Card.lowest - 2 * Card.above : 31 }
    private static var thumb: CGSize { CGSize(width: 37, height: 24) }
    public var body: some View {
        GeometryReader { proxy in
            let width = max(proxy.size.width - Self.thumb.width, 1), share = (value.wrappedValue - range.lowerBound) / (range.upperBound - range.lowerBound)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.track).frame(height: 6)
                Capsule().fill(tint ?? .accentColor).frame(width: Self.thumb.width / 2 + width * share, height: 6)
                Capsule().fill(.white).frame(width: Self.thumb.width, height: Self.thumb.height).background { ThumbShadow(size: Self.thumb) }.offset(x: width * share, y: 0.4)
            }
            .frame(height: height).contentShape(.rect)
            .gesture(DragGesture(minimumDistance: 0).onChanged { drag in
                var new = range.lowerBound + min(max((drag.location.x - Self.thumb.width / 2) / width, 0), 1) * (range.upperBound - range.lowerBound)
                if let step { new = range.lowerBound + ((new - range.lowerBound) / step).rounded() * step }
                value.wrappedValue = new
            })
        }
        .frame(height: height).opacity(isEnabled ? 1 : 0.5).boxed(ControlBox.self) { _ in }
    }
}
/// The soft shadow around the thumb, white on white without it.
private struct ThumbShadow: View {
    let size: CGSize
    private static let reach: CGFloat = 12
    var body: some View {
        Canvas { pen, _ in
            pen.addFilter(.blur(radius: 4))
            pen.fill(Path(roundedRect: CGRect(x: Self.reach, y: Self.reach + 1, width: size.width, height: size.height), cornerRadius: size.height / 2), with: .color(.black.opacity(0.12)))
        }
        .frame(width: size.width + 2 * Self.reach, height: size.height + 2 * Self.reach)
    }
}
extension Slider where Label == EmptyView { public init<V: BinaryFloatingPoint>(value: Binding<V>, in range: ClosedRange<V> = 0...1, step: V? = nil) { self.init(value: value, in: range, step: step) { EmptyView() } } }

/// Its label chooses its own colors when it is off.
private struct StillButtonStyle: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.opacity(configuration.isPressed ? 0.5 : 1) } }
public struct Stepper<Label: View>: View {
    let value: Binding<Int>, range: ClosedRange<Int>, step: Int, label: Label
    @Environment(\.hidesLabels) private var hidesLabels
    @Environment(\.isInList) private var isInList
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.hasLiquidGlass) private var hasLiquidGlass
    public init(value: Binding<Int>, in range: ClosedRange<Int>, step: Int = 1, @ViewBuilder label: () -> Label) { (self.value, self.range, self.step, self.label) = (value, range, step, label()) }
    public var body: some View {
        HStack(spacing: 0) {
            if !hidesLabels { label; Spacer(minLength: 8) }
            HStack(spacing: 0) {
                part("minus", -step)
                (isBright ? Color.stepperDivider : .quaternaryText).frame(width: 1, height: 24)
                part("plus", step)
            }
            .background(Color.stepperFill, in: .capsule).opacity(isEnabled || hasLiquidGlass ? 1 : 0.5)
            // On a row of a list, only the label gives the height.
            .frame(height: isInList ? 0 : nil).boxed(ControlBox.self) { _ in }
        }
    }
    /// Off, its signs turn gray one by one. Before Liquid Glass, the whole control fades instead.
    private var isBright: Bool { isEnabled || !hasLiquidGlass }
    private func part(_ symbol: String, _ change: Int) -> some View {
        let canChange = range.contains(value.wrappedValue + change)
        return Button { value.wrappedValue = min(max(value.wrappedValue + change, range.lowerBound), range.upperBound) } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .medium)).foregroundStyle(isBright && canChange ? Color.primary : .stepperOff).frame(width: 46, height: 32)
        }
        .buttonStyle(StillButtonStyle()).disabled(!canChange)
    }
}

public struct ProgressView: View {
    @Environment(\.controlSize) private var size
    @Environment(\.tint) private var tint
    public init() {}
    public var body: some View {
        let side: CGFloat = size == .large || size == .extraLarge ? 37 : size == .regular ? 20 : 14, color = tint ?? .secondary
        TimelineView(.animation(minimumInterval: 1 / 12)) { context in
            Canvas { pen, size in
                let turn = Int(context.date.timeIntervalSinceReferenceDate * 10), r = size.width / 2
                for index in 0..<8 {
                    let angle = Double(index) / 8 * 2 * .pi
                    var line = Path()
                    line.move(to: CGPoint(x: r + cos(angle) * r * 0.5, y: r + sin(angle) * r * 0.5))
                    line.addLine(to: CGPoint(x: r + cos(angle) * r * 0.9, y: r + sin(angle) * r * 0.9))
                    pen.stroke(line, with: .color(color.opacity(1 - Double((turn - index) & 7) * 0.11)), style: StrokeStyle(lineWidth: r * 0.2, lineCap: .round))
                }
            }
            .frame(width: side, height: side)
        }
        .boxed(ControlBox.self) { _ in }
    }
}

// MARK: Typing

final class FieldBox: Box {
    static weak var current: FieldBox?
    var text: Binding<String>?, prompt = ""
    private var asked: (text: String, place: CGRect, ink: Color)?
    private var isFocused = false
    private var id: Int { ObjectIdentifier(node).hashValue }
    private var size: CGFloat { let font = env.font ?? .body; return font.size * (font.isScaled ? env.textScale : 1) }
    override func measure(_ p: ProposedViewSize) -> CGSize { CGSize(width: min(p.width ?? 200, 2000), height: max((size * 1.19336).rounded(.up), 22)) }
    /// Where the letters stand, on a whole dot of an iPhone.
    private var baseline: CGFloat { (size * 0.95215 * 3).rounded() / 3 + 1 }
    override func draw(_ r: Renderer) {
        let value = text?.wrappedValue ?? "", ink = (env.foreground?.color ?? .primary).resolved(in: env), faded = Color.tertiaryText.resolved(in: env)
        if isFocused {
            // The system does the writing itself, right on top.
            let rect = globalFrame
            if asked == nil || asked! != (value, rect, ink) { asked = (value, rect, ink); Platform.shared.editText(id, value, prompt, rect, size, ink.argb, faded.argb) }
            return
        }
        var env = env
        env.foreground = Foreground(style: value.isEmpty ? faded : ink)
        let measure = TextCache.measure(TextCache.Key(runs: Text(plain: value.isEmpty ? prompt : value).resolved(env), width: frame.width, lines: 1, alignment: 0))
        r.text(measure.id, frame.minX, frame.minY + baseline - measure.firstBaseline, opacity: 1)
    }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? { guide.isText ? baseline : nil }
    func focus() { if !isFocused { FieldBox.current?.resign(); FieldBox.current = self; isFocused = true; asked = nil; env.focus?.wrappedValue = true; node.host.repaint() } }
    func resign() {
        guard isFocused else { return }
        isFocused = false
        if FieldBox.current === self { FieldBox.current = nil }
        Platform.shared.stopEditing(id)
        env.focus?.wrappedValue = false
        node.host.repaint()
    }
    func follow() {
        guard let wanted = env.focus?.wrappedValue, wanted != isFocused else { return }
        node.host.later { [weak self] in guard let self, !self.node.isGone else { return }; wanted ? self.focus() : self.resign() }
    }
    fileprivate func write(_ value: String) { asked?.text = value; if text?.wrappedValue != value { text?.wrappedValue = value } }
    fileprivate func submit() { env.submit?(); resign() }
}
extension Host {
    /// What is typed in the system's field.
    public func typed(_ text: String) { FieldBox.current?.write(text); wake() }
    public func submitted() { FieldBox.current?.submit(); wake() }
    /// The system's back button. False if there is nothing to close.
    public func goBack() -> Bool {
        if let field = FieldBox.current { field.resign(); return true }
        func pop(_ node: Node) -> Bool {
            if let nav = (node.box as? NavigationBox)?.navigation, node.isVisible, !nav.path.isEmpty { nav.pop(); return true }
            return node.children.reversed().contains { !$0.isDetached && pop($0) }
        }
        let top = layers.last
        if pop(top?.node ?? root) { return true }
        guard let top else { return false }
        if top.kind != .alert { top.dismiss(); wake() }
        return true
    }
}
public struct TextField: Primitive {
    let prompt: String, text: Binding<String>
    public init(_ title: LocalizedStringKey, text: Binding<String>, prompt: Text? = nil, axis: Axis = .horizontal) { self.prompt = prompt?.plain ?? title.text(); self.text = text }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, text: Binding<String>, prompt: Text? = nil, axis: Axis = .horizontal) { self.prompt = prompt?.plain ?? String(localized: title); self.text = text }
    @_disfavoredOverload public init(_ title: some StringProtocol, text: Binding<String>, prompt: Text? = nil, axis: Axis = .horizontal) { self.prompt = prompt?.plain ?? String(title); self.text = text }
    public static func _update(_ node: Node, _ view: Self) {
        let box: FieldBox
        if let known = node.box as? FieldBox { box = known } else { box = FieldBox(node); node.onRemove.append { [weak box] in box?.resign() } }
        node.box = box
        (box.text, box.prompt) = (view.text, view.prompt)
        _ = node.tracking { view.text.wrappedValue }
        node.refresh = { [unowned box] node in _ = node.tracking { view.text.wrappedValue }; box.node.host.repaint() }
        box.follow()
    }
}

public struct LabeledContent<Label: View, Content: View>: View {
    let content: Content, label: Label
    public init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) { (self.content, self.label) = (content(), label()) }
    public var body: some View { HStack { label; Spacer(minLength: 8); content.foregroundStyle(.secondary) } }
}
/// Nothing is read aloud on Android yet.
public enum AccessibilityNotification { public struct Announcement { public init(_ text: String) {}; public func post() {} } }
@freestanding(declaration) public macro Preview(_ name: String? = nil, body: @escaping @MainActor () -> any View) = #externalMacro(module: "EntryMacros", type: "PreviewMacro")
