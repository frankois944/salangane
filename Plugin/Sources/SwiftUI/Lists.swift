import CoreGraphics

// Lists, in the iPad's "inset grouped" style: rows on a card with rounded corners, separated by a line.
// Every row is built in advance: for thousands of rows, this would be too slow.

/// Rows placed one below the other on the same card.
@MainActor private struct Card {
    static let side: CGFloat = 18, above: CGFloat = 10, lowest: CGFloat = 52
    let rows: [Box]
    private func ask(_ width: CGFloat) -> ProposedViewSize { ProposedViewSize(width: max(width - 2 * Self.side, 0), height: nil) }
    private func height(_ row: Box, _ width: CGFloat) -> CGFloat { max(row.size(ask(width)).height + 2 * Self.above, Self.lowest) }
    func height(_ width: CGFloat) -> CGFloat { rows.reduce(0) { $0 + height($1, width) } }
    func place(_ box: Box, at y: CGFloat, _ rect: CGRect) {
        var top = y
        for row in rows {
            let height = height(row, rect.width)
            box.put(row, .leading, in: CGRect(x: rect.minX + Self.side, y: top, width: rect.width - 2 * Self.side, height: height), ask(rect.width))
            Self.button(row)?.reach = CGRect(x: rect.minX, y: top, width: rect.width, height: height)
            top += height
        }
    }
    /// The button the row is made of, under its padding and frames.
    private static func button(_ row: Box) -> PressBox? {
        var box: Box? = row
        while let current = box { if let press = current as? PressBox, press.isButton { return press }; box = (current as? Wrap)?.inner }
        return nil
    }
    func draw(_ r: Renderer, _ env: EnvironmentValues, _ rect: CGRect) {
        guard !rows.isEmpty else { return }
        r.fill(Path(roundedRect: rect, cornerRadius: min(26, rect.height / 2)), .color(env.colorScheme == .dark ? Color(red: 0.11, green: 0.11, blue: 0.12) : .white))
        var top = rect.minY
        for (index, row) in rows.enumerated() {
            if index > 0 { r.fill(Path(CGRect(x: rect.minX + Self.side, y: top, width: rect.width - 2 * Self.side, height: 0.5)), .color(Color.primary.resolved(in: env).opacity(0.2))) }
            row.draw(r)
            top += height(row, rect.width)
        }
    }
}

final class SectionBox: Box {
    fileprivate var header: [Box] { node.children[0].items }
    fileprivate var footer: [Box] { node.children[2].items }
    private var card: Card { Card(rows: node.children[1].items) }
    private func note(_ boxes: [Box], _ width: CGFloat) -> CGFloat { boxes.reduce(0) { $0 + $1.size(ProposedViewSize(width: width - 2 * Card.side, height: nil)).height } + (boxes.isEmpty ? 0 : 8) }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let width = p.width ?? 320
        return CGSize(width: width, height: note(header, width) + card.height(width) + note(footer, width))
    }
    private func write(_ boxes: [Box], at y: CGFloat, _ rect: CGRect) {
        var top = y
        let ask = ProposedViewSize(width: rect.width - 2 * Card.side, height: nil)
        for box in boxes { let size = box.size(ask); box.arrange(in: CGRect(origin: CGPoint(x: rect.minX + Card.side, y: top), size: size), ask); top += size.height }
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        write(header, at: rect.minY, rect)
        let top = rect.minY + note(header, rect.width)
        card.place(self, at: top, rect)
        write(footer, at: top + card.height(rect.width) + 8, rect)
    }
    override func draw(_ r: Renderer) {
        header.forEach { $0.draw(r) }
        card.draw(r, env, CGRect(x: frame.minX, y: frame.minY + note(header, frame.width), width: frame.width, height: card.height(frame.width)))
        footer.forEach { $0.draw(r) }
    }
}

