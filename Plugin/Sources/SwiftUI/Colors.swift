import CoreGraphics

public enum ColorScheme: CaseIterable, Sendable { case light, dark }

public struct Color: Hashable, Sendable {
    var red, green, blue, alpha: Double
    /// What it becomes in dark mode, for the colors of the system.
    private var dark: Shade?
    private struct Shade: Hashable, Sendable {
        let red, green, blue: Double
        var alpha = 1.0
        func isSameTint(as other: Shade) -> Bool { (red, green, blue) == (other.red, other.green, other.blue) }
    }
    /// What it was before Liquid Glass, for the colors that changed with it.
    private var old: Old?
    private struct Old: Hashable, Sendable { var light, dark: Shade }
    private init(_ shade: Shade) { self.init(red: shade.red, green: shade.green, blue: shade.blue, opacity: shade.alpha) }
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

    /// Apple's since iOS 26, in light mode then in dark mode. `old`: those of iOS 18, when they are not the same.
    private nonisolated static func system(_ light: (Double, Double, Double), _ alpha: Double = 1, dark: (Double, Double, Double), _ darkAlpha: Double = 1, old: Color? = nil) -> Color {
        var color = Color(red: light.0 / 255, green: light.1 / 255, blue: light.2 / 255, opacity: alpha)
        color.dark = Shade(red: dark.0 / 255, green: dark.1 / 255, blue: dark.2 / 255, alpha: darkAlpha)
        color.old = old.map { Old(light: $0.shade(.light), dark: $0.shade(.dark)) }
        return color
    }
    public static let clear = Color(white: 0, opacity: 0), black = Color(white: 0), white = Color(white: 1), gray = Color(red: 142 / 255, green: 142 / 255, blue: 147 / 255)
    public static let red = system((255, 56, 60), dark: (255, 66, 69), old: system((255, 59, 48), dark: (255, 69, 58)))
    public static let orange = system((255, 141, 40), dark: (255, 146, 48), old: system((255, 149, 0), dark: (255, 159, 10)))
    public static let yellow = system((255, 204, 0), dark: (255, 214, 0), old: system((255, 204, 0), dark: (255, 214, 10)))
    public static let green = system((52, 199, 89), dark: (48, 209, 88))
    public static let blue = system((0, 136, 255), dark: (0, 145, 255), old: system((0, 122, 255), dark: (10, 132, 255)))
    public static let purple = system((203, 48, 224), dark: (219, 52, 242), old: system((175, 82, 222), dark: (191, 90, 242)))
    public static let brown = system((172, 127, 94), dark: (183, 138, 102), old: system((162, 132, 94), dark: (172, 142, 104))), pink = system((255, 45, 85), dark: (255, 55, 95))
    public static let primary = system((0, 0, 0), dark: (255, 255, 255)), secondary = system((60, 60, 67), 0.6, dark: (235, 235, 245), 0.6)
    // The grays of Apple's controls, read on an iPhone. The first ones are texts, from the most to the least visible.
    static let tertiaryText = system((60, 60, 67), 0.298, dark: (235, 235, 245), 0.298), quaternaryText = system((60, 60, 67), 0.176, dark: (235, 235, 245), 0.157)
    /// On the background of a button that is off.
    static let textOff = system((60, 60, 67), 0.225, dark: (235, 235, 245), 0.225)
    static let buttonFill = system((120, 120, 128), 0.16, dark: (120, 120, 128), 0.32), segmentsFill = system((118, 118, 128), 0.12, dark: (118, 118, 128), 0.24)
    static let segment = system((255, 255, 255), dark: (235, 235, 245), 0.298), stepperFill = system((118, 118, 128), 0.12, dark: (120, 120, 128), 0.15, old: segmentsFill)
    private static let oldBar = system((120, 120, 128), 0.2, dark: (120, 120, 128), 0.36)
    /// The bar of a slider, then what is behind a switch that is off.
    static let track = system((0, 0, 0), 0.1, dark: (255, 255, 255), 0.1, old: oldBar), switchOff = system((60, 60, 67), 0.298, dark: (235, 235, 245), 0.298, old: buttonFill)
    /// Between the two signs of a stepper, and a sign that cannot be used.
    static let stepperDivider = system((60, 60, 67), 0.298, dark: (235, 235, 245), 0.298, old: oldBar), stepperOff = system((60, 60, 67), 0.298, dark: (235, 235, 245), 0.298, old: primary.opacity(0.5))
    static let divider = system((60, 60, 67), 0.29, dark: (84, 84, 88), 0.6), rowDivider = system((60, 60, 67), 0.12, dark: (84, 84, 88), 0.5)
    static let listBackground = system((242, 242, 247), dark: (0, 0, 0)), card = system((255, 255, 255), dark: (28, 28, 30))
    /// Under a page: white or black, as on iPad. What opens on top of it is a little lighter in the dark.
    static func standardPage(_ env: EnvironmentValues, isLayer: Bool) -> Color { env.colorScheme != .dark ? .white : isLayer ? card.resolved(in: env) : .black }
    /// The same, or the color chosen for this window.
    @MainActor static func page(_ env: EnvironmentValues, in layer: Layer?) -> Color { (layer?.background as? Color)?.resolved(in: env) ?? standardPage(env, isLayer: layer != nil) }
    /// Behind the letters of a button with a tint. Apple lightens some of its colors in another way.
    func tintFill(_ scheme: ColorScheme) -> Color { opacity(scheme == .dark ? (self == .red || self == .pink ? 0.2 : 0.25) : self == .yellow ? 0.2 : 0.18) }
    public static let accentColor = { var color = blue; color.isAccent = true; return color }()

