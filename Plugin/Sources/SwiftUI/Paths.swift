@_exported import CoreGraphics
@_exported import Observation
@_exported import SalanganeTexts

// Paths. Android draws and combines them; here, they are only described.

public struct Path: Equatable, Sendable {
    public enum Element: Equatable, Sendable {
        case move(to: CGPoint), line(to: CGPoint), quadCurve(to: CGPoint, control: CGPoint)
        case curve(to: CGPoint, control1: CGPoint, control2: CGPoint), closeSubpath
    }
    /// A simple path is drawn much faster than an arbitrary one.
    enum Simple: Equatable, Sendable { case rect(CGRect), rounded(CGRect, CGSize), ellipse(CGRect) }

    var elements: [Element] = []
    var simple: Simple?
    /// Other paths, combined with this one into a single outline.
    var united: [Path] = []
    /// Others still, carved out of the whole.
    var removed: [Path] = []

    public init() {}
    public init(_ build: (inout Path) -> Void) { build(&self) }
    public init(_ rect: CGRect) { addRect(rect) }
    public init(ellipseIn rect: CGRect) { addEllipse(in: rect) }
    public init(roundedRect rect: CGRect, cornerRadius: CGFloat, style: RoundedCornerStyle = .continuous) { addRoundedRect(in: rect, cornerSize: CGSize(width: cornerRadius, height: cornerRadius)) }
    public init(roundedRect rect: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous) { addRoundedRect(in: rect, cornerSize: cornerSize) }
    public init(roundedRect rect: CGRect, cornerRadii r: RectangleCornerRadii, style: RoundedCornerStyle = .continuous) {
        let limit = min(rect.width, rect.height) / 2
        let tl = min(r.topLeading, limit), tr = min(r.topTrailing, limit), bl = min(r.bottomLeading, limit), br = min(r.bottomTrailing, limit)
        move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
        addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY)); corner(CGPoint(x: rect.maxX, y: rect.minY), to: CGPoint(x: rect.maxX, y: rect.minY + tr))
        addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br)); corner(CGPoint(x: rect.maxX, y: rect.maxY), to: CGPoint(x: rect.maxX - br, y: rect.maxY))
        addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY)); corner(CGPoint(x: rect.minX, y: rect.maxY), to: CGPoint(x: rect.minX, y: rect.maxY - bl))
        addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl)); corner(CGPoint(x: rect.minX, y: rect.minY), to: CGPoint(x: rect.minX + tl, y: rect.minY))
        closeSubpath()
    }

    private static let round: CGFloat = 0.5523
    private mutating func corner(_ corner: CGPoint, to end: CGPoint) {
        guard let start = currentPoint, start != end else { return }
        let k = Self.round
        addCurve(to: end, control1: CGPoint(x: start.x + (corner.x - start.x) * k, y: start.y + (corner.y - start.y) * k),
                 control2: CGPoint(x: end.x + (corner.x - end.x) * k, y: end.y + (corner.y - end.y) * k))
    }

    public var isEmpty: Bool { elements.isEmpty && united.isEmpty }
    public var currentPoint: CGPoint? {
        var start: CGPoint?, last: CGPoint?
        for element in elements.reversed() {
            switch element {
            case .move(let p): return last ?? p
            case .line(let p), .quadCurve(let p, _), .curve(let p, _, _): return last ?? p
            case .closeSubpath:
                if start == nil { for case .move(let p) in elements.reversed() { start = p; break } }
                last = start
                return last
            }
        }
        return nil
    }

    private mutating func add(_ element: Element) { simple = nil; elements.append(element) }
    public mutating func move(to p: CGPoint) { add(.move(to: p)) }
    public mutating func addLine(to p: CGPoint) { add(elements.isEmpty ? .move(to: p) : .line(to: p)) }
    public mutating func addQuadCurve(to p: CGPoint, control: CGPoint) { add(.quadCurve(to: p, control: control)) }
    public mutating func addCurve(to p: CGPoint, control1: CGPoint, control2: CGPoint) { add(.curve(to: p, control1: control1, control2: control2)) }
    public mutating func closeSubpath() { add(.closeSubpath) }
    public mutating func addLines(_ points: [CGPoint]) {
        guard let first = points.first else { return }
        move(to: first)
        for point in points.dropFirst() { addLine(to: point) }
    }
    public mutating func addRect(_ r: CGRect) {
        let isFirst = isEmpty
        addLines([r.origin, CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
        closeSubpath()
        if isFirst { simple = .rect(r) }
    }
    public mutating func addRects(_ rects: [CGRect]) { rects.forEach { addRect($0) } }
    public mutating func addEllipse(in r: CGRect) {
        let isFirst = isEmpty, dx = r.width / 2 * Self.round, dy = r.height / 2 * Self.round
        move(to: CGPoint(x: r.maxX, y: r.midY))
        addCurve(to: CGPoint(x: r.midX, y: r.maxY), control1: CGPoint(x: r.maxX, y: r.midY + dy), control2: CGPoint(x: r.midX + dx, y: r.maxY))
        addCurve(to: CGPoint(x: r.minX, y: r.midY), control1: CGPoint(x: r.midX - dx, y: r.maxY), control2: CGPoint(x: r.minX, y: r.midY + dy))
        addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.minX, y: r.midY - dy), control2: CGPoint(x: r.midX - dx, y: r.minY))
        addCurve(to: CGPoint(x: r.maxX, y: r.midY), control1: CGPoint(x: r.midX + dx, y: r.minY), control2: CGPoint(x: r.maxX, y: r.midY - dy))
        closeSubpath()
        if isFirst { simple = .ellipse(r) }
    }
    public mutating func addRoundedRect(in r: CGRect, cornerSize: CGSize, style: RoundedCornerStyle = .continuous) {
        let isFirst = isEmpty, radius = max(min(cornerSize.width, r.width / 2, r.height / 2), 0)
        let path = Path(roundedRect: r, cornerRadii: RectangleCornerRadii(topLeading: radius, bottomLeading: radius, bottomTrailing: radius, topTrailing: radius))
        elements += path.elements
        simple = isFirst ? .rounded(r, CGSize(width: radius, height: radius)) : nil
    }
    public mutating func addPath(_ path: Path, transform: CGAffineTransform = .identity) {
        let wasEmpty = isEmpty, path = transform.isIdentity ? path : path.applying(transform)
        elements += path.elements
        united += path.united
        removed += path.removed
        simple = wasEmpty ? path.simple : nil
    }
    public mutating func addArc(center: CGPoint, radius: CGFloat, startAngle: Angle, endAngle: Angle, clockwise: Bool, transform: CGAffineTransform = .identity) {
        // The y axis points down: "clockwise" means the opposite of what is seen, as in SwiftUI.
        let start = startAngle.radians
        var sweep = endAngle.radians - start
        let turn = 2 * Double.pi
        if clockwise { while sweep > 0 { sweep -= turn }; if sweep < -turn { sweep = -turn } }
        else { while sweep < 0 { sweep += turn }; if sweep > turn { sweep = turn } }
        let count = max(Int((abs(sweep) / (.pi / 2)).rounded(.up)), 1), step = sweep / Double(count), k = 4 / 3 * tan(step / 4)
        func point(_ a: Double) -> CGPoint { CGPoint(x: center.x + radius * cos(a), y: center.y + radius * sin(a)).applying(transform) }
        if elements.isEmpty { move(to: point(start)) } else if currentPoint != point(start) { addLine(to: point(start)) }
        for index in 0..<count {
            let a = start + Double(index) * step, b = a + step
            addCurve(to: point(b),
                     control1: CGPoint(x: center.x + radius * (cos(a) - k * sin(a)), y: center.y + radius * (sin(a) + k * cos(a))).applying(transform),
                     control2: CGPoint(x: center.x + radius * (cos(b) + k * sin(b)), y: center.y + radius * (sin(b) - k * cos(b))).applying(transform))
        }
    }

    public func applying(_ t: CGAffineTransform) -> Path {
        var path = Path()
        path.elements = elements.map { element in
            switch element {
            case .move(let p): .move(to: p.applying(t))
            case .line(let p): .line(to: p.applying(t))
            case .quadCurve(let p, let c): .quadCurve(to: p.applying(t), control: c.applying(t))
            case .curve(let p, let c, let d): .curve(to: p.applying(t), control1: c.applying(t), control2: d.applying(t))
            case .closeSubpath: .closeSubpath
            }
        }
        path.united = united.map { $0.applying(t) }
        path.removed = removed.map { $0.applying(t) }
        if t.b == 0, t.c == 0, t.a > 0, t.d > 0 {
            path.simple = switch simple {
            case .rect(let r): .rect(r.applying(t))
            case .ellipse(let r): .ellipse(r.applying(t))
            case .rounded(let r, let s): .rounded(r.applying(t), CGSize(width: s.width * t.a, height: s.height * t.d))
            case nil: nil
            }
        }
        return path
    }
    public func offsetBy(dx: CGFloat, dy: CGFloat) -> Path { applying(CGAffineTransform(translationX: dx, y: dy)) }
    public func union(_ other: Path, eoFill: Bool = false) -> Path {
        if isEmpty { return other }
        var path = self
        path.simple = nil
        path.united += [Path.alone(other)] + other.united
        return path
    }
    public func subtracting(_ other: Path, eoFill: Bool = false) -> Path {
        var path = self
        path.simple = nil
        path.removed.append(other)
        return path
    }
    private static func alone(_ path: Path) -> Path { var path = path; path.united = []; return path }

    public func forEach(_ body: (Element) -> Void) { elements.forEach(body); united.forEach { $0.forEach(body) } }

    public var boundingRect: CGRect {
        var low = CGPoint(x: CGFloat.infinity, y: .infinity), high = CGPoint(x: -CGFloat.infinity, y: -.infinity)
        func see(_ p: CGPoint) { low = CGPoint(x: min(low.x, p.x), y: min(low.y, p.y)); high = CGPoint(x: max(high.x, p.x), y: max(high.y, p.y)) }
        for line in flattened() { line.forEach(see) }
        return low.x > high.x ? .null : CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
    }

    /// The path as small segments.
    func flattened() -> [[CGPoint]] { outline() + united.flatMap { $0.flattened() } }
    /// Without the paths combined with it.
    private func outline() -> [[CGPoint]] {
        var lines: [[CGPoint]] = [], line: [CGPoint] = []
        func cut() { if !line.isEmpty { lines.append(line) }; line = [] }
        for element in elements {
            switch element {
            case .move(let p): cut(); line = [p]
            case .line(let p): line.append(p)
            case .quadCurve(let p, let c):
                guard let a = line.last else { continue }
                for i in 1...10 { let t = CGFloat(i) / 10, u = 1 - t; line.append(CGPoint(x: u * u * a.x + 2 * u * t * c.x + t * t * p.x, y: u * u * a.y + 2 * u * t * c.y + t * t * p.y)) }
            case .curve(let p, let c, let d):
                guard let a = line.last else { continue }
                for i in 1...14 {
                    let t = CGFloat(i) / 14, u = 1 - t, k0 = u * u * u, k1 = 3 * u * u * t, k2 = 3 * u * t * t, k3 = t * t * t
                    line.append(CGPoint(x: k0 * a.x + k1 * c.x + k2 * d.x + k3 * p.x, y: k0 * a.y + k1 * c.y + k2 * d.y + k3 * p.y))
                }
            case .closeSubpath: if let first = line.first { line.append(first); cut(); line = [first] }
            }
        }
        if line.count > 1 { cut() }
        return lines
    }

    public func contains(_ p: CGPoint, eoFill: Bool = false) -> Bool {
        if removed.contains(where: { $0.contains(p) }) { return false }
        switch simple {
        case .rect(let r): return r.contains(p)
        case .ellipse(let r): guard r.width > 0, r.height > 0 else { return false }; return pow((p.x - r.midX) / (r.width / 2), 2) + pow((p.y - r.midY) / (r.height / 2), 2) <= 1
        default: break
        }
        if united.contains(where: { $0.contains(p, eoFill: eoFill) }) { return true }
        // How many times the outline turns around the point. Two outlines in the same direction add up, unless `eoFill` asks for holes.
        var turns = 0, crossings = 0
        for line in outline() where line.count > 2 {
            var j = line.count - 1
            for i in line.indices {
                if (line[i].y > p.y) != (line[j].y > p.y), p.x < (line[j].x - line[i].x) * (p.y - line[i].y) / (line[j].y - line[i].y) + line[i].x { turns += line[i].y > line[j].y ? 1 : -1; crossings += 1 }
                j = i
            }
        }
        return eoFill ? crossings % 2 == 1 : turns != 0
    }

    public func trimmedPath(from: CGFloat, to: CGFloat) -> Path {
        let lines = flattened()
        func length(_ l: [CGPoint]) -> CGFloat { zip(l, l.dropFirst()).reduce(0) { $0 + hypot($1.1.x - $1.0.x, $1.1.y - $1.0.y) } }
        let total = lines.reduce(0) { $0 + length($1) }, start = max(from, 0) * total, end = min(to, 1) * total
        var path = Path(), walked: CGFloat = 0
        for line in lines {
            var isDrawing = false
            for (a, b) in zip(line, line.dropFirst()) {
                let step = hypot(b.x - a.x, b.y - a.y)
                defer { walked += step }
                guard step > 0, walked + step > start, walked < end else { isDrawing = false; continue }
                func at(_ d: CGFloat) -> CGPoint { let t = min(max((d - walked) / step, 0), 1); return CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t) }
                if !isDrawing { path.move(to: at(start)); isDrawing = true }
                path.addLine(to: at(end))
            }
        }
        return path
    }
    public var cgPath: CGPath { CGPath(path: self) }
    public init(_ path: CGPath) { self = path.path }
}