/// Rows written outside a section share a card with their neighbors.
final class ListBox: Box {
    private static let gap: CGFloat = 28
    private enum Part { case section(Box), rows([Box]) }
    private var parts: [Part] {
        var parts: [Part] = []
        for kid in kids {
            if kid is SectionBox { parts.append(.section(kid)) } else if case .rows(let rows) = parts.last { parts[parts.count - 1] = .rows(rows + [kid]) } else { parts.append(.rows([kid])) }
        }
        return parts
    }
    private func height(_ part: Part, _ width: CGFloat) -> CGFloat {
        switch part { case .section(let box): box.size(ProposedViewSize(width: width, height: nil)).height; case .rows(let rows): Card(rows: rows).height(width) }
    }
    private func each(_ width: CGFloat, _ body: (Part, _ top: CGFloat, _ height: CGFloat) -> Void) {
        var top: CGFloat = 0
        for part in parts { let height = height(part, width); body(part, top, height); top += height + Self.gap }
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let width = p.width ?? 320, parts = parts
        return CGSize(width: width, height: parts.reduce(0) { $0 + height($1, width) } + Self.gap * CGFloat(max(parts.count - 1, 0)))
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        each(rect.width) { part, top, height in
            let place = CGRect(x: rect.minX, y: rect.minY + top, width: rect.width, height: height)
            switch part { case .section(let box): box.arrange(in: place, ProposedViewSize(width: rect.width, height: nil)); case .rows(let rows): Card(rows: rows).place(self, at: place.minY, place) }
        }
    }
    override func draw(_ r: Renderer) {
        each(frame.width) { part, top, height in
            switch part { case .section(let box): box.draw(r); case .rows(let rows): Card(rows: rows).draw(r, env, CGRect(x: frame.minX, y: frame.minY + top, width: frame.width, height: height)) }
        }
    }
}

public struct Section<Parent: View, Content: View, Footer: View>: Primitive {
    let header: Parent, content: Content, footer: Footer
    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) { (self.content, self.header, self.footer) = (content(), header(), footer()) }
    public static func _update(_ node: Node, _ view: Self) {
        node.box = node.box as? SectionBox ?? SectionBox(node)
        var env = node.env
        (env.font, env.foreground) = (.system(.headline), Foreground(style: Color.secondary))
        node.setChild(0, view.header, env)
        node.setChild(1, view.content)
        env.font = .footnote
        node.setChild(2, view.footer, env)
    }
}
extension Section where Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent) { self.init(content: content, header: header) { EmptyView() } }
}
extension Section where Parent == EmptyView {
    public init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) { self.init(content: content, header: { EmptyView() }, footer: footer) }
}
extension Section where Parent == EmptyView, Footer == EmptyView {
    public init(@ViewBuilder content: () -> Content) { self.init(content: content, header: { EmptyView() }, footer: { EmptyView() }) }
}
extension Section where Parent == Text, Footer == EmptyView {
    public init(_ title: LocalizedStringKey, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
    @_disfavoredOverload public init(_ title: LocalizedStringResource, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
    @_disfavoredOverload public init(_ title: some StringProtocol, @ViewBuilder content: () -> Content) { self.init(content: content) { Text(title) } }
}

/// A list to read and touch: no selection, no row swiping, no reordering.
public struct List<Content: View>: View {
    let content: Content
    @Environment(\.colorScheme) private var scheme
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        ScrollView {
            Holder<Content, ListBox>(content: content) { _ in }.touched { $0.isInList = true }.padding(20)
        }
        .background(scheme == .dark ? Color.black : Color(red: 0.95, green: 0.95, blue: 0.97))
    }
}
extension List {
    public init<Data: RandomAccessCollection, ID: Hashable, Row: View>(_ data: Data, id: KeyPath<Data.Element, ID>, @ViewBuilder rowContent: @escaping (Data.Element) -> Row) where Content == ForEach<Data, ID, Row> {
        self.init { ForEach(data, id: id, content: rowContent) }
    }
    public init<Data: RandomAccessCollection, Row: View>(_ data: Data, @ViewBuilder rowContent: @escaping (Data.Element) -> Row) where Data.Element: Identifiable, Content == ForEach<Data, Data.Element.ID, Row> {
        self.init { ForEach(data, content: rowContent) }
    }
}
public typealias Form = List