    public func opacity(_ opacity: Double) -> Color { var color = self; color.alpha *= opacity; color.dark?.alpha *= opacity; color.old?.light.alpha *= opacity; color.old?.dark.alpha *= opacity; return color }
    public func mix(with other: Color, by fraction: Double, in colorSpace: Gradient.ColorSpace = .perceptual) -> Color {
        /// Past 0 or 1, Apple goes on in the same direction.
        func between(_ a: Shade, _ b: Shade) -> Shade {
            let alpha = a.alpha + (b.alpha - a.alpha) * fraction
            // The more a color can be seen, the more it counts: mixed with `clear`, red fades without turning black.
            let share = alpha > 0 ? b.alpha * fraction / alpha : fraction
            if share == 0 || a.isSameTint(as: b) { return Shade(red: a.red, green: a.green, blue: a.blue, alpha: alpha) }
            if share == 1 { return Shade(red: b.red, green: b.green, blue: b.blue, alpha: alpha) }
            guard colorSpace == .perceptual else { return Shade(red: a.red + (b.red - a.red) * share, green: a.green + (b.green - a.green) * share, blue: a.blue + (b.blue - a.blue) * share, alpha: alpha) }
            let (a, b) = (Perceived(a), Perceived(b))
            return Perceived(lightness: a.lightness + (b.lightness - a.lightness) * share, green: a.green + (b.green - a.green) * share, blue: a.blue + (b.blue - a.blue) * share).shade(alpha)
        }
        var color = Color(between(shade(.light), other.shade(.light)))
        if dark != nil || other.dark != nil { color.dark = between(shade(.dark), other.shade(.dark)) }
        if old != nil || other.old != nil { color.old = Old(light: between(shade(.light, isOld: true), other.shade(.light, isOld: true)), dark: between(shade(.dark, isOld: true), other.shade(.dark, isOld: true))) }
        return color
    }
    /// A color as the eye sees it: its lightness, then from green to red and from blue to yellow. It is Oklab, by Björn Ottosson, which Apple mixes colors in.
    private struct Perceived {
        let lightness, green, blue: Double
        init(lightness: Double, green: Double, blue: Double) { (self.lightness, self.green, self.blue) = (lightness, green, blue) }
        init(_ shade: Shade) {
            func light(_ v: Double) -> Double { abs(v) <= 0.04045 ? v / 12.92 : copysign(pow((abs(v) + 0.055) / 1.055, 2.4), v) }
            let r = light(shade.red), g = light(shade.green), b = light(shade.blue)
            let l = cbrt(0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b), m = cbrt(0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b), s = cbrt(0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b)
            lightness = 0.2104542553 * l + 0.793617785 * m - 0.0040720468 * s
            green = 1.9779984951 * l - 2.428592205 * m + 0.4505937099 * s
            blue = 0.0259040371 * l + 0.7827717662 * m - 0.808675766 * s
        }
        /// Some mixes are out of what sRGB can hold: their numbers go below 0 or above 1.
        func shade(_ alpha: Double) -> Shade {
            func cube(_ v: Double) -> Double { v * v * v }
            func number(_ v: Double) -> Double { abs(v) <= 0.0031308 ? v * 12.92 : copysign(1.055 * pow(abs(v), 1 / 2.4) - 0.055, v) }
            let l = cube(lightness + 0.3963377774 * green + 0.2158037573 * blue), m = cube(lightness - 0.1055613458 * green - 0.0638541728 * blue), s = cube(lightness - 0.0894841775 * green - 1.291485548 * blue)
            return Shade(
                red: number(4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s), green: number(-1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s),
                blue: number(-0.0041960863 * l - 0.7034186147 * m + 1.707614701 * s), alpha: alpha)
        }
    }
    /// Mixed with it, only the opacity changes: Android does that by itself.
    func isSameTint(as other: Color) -> Bool { alpha == 0 || other.alpha == 0 || (red, green, blue) == (other.red, other.green, other.blue) }
    private func shade(_ scheme: ColorScheme, isOld: Bool = false) -> Shade {
        if isOld, let old { return scheme == .dark ? old.dark : old.light }
        return scheme == .dark ? dark ?? shade(.light) : Shade(red: red, green: green, blue: blue, alpha: alpha)
    }
    /// The color to draw, in the theme and the design of the place it is in.
    func resolved(in env: EnvironmentValues) -> Color {
        if isAccent, let tint = env.tint, !tint.isAccent { return tint.opacity(alpha).resolved(in: env) }
        return Color(shade(env.colorScheme, isOld: !env.hasLiquidGlass))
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
    /// How two colors are mixed: as the eye sees them, or number by number.
    public struct ColorSpace: Hashable, Sendable {
        private let isPerceptual: Bool
        public static let device = ColorSpace(isPerceptual: false), perceptual = ColorSpace(isPerceptual: true)
    }
    func resolved(in env: EnvironmentValues) -> Gradient { Gradient(stops: stops.map { Stop(color: $0.color.resolved(in: env), location: $0.location) }) }
    /// Where the colors in between are added. Closer to both ends, where the mix of vivid colors changes the fastest: no color is then further than 5 out of 255.
    private static let between = (1..<16).map { (1 - cos(CGFloat($0) * .pi / 16)) / 2 }
    /// Android mixes the numbers of the colors, and Apple what the eye sees: Android receives enough colors to follow the same path.
    func perceptual(in env: EnvironmentValues) -> Gradient {
        let known = resolved(in: env).stops
        var stops = Array(known.prefix(1))
        for (a, b) in zip(known, known.dropFirst()) {
            if a.location < b.location, !a.color.isSameTint(as: b.color) { stops += Self.between.map { Stop(color: a.color.mix(with: b.color, by: Double($0)), location: a.location + (b.location - a.location) * $0) } }
            stops.append(b)
        }
        return Gradient(stops: stops)
    }
    public init(colors: [Color]) { stops = colors.enumerated().map { Stop(color: $1, location: colors.count > 1 ? CGFloat($0) / CGFloat(colors.count - 1) : 0) } }
}

/// What it takes to fill a shape, once its place is known.
enum Paint: Sendable {
    case color(Color)
    case linear(Gradient, CGPoint, CGPoint)
    case radial(Gradient, CGPoint, CGFloat)
    /// Android's circles always start at their center: a gradient that starts further has its colors moved. One that goes towards its center has them turned around.
    static func radial(_ gradient: Gradient, _ center: CGPoint, from start: CGFloat, to end: CGFloat) -> Paint {
        let radius = max(start, end), stops = gradient.stops.map { Gradient.Stop(color: $0.color, location: radius > 0 ? (start + (end - start) * $0.location) / radius : 1) }
        return .radial(Gradient(stops: start < end ? stops : stops.reversed()), center, radius)
    }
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
        _Paint(paint: .linear(gradient.perceptual(in: env), CGPoint(x: r.minX + r.width * startPoint.x, y: r.minY + r.height * startPoint.y), CGPoint(x: r.minX + r.width * endPoint.x, y: r.minY + r.height * endPoint.y)))
    }
}
/// The color around it, less and less visible. Without a color chosen by the app, these are the grays of the system.
public struct HierarchicalShapeStyle: ShapeStyle, Hashable {
    let level: Int
    var share = 1.0
    public func opacity(_ opacity: Double) -> Self { var style = self; style.share *= opacity; return style }
    func color(_ env: EnvironmentValues) -> Color { env.foreground?.color.map(color(of:)) ?? [Color.primary, .secondary, .tertiaryText, .quaternaryText][level].opacity(share) }
    func color(of color: Color) -> Color { color.opacity([1, 0.5, 0.25, 0.18][level] * share) }
    /// The first level is what is around it as it is, a gradient included.
    func style(_ env: EnvironmentValues) -> any ShapeStyle { level == 0 && share == 1 ? env.foreground?.style ?? Color.primary : color(env) }
    public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { style(env)._paint(env, rect) }
}
public struct ForegroundStyle: ShapeStyle {
    public func _paint(_ env: EnvironmentValues, _ rect: CGRect) -> _Paint { env.foreground.map { $0.style._paint(env, rect) } ?? Color.primary._paint(env, rect) }
}
struct Foreground: Sendable {
    let style: any ShapeStyle
    var color: Color? { style as? Color ?? (style as? AnyShapeStyle)?.style as? Color }
}
extension ShapeStyle where Self == HierarchicalShapeStyle {
    public static var primary: HierarchicalShapeStyle { .init(level: 0) }
    public static var secondary: HierarchicalShapeStyle { .init(level: 1) }
    public static var tertiary: HierarchicalShapeStyle { .init(level: 2) }
    public static var quaternary: HierarchicalShapeStyle { .init(level: 3) }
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
    /// From a line to the next one, for a text style. 0: the font decides.
    var leading: CGFloat = 0

