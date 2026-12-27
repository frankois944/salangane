import CoreGraphics

// Lists, in the iPad's "inset grouped" style: rows on a card with rounded corners, separated by a line.
// Every row is built in advance: for thousands of rows, this would be too slow.

/// Rows placed one below the other on the same card.
@MainActor struct Card {
    static let side: CGFloat = 20, above: CGFloat = 15, lowest: CGFloat = 52
    let rows: [Box]
    private func ask(_ width: CGFloat) -> ProposedViewSize { ProposedViewSize(width: max(width - 2 * Self.side, 0), height: nil) }
    private func height(_ row: Box, _ width: CGFloat) -> CGFloat { max(row.size(ask(width)).height + 2 * Self.above, Self.lowest) }
    func height(_ width: CGFloat) -> CGFloat { rows.reduce(0) { $0 + height($1, width) } }
    func place(_ box: Box, at y: CGFloat, _ rect: CGRect) {
        var top = y
        for row in rows {
            let height = height(row, rect.width)
            // What has no height of its own takes the one of the row.
            box.put(row, .leading, in: CGRect(x: rect.minX + Self.side, y: top, width: rect.width - 2 * Self.side, height: height), ProposedViewSize(width: ask(rect.width).width, height: height - 2 * Self.above))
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
    private static func text(_ box: Box) -> TextBox? {
        if let text = box as? TextBox { return text }
        // Segments are a single block, which leaves the line where it is.
        if let choices = box as? ChoicesBox, choices.look == .segments { return nil }
        for kid in box.kids { if let text = text(kid) { return text } }
        return nil
    }
    func draw(_ r: Renderer, _ env: EnvironmentValues, _ rect: CGRect) {
        guard !rows.isEmpty else { return }
        r.fill(Path(roundedRect: rect, cornerRadius: min(26, rect.height / 2)), .color(Color.card.resolved(in: env)))
        var top = rect.minY
        for (index, row) in rows.enumerated() {
            row.draw(r)
            top += height(row, rect.width)
            guard index < rows.count - 1 else { continue }
            // The line starts where the first text of the row does: an icon stays out of it.
            let left = Self.text(row)?.frame.minX ?? rect.minX + Self.side
            r.fill(Path(CGRect(x: left, y: top - 1, width: rect.maxX - Self.side - left, height: 1)), .color(Color.rowDivider.resolved(in: env)))
        }
    }
}

final class SectionBox: Box {
    private static let underHeader: CGFloat = 10, aboveFooter: CGFloat = 8
    fileprivate var header: [Box] { node.children[0].items }
    fileprivate var footer: [Box] { node.children[2].items }
    private var card: Card { Card(rows: node.children[1].items) }
    private func note(_ boxes: [Box], _ width: CGFloat, _ gap: CGFloat) -> CGFloat { boxes.reduce(0) { $0 + $1.size(ProposedViewSize(width: width - 2 * Card.side, height: nil)).height } + (boxes.isEmpty ? 0 : gap) }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let width = p.width ?? 320
        return CGSize(width: width, height: note(header, width, Self.underHeader) + card.height(width) + note(footer, width, Self.aboveFooter))
    }
    private func write(_ boxes: [Box], at y: CGFloat, _ rect: CGRect) {
        var top = y
        let ask = ProposedViewSize(width: rect.width - 2 * Card.side, height: nil)
        for box in boxes { let size = box.size(ask); box.arrange(in: CGRect(origin: CGPoint(x: rect.minX + Card.side, y: top), size: size), ask); top += size.height }
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        write(header, at: rect.minY, rect)
        let top = rect.minY + note(header, rect.width, Self.underHeader)
        card.place(self, at: top, rect)
        write(footer, at: top + card.height(rect.width) + Self.aboveFooter, rect)
    }
    override func draw(_ r: Renderer) {
        header.forEach { $0.draw(r) }
        card.draw(r, env, CGRect(x: frame.minX, y: frame.minY + note(header, frame.width, Self.underHeader), width: frame.width, height: card.height(frame.width)))
        footer.forEach { $0.draw(r) }
    }
}

/// Rows written outside a section share a card with their neighbors.
final class ListBox: Box {
    /// Between two cards, the texts above and below them come closer.
    private static func gap(_ before: Part?, _ next: Part) -> CGFloat {
        var hasFooter = false, hasHeader = false
        if case .section(let box as SectionBox)? = before { hasFooter = !box.footer.isEmpty }
        if case .section(let box as SectionBox) = next { hasHeader = !box.header.isEmpty }
        if before == nil { return hasHeader ? 10 : 35 }
        return hasFooter ? (hasHeader ? 16 : 23.67) : hasHeader ? 27.67 : 35
    }
    private static let under: CGFloat = 20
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
    @discardableResult private func each(_ width: CGFloat, _ body: (Part, _ top: CGFloat, _ height: CGFloat) -> Void = { _, _, _ in }) -> CGFloat {
        var bottom: CGFloat = 0, last: Part?
        for part in parts { let height = height(part, width), top = bottom + Self.gap(last, part); body(part, top, height); (bottom, last) = (top + height, part) }
        return bottom
    }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let width = p.width ?? 320
        return CGSize(width: width, height: each(width) + Self.under)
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

/// Cards stay 16 points away from the edges of the page, or of the sheet: a list that is already further takes its whole width.
private final class ListMarginBox: Wrap {
    private var page: CGRect {
        var node = self.node.parent
        while let current = node {
            if let box = current.box as? NavigationBox { return box.frame }
            if let box = current.box as? LayerBox, box.layer?.kind == .sheet { return box.frame }
            if current.isDetached { break }
            node = current.parent
        }
        return CGRect(origin: .zero, size: self.node.host.size)
    }
    override func place(in rect: CGRect, _ p: ProposedViewSize) {
        let page = page
        if let scroll = inner as? ScrollBox { scroll.cardMargins = (max(16 - (rect.minX - page.minX), 0), max(16 - (page.maxX - rect.maxX), 0)) }
        super.place(in: rect, p)
    }
}
public struct Section<Parent: View, Content: View, Footer: View>: Primitive {
    let header: Parent, content: Content, footer: Footer
    public init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Parent, @ViewBuilder footer: () -> Footer) { (self.content, self.header, self.footer) = (content(), header(), footer()) }
    public static func _update(_ node: Node, _ view: Self) {
        node.box = node.box as? SectionBox ?? SectionBox(node)
        var env = node.env
        // A font chosen around the list wins over the usual ones.
        let font = env.font
        (env.font, env.foreground) = (font ?? .headline, Foreground(style: Color.secondary))
        node.setChild(0, view.header, env)
        node.setChild(1, view.content)
        env.font = font ?? .footnote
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
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View {
        ScrollView { Holder<Content, ListBox>(content: content) { _ in }.touched { $0.isInList = true } }.boxed(ListMarginBox.self) { _ in }.background(Color.listBackground)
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
/// The same cards, for controls.
public struct Form<Content: View>: View {
    let content: Content
    public init(@ViewBuilder content: () -> Content) { self.content = content() }
    public var body: some View { List { content }.touched { $0.isInForm = true } }
}
