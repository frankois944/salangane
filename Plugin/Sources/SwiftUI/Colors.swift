import CoreGraphics

public enum ColorScheme: CaseIterable, Sendable { case light, dark }

public struct Color: Hashable, Sendable {
    var red, green, blue, alpha: Double
    /// What it becomes in dark mode, for the colors of the system.
    private var dark: Shade?
    private struct Shade: Hashable, Sendable { let red, green, blue: Double }
    /// `.accentColor`: it depends on where it is.
    private var isAccent = false

    public enum RGBColorSpace: Sendable { case sRGB, displayP3, sRGBLinear }
    public init(_ space: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) { (self.red, self.green, self.blue, alpha) = (red, green, blue, opacity) }
    public init(_ space: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) { self.init(red: white, green: white, blue: white, opacity: opacity) }
    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        let h = (hue - hue.rounded(.down)) * 6, i = Int(h), f = h - Double(i), p = brightness * (1 - saturation), q = brightness * (1 - saturation * f), t = brightness * (1 - saturation * (1 - f))
        let (r, g, b) = [(brightness, t, p), (q, brightness, p), (p, brightness, t), (p, q, brightness), (t, p, brightness), (brightness, p, q)][i % 6]
        self.init(red: r, green: g, blue: b, opacity: opacity)
    }

    /// Apple's since iOS 26, in light mode then in dark mode.
    private nonisolated static func system(_ light: (Double, Double, Double), dark: (Double, Double, Double)) -> Color {
        var color = Color(red: light.0 / 255, green: light.1 / 255, blue: light.2 / 255)
        color.dark = Shade(red: dark.0 / 255, green: dark.1 / 255, blue: dark.2 / 255)
        return color
    }
    public static let clear = Color(white: 0, opacity: 0), black = Color(white: 0), white = Color(white: 1), gray = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)
    public static let red = system((255, 56, 60), dark: (255, 66, 69)), orange = system((255, 141, 40), dark: (255, 146, 48)), yellow = system((255, 204, 0), dark: (255, 214, 0))
    public static let green = system((52, 199, 89), dark: (48, 209, 88)), blue = system((0, 136, 255), dark: (0, 145, 255)), purple = system((203, 48, 224), dark: (219, 52, 242))
    public static let brown = system((172, 127, 94), dark: (183, 138, 102)), pink = system((255, 45, 85), dark: (255, 55, 95))
    public static let primary = system((0, 0, 0), dark: (255, 255, 255)), secondary = primary.opacity(0.6)
    public static let accentColor = { var color = blue; color.isAccent = true; return color }()

    public func opacity(_ opacity: Double) -> Color { var color = self; color.alpha *= opacity; return color }
    public func mix(with other: Color, by fraction: Double) -> Color {
        let t = min(max(fraction, 0), 1)
        func between(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        var color = Color(red: between(red, other.red), green: between(green, other.green), blue: between(blue, other.blue), opacity: between(alpha, other.alpha))
        if dark != nil || other.dark != nil {
            let a = shade(.dark), b = other.shade(.dark)
            color.dark = Shade(red: between(a.red, b.red), green: between(a.green, b.green), blue: between(a.blue, b.blue))
        }
        return color
    }
    private func shade(_ scheme: ColorScheme) -> Shade { scheme == .dark ? dark ?? shade(.light) : Shade(red: red, green: green, blue: blue) }
    /// The color to draw, in the theme of the place it is in.
    func resolved(in env: EnvironmentValues) -> Color {
        if isAccent, let tint = env.tint, !tint.isAccent { return tint.opacity(alpha).resolved(in: env) }
        let shade = shade(env.colorScheme)
        return Color(red: shade.red, green: shade.green, blue: shade.blue, opacity: alpha)
    }
    public func resolve(in environment: EnvironmentValues) -> Resolved {
        let color = resolved(in: environment)
        return Resolved(red: Float(color.red), green: Float(color.green), blue: Float(color.blue), opacity: Float(color.alpha))
    }
    /// The numbers of a color, once its theme is known.
    public struct Resolved: Hashable, Sendable {
        public var red, green, blue, opacity: Float
        public init(red: Float, green: Float, blue: Float, opacity: Float = 1) { (self.red, self.green, self.blue, self.opacity) = (red, green, blue, opacity) }
    }
    var argb: Int32 {
        func byte(_ v: Double) -> UInt32 { UInt32((min(max(v, 0), 1) * 255).rounded()) }
        return Int32(bitPattern: byte(alpha) << 24 | byte(red) << 16 | byte(green) << 8 | byte(blue))
    }
}

public struct Gradient: Equatable, Sendable {
    public struct Stop: Equatable, Sendable {
        public var color: Color, location: CGFloat
        public init(color: Color, location: CGFloat) { (self.color, self.location) = (color, location) }
    }
    public var stops: [Stop]
    public init(stops: [Stop]) { self.stops = stops }
    func resolved(in env: EnvironmentValues) -> Gradient { Gradient(stops: stops.map { Stop(color: $0.color.resolved(in: env), location: $0.location) }) }
    public init(colors: [Color]) { stops = colors.enumerated().map { Stop(color: $1, location: colors.count > 1 ? CGFloat($0) / CGFloat(colors.count - 1) : 0) } }
}

/// What it takes to fill a shape, once its place is known.
enum Paint: Sendable {
    case color(Color)
    case linear(Gradient, CGPoint, CGPoint)
    case radial(Gradient, CGPoint, CGFloat)
}

