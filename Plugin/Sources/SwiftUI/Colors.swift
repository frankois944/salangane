import CoreGraphics

public enum ColorScheme: CaseIterable, Sendable { case light, dark }

public struct Color: Hashable, Sendable {
    var red, green, blue, alpha: Double
    /// The color of the surrounding text (`.primary`): it depends on where it is.
    var semantic: Semantic = .none
    enum Semantic: Sendable { case none, primary, secondary, accent }

    public enum RGBColorSpace: Sendable { case sRGB, displayP3, sRGBLinear }
    public init(_ space: RGBColorSpace = .sRGB, red: Double, green: Double, blue: Double, opacity: Double = 1) { (self.red, self.green, self.blue, alpha) = (red, green, blue, opacity) }
    public init(_ space: RGBColorSpace = .sRGB, white: Double, opacity: Double = 1) { self.init(red: white, green: white, blue: white, opacity: opacity) }
    public init(hue: Double, saturation: Double, brightness: Double, opacity: Double = 1) {
        let h = (hue - hue.rounded(.down)) * 6, i = Int(h), f = h - Double(i), p = brightness * (1 - saturation), q = brightness * (1 - saturation * f), t = brightness * (1 - saturation * (1 - f))
        let (r, g, b) = [(brightness, t, p), (q, brightness, p), (p, brightness, t), (p, q, brightness), (t, p, brightness), (brightness, p, q)][i % 6]
        self.init(red: r, green: g, blue: b, opacity: opacity)
    }
    private init(_ semantic: Semantic) { self.init(white: 0); self.semantic = semantic }

    /// Apple's, in light mode, since iOS 26.
    private nonisolated static func system(_ red: Double, _ green: Double, _ blue: Double) -> Color { Color(red: red / 255, green: green / 255, blue: blue / 255) }
    public static let clear = Color(white: 0, opacity: 0), black = Color(white: 0), white = Color(white: 1), gray = system(142, 142, 147)
    public static let red = system(255, 56, 60), orange = system(255, 141, 40), yellow = system(255, 204, 0)
    public static let green = system(52, 199, 89), blue = system(0, 136, 255), purple = system(203, 48, 224)
    public static let brown = system(172, 127, 94), pink = system(255, 45, 85)
    public static let primary = Color(.primary), secondary = Color(.secondary), accentColor = Color(.accent)

    public func opacity(_ opacity: Double) -> Color { var color = self; color.alpha *= opacity; return color }
    public func mix(with other: Color, by fraction: Double) -> Color {
        let t = min(max(fraction, 0), 1)
        return Color(red: red + (other.red - red) * t, green: green + (other.green - green) * t, blue: blue + (other.blue - blue) * t, opacity: alpha + (other.alpha - alpha) * t)
    }
    @MainActor func resolved(in env: EnvironmentValues) -> Color {
        var color: Color
        switch semantic {
        case .none: return self
        case .primary: color = env.colorScheme == .dark ? .white : .black
        case .secondary: color = (env.colorScheme == .dark ? Color.white : .black).opacity(0.6)
        case .accent: color = env.tint ?? .blue
        }
        color.alpha *= alpha
        return color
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

extension Color: ShapeStyle { public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { MainActor.assumeIsolated { _Paint(paint: .color(resolved(in: env))) } } }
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
        _Paint(paint: .linear(gradient, CGPoint(x: r.minX + r.width * startPoint.x, y: r.minY + r.height * startPoint.y), CGPoint(x: r.minX + r.width * endPoint.x, y: r.minY + r.height * endPoint.y)))
    }
}
public struct HierarchicalShapeStyle: ShapeStyle {
    let opacity: Double
    public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { MainActor.assumeIsolated { _Paint(paint: .color((env.foreground?.color ?? .primary).resolved(in: env).opacity(opacity))) } }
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
