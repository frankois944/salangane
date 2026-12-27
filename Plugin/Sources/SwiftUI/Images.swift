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

/// It takes the place Apple gives it, and our drawing covers what Apple's covers.
final class SymbolBox: Box {
    var name = "", isResizable = false
    private var share: CGFloat { let font = env.font ?? .body; return font.size * (font.isScaled ? env.textScale : 1) / 100 }
    /// To the dots of an iPhone, as Apple rounds nearly all of them.
    private var side: CGSize { let size = Symbols.size(name); return CGSize(width: ((size.width * share + 0.15) * 3).rounded() / 3, height: baseline + (((size.height - size.baseline) * share - 0.25) * 3).rounded(.up) / 3) }
    private var baseline: CGFloat { ((Symbols.size(name).baseline * share - 0.15) * 3).rounded(.up) / 3 }
    /// The strokes follow the weight of the text; the filled parts have only one.
    private var boldness: CGFloat { let weight = CGFloat((env.font ?? .body).weightNumber); return weight == 0 ? 1 : 1 + (weight - 400) / 570 }
    override func measure(_ p: ProposedViewSize) -> CGSize {
        let ink = Symbols.size(name).ink
        return isResizable ? p.replacingUnspecifiedDimensions(by: CGSize(width: ink.width * share, height: ink.height * share)) : side
    }
    override func draw(_ r: Renderer) {
        let size = Symbols.size(name), from = Symbols.extent(name)
        // Resizable, it fills all its place, without margins.
        let to = isResizable ? frame : CGRect(x: frame.midX + (size.ink.minX - size.width / 2) * share, y: frame.minY + baseline + (size.ink.minY - size.baseline) * share, width: size.ink.width * share, height: size.ink.height * share)
        guard to.width > 0, to.height > 0 else { return }
        let a = to.width / from.width, d = to.height / from.height, fit = CGAffineTransform(a: a, d: d, tx: to.minX - from.minX * a, ty: to.minY - from.minY * d)
        let paint = (env.foreground?.style ?? Color.primary)._paint(env, frame).paint
        for part in Symbols.parts(name) {
            let path = part.path.applying(fit)
            if let width = part.width { r.stroke(path, paint, StrokeStyle(lineWidth: width * min(a, d) * boldness, lineCap: .round, lineJoin: .round)) } else { r.fill(path, paint, evenOdd: true) }
        }
    }
    override func measure(_ guide: Guide, _ size: CGSize, _ p: ProposedViewSize) -> CGFloat? {
        guide.isText && !isResizable ? baseline - (guide == Guide(.capitals) ? Font.middle(100 * share) : 0) : nil
    }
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
    override func hit(_ p: CGPoint) -> Box? { frame.contains(p) ? self : nil }
}