public struct CGPath: Sendable {
    public let path: Path
    init(path: Path) { self.path = path }
    public init(ellipseIn rect: CGRect, transform: UnsafePointer<CGAffineTransform>?) { path = Path(ellipseIn: rect) }
}

public enum RoundedCornerStyle: Sendable { case circular, continuous }
public struct RectangleCornerRadii: Equatable, Sendable {
    public var topLeading, bottomLeading, bottomTrailing, topTrailing: CGFloat
    public init(topLeading: CGFloat = 0, bottomLeading: CGFloat = 0, bottomTrailing: CGFloat = 0, topTrailing: CGFloat = 0) {
        (self.topLeading, self.bottomLeading, self.bottomTrailing, self.topTrailing) = (topLeading, bottomLeading, bottomTrailing, topTrailing)
    }
}

public enum CGLineCap: Int32, Sendable { case butt, round, square }
public enum CGLineJoin: Int32, Sendable { case miter, round, bevel }
public struct StrokeStyle: Equatable, Sendable {
    public var lineWidth: CGFloat, lineCap: CGLineCap, lineJoin: CGLineJoin, miterLimit: CGFloat, dash: [CGFloat], dashPhase: CGFloat
    public init(lineWidth: CGFloat = 1, lineCap: CGLineCap = .butt, lineJoin: CGLineJoin = .miter, miterLimit: CGFloat = 10, dash: [CGFloat] = [], dashPhase: CGFloat = 0) {
        (self.lineWidth, self.lineCap, self.lineJoin, self.miterLimit, self.dash, self.dashPhase) = (lineWidth, lineCap, lineJoin, miterLimit, dash, dashPhase)
    }
}
public struct FillStyle: Equatable, Sendable {
    public var isEOFilled: Bool
    public init(eoFill: Bool = false, antialiased: Bool = true) { isEOFilled = eoFill }
}