public protocol ShapeStyle: Sendable { func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint }
public struct _Paint: Sendable { let paint: Paint }

extension Color: ShapeStyle { public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { _Paint(paint: .color(resolved(in: env))) } }
public struct AnyShapeStyle: ShapeStyle {
    let style: any ShapeStyle
    public init(_ style: some ShapeStyle) { self.style = style }
    public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { style._paint(env, rect) }
}
public struct LinearGradient: ShapeStyle {
    let gradient: Gradient, startPoint, endPoint: UnitPoint
    public init(gradient: Gradient, startPoint: UnitPoint, endPoint: UnitPoint) { (self.gradient, self.startPoint, self.endPoint) = (gradient, startPoint, endPoint) }
    public init(colors: [Color], startPoint: UnitPoint, endPoint: UnitPoint) { self.init(gradient: Gradient(colors: colors), startPoint: startPoint, endPoint: endPoint) }
    public func _paint(_ env: EnvironmentValues, _ r: CGRect) -> _Paint {
        _Paint(paint: .linear(gradient.resolved(in: env), CGPoint(x: r.minX + r.width * startPoint.x, y: r.minY + r.height * startPoint.y), CGPoint(x: r.minX + r.width * endPoint.x, y: r.minY + r.height * endPoint.y)))
    }
}
public struct HierarchicalShapeStyle: ShapeStyle {
    let opacity: Double
    public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { _Paint(paint: .color((env.foreground?.color ?? .primary).resolved(in: env).opacity(opacity))) }
}
public struct ForegroundStyle: ShapeStyle {
    public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { env.foreground.map { $0.style._paint(env, rect) } ?? Color.primary._paint(env, rect) }
}
struct Foreground: Sendable {
    let style: any ShapeStyle
    var color: Color? { style as? Color }
}
extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var tertiary: HierarchicalShapeStyle { .init(opacity: 0.3) }
}
extension ShapeStyle where Self == Color {
    public static var clear: Color { .clear }
    public static var black: Color { .black }
    public static var white: Color { .white }
    public static var gray: Color { .gray }
    public static var red: Color { .red }
    public static var orange: Color { .orange }
    public static var yellow: Color { .yellow }
    public static var green: Color { .green }
    public static var blue: Color { .blue }
    public static var purple: Color { .purple }
    public static var brown: Color { .brown }
    public static var pink: Color { .pink }
    public static var primary: Color { .primary }
    public static var secondary: Color { .secondary }
}

// Fonts

public struct Font: Hashable, Sendable {
    public enum TextStyle: CaseIterable, Sendable { case largeTitle, title, title2, title3, headline, subheadline, body, callout, footnote, caption, caption2 }
    public enum Weight: Sendable { case ultraLight, thin, light, regular, medium, semibold, bold, heavy, black
        var number: Int32 { switch self { case .ultraLight: 100; case .thin: 200; case .light: 300; case .regular: 400; case .medium: 500; case .semibold: 600; case .bold: 700; case .heavy: 800; case .black: 900 } }
    }
    public enum Design: Sendable { case `default`, rounded, monospaced, serif }

    var size: CGFloat
    /// 0: the one of a custom font, which can be a bold one by itself.
    var weightNumber: Int32
    var isItalic = false
    /// `bold()`, which a custom font can ignore, unlike `weight(.bold)`; and whether `italic()` came before it: Apple keeps the first one, if the family does not have both.
    var asksBold = false, isItalicFirst = false
    var hasFixedDigits = false
    /// A custom font, looked up by Kotlin in the app's files by the names written in them.
    var family: String?
    var isSerif = false
    /// Follows the text size chosen in the system settings.
    var isScaled = true

    public static func system(size: CGFloat, weight: Weight = .regular, design: Design = .default) -> Font { Font(size: size, weightNumber: weight.number, isSerif: design == .serif, isScaled: false) }
    public static func system(_ style: TextStyle, design: Design = .default, weight: Weight? = nil) -> Font {
        let (size, normal): (CGFloat, Weight) = switch style {
        case .largeTitle: (34, .regular); case .title: (28, .regular); case .title2: (22, .regular); case .title3: (20, .regular); case .headline: (17, .semibold)
        case .subheadline: (15, .regular); case .body: (17, .regular); case .callout: (16, .regular); case .footnote: (13, .regular); case .caption: (12, .regular); case .caption2: (11, .regular)
        }
        return Font(size: size, weightNumber: (weight ?? normal).number)
    }
    public static func custom(_ name: String, size: CGFloat, relativeTo style: TextStyle = .body) -> Font { Font(size: size, weightNumber: 0, family: name) }
    public static func custom(_ name: String, fixedSize: CGFloat) -> Font { Font(size: fixedSize, weightNumber: 0, family: name, isScaled: false) }
    public static let largeTitle = system(.largeTitle), title = system(.title), title2 = system(.title2), title3 = system(.title3), headline = system(.headline)
    public static let subheadline = system(.subheadline), body = system(.body), callout = system(.callout), footnote = system(.footnote), caption = system(.caption), caption2 = system(.caption2)
    public func weight(_ weight: Weight) -> Font { var font = self; (font.weightNumber, font.asksBold, font.isItalicFirst) = (weight.number, false, false); return font }
    public func bold() -> Font { var font = weight(.bold); (font.asksBold, font.isItalicFirst) = (true, isItalic); return font }
    public func italic() -> Font { var font = self; font.isItalic = true; return font }
    public func monospacedDigit() -> Font { var font = self; font.hasFixedDigits = true; return font }
}
