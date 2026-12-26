import CoreGraphics

// Symbols, redrawn here (`Symbols.swift`), and the images of the app's asset catalogs, which the build turns into Android resources.

/// The name of an image of a catalog, checked by the compiler: the build writes one for each (`Plugin/AddOverrides`).
public struct ImageResource: Hashable, Sendable {
    let name: String
    public init(name: String, bundle: AppBundle) { self.name = name }
}

public struct Image: Primitive, Equatable, Sendable {
    enum Source: Equatable, Sendable { case symbol(String), resource(String) }
    public enum Scale: Sendable { case small, medium, large }
    public enum TemplateRenderingMode: Sendable { case template, original }
    let source: Source
    var isResizable = false
    var mode: TemplateRenderingMode?

    public init(systemName: String) { source = .symbol(systemName) }
    public init(_ name: String, bundle: AppBundle? = nil) { source = .resource(name) }
    public init(_ name: String, bundle: AppBundle? = nil, label: Text) { self.init(name) }
    public init(decorative name: String, bundle: AppBundle? = nil) { self.init(name) }
    public init(_ resource: ImageResource) { self.init(resource.name) }

    public func resizable() -> Image { var image = self; image.isResizable = true; return image }
    /// `.template`: only its shape counts, filled with the color of the text around it. Without a choice, the catalog decides.
    public func renderingMode(_ mode: TemplateRenderingMode?) -> Image { var image = self; image.mode = mode; return image }

    public static func _update(_ node: Node, _ view: Self) {
        switch view.source {
        case .symbol(let name): let box = node.box as? SymbolBox ?? SymbolBox(node); (box.name, box.isResizable, node.box) = (name, view.isResizable, box)
        case .resource(let name): let box = node.box as? ImageBox ?? ImageBox(node); (box.name, box.isResizable, box.mode, node.box) = (name, view.isResizable, view.mode, box)
        }
    }
}

final class SymbolBox: Box {
    var name = "", isResizable = false
    private var font: Font { env.font ?? .body }
    private var side: CGFloat { (font.size * (font.isScaled ? env.textScale : 1) * 1.22).rounded() }
    override func measure(_ p: ProposedViewSize) -> CGSize { isResizable ? p.replacingUnspecifiedDimensions(by: CGSize(width: side, height: side)) : CGSize(width: side, height: side) }
    override func draw(_ r: Renderer) {
        let side = min(frame.width, frame.height), rect = CGRect(x: frame.midX - side / 2, y: frame.midY - side / 2, width: side, height: side)
        let paint = (env.foreground?.style ?? Color.primary)._paint(env, rect).paint
        r.save()
        r.matrix(CGAffineTransform(a: side / 24, d: side / 24, tx: rect.minX, ty: rect.minY))
        for part in Symbols.parts(name) { if let width = part.width { r.stroke(part.path, paint, StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round)) } else { r.fill(part.path, paint, evenOdd: true) } }
        r.restore()
    }
    /// A symbol sits on the baseline of the neighboring text, slightly below.
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat { guide.id > 2 ? size.height * 0.8 : size.height * guide.part }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
}

/// An image of a catalog. Its light and its dark version can have another size: the theme around it chooses.
final class ImageBox: Box {
    var name = "", isResizable = false, mode: Image.TemplateRenderingMode?
    /// Without an image of this name, nothing is drawn, and it takes no space.
    private var found: Platform.ImageMeasure? { Platform.shared.image(name, isDark: env.colorScheme == .dark) }
    private var ideal: CGSize { found.map { CGSize(width: $0.width, height: $0.height) } ?? .zero }
    override func measure(_ p: ProposedViewSize) -> CGSize { isResizable ? p.replacingUnspecifiedDimensions(by: ideal) : ideal }
    override func draw(_ r: Renderer) {
        guard let found, frame.width > 0, frame.height > 0 else { return }
        let isTemplate = mode.map { $0 == .template } ?? found.isTemplate
        r.image(found.id, frame, isTemplate ? (env.foreground?.style ?? Color.primary)._paint(env, frame).paint : nil)
    }
    /// It stands on the baseline of the neighboring text.
    override func line(_ guide: VerticalAlignment, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat { guide.id > 2 ? size.height : size.height * guide.part }
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
}