public struct Angle: Equatable, Hashable, Comparable, Sendable {
    public var radians: Double
    public var degrees: Double { get { radians * 180 / .pi } set { radians = newValue * .pi / 180 } }
    public init(radians: Double = 0) { self.radians = radians }
    public init(degrees: Double) { radians = degrees * .pi / 180 }
    public static func radians(_ value: Double) -> Angle { Angle(radians: value) }
    public static func degrees(_ value: Double) -> Angle { Angle(degrees: value) }
    public static let zero = Angle()
    public static func < (a: Angle, b: Angle) -> Bool { a.radians < b.radians }
    public static func + (a: Angle, b: Angle) -> Angle { Angle(radians: a.radians + b.radians) }
    public static func - (a: Angle, b: Angle) -> Angle { Angle(radians: a.radians - b.radians) }
    public static prefix func - (a: Angle) -> Angle { Angle(radians: -a.radians) }
    public static func * (a: Angle, b: Double) -> Angle { Angle(radians: a.radians * b) }
}

public struct UnitPoint: Hashable, Sendable {
    public var x: CGFloat, y: CGFloat
    public init(x: CGFloat = 0, y: CGFloat = 0) { (self.x, self.y) = (x, y) }
    public static let zero = UnitPoint(), center = UnitPoint(x: 0.5, y: 0.5), leading = UnitPoint(y: 0.5), trailing = UnitPoint(x: 1, y: 0.5)
    public static let top = UnitPoint(x: 0.5), bottom = UnitPoint(x: 0.5, y: 1), topLeading = UnitPoint(), topTrailing = UnitPoint(x: 1)
    public static let bottomLeading = UnitPoint(y: 1), bottomTrailing = UnitPoint(x: 1, y: 1)
}