    public static func system(size: CGFloat, weight: Weight = .regular, design: Design = .default) -> Font { Font(size: size, weightNumber: weight.number, isSerif: design == .serif, isScaled: false) }
    public static func system(_ style: TextStyle, design: Design = .default, weight: Weight? = nil) -> Font {
        let (size, leading): (CGFloat, CGFloat) = switch style {
        case .largeTitle: (34, 41); case .title: (28, 34); case .title2: (22, 28); case .title3: (20, 25); case .headline, .body: (17, 22)
        case .subheadline: (15, 20); case .callout: (16, 21); case .footnote: (13, 18); case .caption: (12, 16); case .caption2: (11, 13)
        }
        return Font(size: size, weightNumber: (weight ?? (style == .headline ? .semibold : .regular)).number, isSerif: design == .serif, leading: leading)
    }
    public static func custom(_ name: String, size: CGFloat, relativeTo style: TextStyle = .body) -> Font { Font(size: size, weightNumber: 0, family: name) }
    public static func custom(_ name: String, fixedSize: CGFloat) -> Font { Font(size: fixedSize, weightNumber: 0, family: name, isScaled: false) }
    public static let largeTitle = system(.largeTitle), title = system(.title), title2 = system(.title2), title3 = system(.title3), headline = system(.headline)
    public static let subheadline = system(.subheadline), body = system(.body), callout = system(.callout), footnote = system(.footnote), caption = system(.caption), caption2 = system(.caption2)
    public func weight(_ weight: Weight) -> Font { var font = self; (font.weightNumber, font.asksBold, font.isItalicFirst) = (weight.number, false, false); return font }
    /// From the baseline to the middle of its capitals, at this size: those of Apple's font.
    static func middle(_ size: CGFloat) -> CGFloat { size * 0.7046 / 2 }
    func larger(by factor: CGFloat) -> Font { var font = self; (font.size, font.leading) = (size * factor, leading * factor); return font }
    public func bold() -> Font { var font = weight(.bold); (font.asksBold, font.isItalicFirst) = (true, isItalic); return font }
    public func italic() -> Font { var font = self; font.isItalic = true; return font }
    public func monospacedDigit() -> Font { var font = self; font.hasFixedDigits = true; return font }
}
