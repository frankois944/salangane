import CoreGraphics
import Testing
@testable import SwiftUI

/// A page with a finger, a clock and texts of a known size, without Android: what `AndroidBridge` and Kotlin do in an app.
@MainActor final class Bench {
    let host: SwiftUI.Host
    private(set) var time = 0.0
    /// What the last frame shows.
    private(set) var drawings: [Drawing] = []
    private(set) var goesOn = false
    private static var hosts: [SwiftUI.Host] = []

    init<V: View>(_ size: CGSize = CGSize(width: 400, height: 800), safeArea: EdgeInsets = EdgeInsets(), isDark: Bool = false, textScale: CGFloat = 1, hasLiquidGlass: Bool = true, @ViewBuilder _ view: () -> V) {
        FakeAndroid.install()
        host = SwiftUI.Host(view(), size: size, safeArea: safeArea, look: SystemLook(isDark: isDark, reducesMotion: false, textScale: textScale, hasLiquidGlass: hasLiquidGlass)) { _ in }
        // In an app, the host is never released, and the nodes count on it.
        Self.hosts.append(host)
        frame()
        rest()
    }

    /// The theme chosen in the settings of the device, and the design of the page.
    func setDevice(_ scheme: ColorScheme, hasLiquidGlass: Bool = true) { host.follow(SystemLook(isDark: scheme == .dark, reducesMotion: false, textScale: 1, hasLiquidGlass: hasLiquidGlass)); rest() }
    /// The next frame.
    func frame(after delay: Double = 1.0 / 60) {
        time += delay
        let (words, goesOn) = host.frame(at: time)
        self.goesOn = goesOn
        if let words { drawings = Drawing.read(words) }
    }
    /// Until nothing moves, or two seconds.
    func rest() { for _ in 0..<120 { frame(); if !goesOn { break } } }
    /// In a test, Swift's main queue is not on the main thread: an observed change only arrives after a pause.
    func settle() async { for _ in 0..<3 { await Task.yield(); rest() } }

    // MARK: Fingers

    func down(_ x: CGFloat, _ y: CGFloat, id: Int = 0) { host.fingers.down(id, CGPoint(x: x, y: y), at: time); frame() }
    func move(_ x: CGFloat, _ y: CGFloat, id: Int = 0) { host.fingers.move([(id: id, p: CGPoint(x: x, y: y))], at: time); frame() }
    func up(_ x: CGFloat, _ y: CGFloat, id: Int = 0) { host.fingers.up(id, CGPoint(x: x, y: y), at: time); frame() }
    func tap(_ x: CGFloat, _ y: CGFloat) { down(x, y); up(x, y); rest() }
    /// In ten steps, one per frame.
    func drag(from a: CGPoint, to b: CGPoint, lifts: Bool = true) {
        down(a.x, a.y)
        for step in 1...10 { let t = CGFloat(step) / 10; move(a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t) }
        if lifts { up(b.x, b.y) }
    }
    /// In the middle of a text, where a user would aim.
    func tap(_ text: String, sourceLocation: SourceLocation = #_sourceLocation) {
        guard let place = place(text) else { Issue.record("\"\(text)\" is not on the screen, which shows \(texts)", sourceLocation: sourceLocation); return }
        tap(place.midX, place.midY)
    }

    // MARK: What is on the screen

    var texts: [String] { drawings.compactMap { if case .text(let id, _, _) = $0.kind { FakeAndroid.texts[id]?.text } else { nil } } }
    func shows(_ text: String) -> Bool { texts.contains(text) }
    func place(_ text: String) -> CGRect? { drawings.last { if case .text(let id, _, _) = $0.kind { FakeAndroid.texts[id]?.text == text } else { false } }?.bounds }
    /// The rectangles, rounded or not, of this color.
    /// `color` is the light one; `shapes(_:in:)` looks for the one of a theme.
    func shapes(_ color: Color, in scheme: ColorScheme) -> [CGRect] { var env = EnvironmentValues(); env.colorScheme = scheme; return shapes(color.resolved(in: env)) }
    /// The blurred places, with the color of the page under them.
    var glasses: [(place: CGRect, page: Int32, kind: Renderer.Glass)] { drawings.compactMap { if case .glass(let kind, let page) = $0.kind { ($0.bounds, page, kind) } else { nil } } }
    func shapes(_ color: Color) -> [CGRect] { drawings.compactMap { if case .fill(let argb) = $0.kind, argb == color.argb { $0.bounds } else { nil } } }
}

/// Texts with letters as wide as half their size, on lines 1.2 times their size.
@MainActor enum FakeAndroid {
    struct Written { let text: String, runs: [Platform.TextRun], size: CGSize }
    private(set) static var texts: [Int32: Written] = [:]
    static var edited: (text: String, prompt: String, frame: CGRect)?
    /// The color of the text being typed.
    static var ink: Int32?
    static var opened: [URL] = []
    /// Each theme asked for the system bars.
    static var bars: [ColorScheme?] = []
    /// The images of the app: `sun` is number 1, and 2 on a dark page, where it is larger; `mark` is only a shape.
    private static let images: [String: Platform.ImageMeasure] = ["sun": .init(id: 1, width: 30, height: 20, isTemplate: false), "sun, dark": .init(id: 2, width: 60, height: 40, isTemplate: false), "mark": .init(id: 3, width: 10, height: 10, isTemplate: true)]
    /// The names Kotlin was asked for.
    static var askedImages: [String] = []
    private static let addImages: Void = {
        // The common tests, in the same process, have theirs.
        let others = Platform.shared.findImage
        Platform.shared.findImage = { name, isDark in askedImages.append(name); return images[isDark ? "\(name), dark" : name] ?? images[name] ?? others(name, isDark) }
    }()

    /// The views of Android a page made. Each has the size of its content, or takes everything when it has none.
    final class View { var size: CGSize?, takesFingers = true; init(_ size: CGSize?) { self.size = size } }
    static var views: [Int32: View] = [:]
    private(set) static var placed: [Platform.PlacedView] = []
    /// How many times Kotlin was told where the views are.
    static var placings = 0
    /// What the views hear of the fingers.
    static var touched: [String] = []
    private static var lastView: Int32 = 0
    static func add(_ view: View) -> Int32 { lastView += 1; views[lastView] = view; return lastView }

    static func install() {
        let platform = Platform.shared
        _ = addImages
        platform.measureText = { runs, width, lines, _ in
            let text = runs.map(\.text).joined(), size = runs.map(\.size).max() ?? 0, letter = size / 2, height = size * 1.2
            var rows = 0, widest: CGFloat = 0
            for paragraph in text.split(separator: "\n", omittingEmptySubsequences: false) {
                var row: CGFloat = 0
                rows += 1
                for word in paragraph.split(separator: " ") {
                    let long = CGFloat(word.count) * letter, wanted = row == 0 ? long : row + letter + long
                    if wanted > width, row > 0 { rows += 1; row = long } else { row = wanted }
                    widest = max(widest, min(row, width))
                }
            }
            let shown = lines > 0 ? min(rows, lines) : rows, id = Int32(texts.count + 1)
            let whole = CGSize(width: widest, height: height * CGFloat(shown))
            texts[id] = Written(text: text, runs: runs, size: whole)
            return .init(id: id, width: whole.width, height: whole.height, firstBaseline: size, lastBaseline: whole.height - height + size, isCut: shown < rows)
        }
        platform.editText = { _, text, prompt, frame, _, color, _ in (edited, ink) = ((text, prompt, frame), color) }
        platform.stopEditing = { _ in edited = nil }
        platform.forceTheme = { bars.append($0) }
        platform.openURL = { opened.append($0) }
        platform.measureView = { id, p in
            let own = views[id]?.size
            return CGSize(width: min(own?.width ?? .infinity, p.width ?? own?.width ?? 0), height: min(own?.height ?? .infinity, p.height ?? own?.height ?? 0))
        }
        platform.placeViews = { placed = $0; placings += 1 }
        platform.removeView = { views[$0] = nil }
        platform.giveFinger = { view, finger in touched.append("give \(finger)"); return views[view]?.takesFingers ?? false }
        platform.takeFingers = { _ in touched.append("take") }
    }
}

/// One command of the list Kotlin receives, read as `Drawings.kt` reads it: what this does not understand, Kotlin would not either.
struct Drawing {
    enum Kind { case fill(Int32), gradient, stroke(Int32, width: Float), text(Int32, x: CGFloat, y: CGFloat), image(Int32, tint: Tint), glass(Renderer.Glass, page: Int32), view(Int32) }
    enum Tint: Equatable { case none, color(Int32), gradient }
    let kind: Kind, bounds: CGRect, opacity: Float, clip: CGRect?
    /// In a layer whose colors are mixed without the page.
    var isApart = false

    @MainActor static func read(_ words: [Int32], sourceLocation: SourceLocation = #_sourceLocation) -> [Drawing] {
        var at = 0, result: [Drawing] = []
        struct State { var matrix = CGAffineTransform.identity, clip: CGRect?, opacity: Float = 1, isApart = false }
        var state = State(), saved: [State] = []
        func int() -> Int32 { guard at < words.count else { return -99 }; defer { at += 1 }; return words[at] }
        func number() -> CGFloat { CGFloat(Float(bitPattern: UInt32(bitPattern: int()))) }
        func point() -> CGPoint { let x = number(); return CGPoint(x: x, y: number()) }
        func box() -> CGRect { let a = point(), b = point(); return CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y) }
        func path() -> CGRect {
            switch int() {
            case 0:
                var points: [CGPoint] = []
                for _ in 0..<int() { switch int() { case 0, 1: points.append(point()); case 2: _ = point(); points.append(point()); case 3: _ = point(); _ = point(); points.append(point()); case 4: break; default: Issue.record("unknown step", sourceLocation: sourceLocation) } }
                guard let first = points.first else { return .null }
                return points.reduce(CGRect(origin: first, size: .zero)) { $0.union(CGRect(origin: $1, size: .zero)) }
            case 1, 3: return box()
            case 2: let r = box(); _ = point(); return r
            case 4: return (0..<int()).map { _ in path() }.reduce(.null) { $0.union($1) }
            case 5: return (0..<int()).map { _ in path() }.first ?? .null
            default: Issue.record("unknown path", sourceLocation: sourceLocation); at = words.count; return .null
            }
        }
        func paint() -> Int32? {
            let kind = int()
            if kind == 0 { return int() }
            #expect(kind == 1 || kind == 2, sourceLocation: sourceLocation)
            for _ in 0..<(kind == 1 ? 4 : 3) { _ = number() }
            for _ in 0..<int() { _ = number(); _ = int() }
            return nil
        }
        while at < words.count {
            let count = result.count
            defer { if result.count > count { result[count].isApart = state.isApart } }
            switch int() {
            case 1: saved.append(state)
            case 2: if let old = saved.popLast() { state = old } else { Issue.record("restore without save", sourceLocation: sourceLocation) }
            case 3: let v = (0..<6).map { _ in number() }; state.matrix = CGAffineTransform(a: v[0], b: v[1], c: v[2], d: v[3], tx: v[4], ty: v[5]).concatenating(state.matrix)
            case 4: let inverse = int() == 1, r = path().applying(state.matrix); if !inverse { state.clip = state.clip?.intersection(r) ?? r }
            // Like `saveLayer`: a restore closes it.
            case 5: saved.append(state); state.opacity *= Float(number()); if int() == 2 { state.isApart = true }
            case 6: let color = paint(); _ = number(); _ = int(); result.append(Drawing(kind: color.map(Kind.fill) ?? .gradient, bounds: path().applying(state.matrix), opacity: state.opacity, clip: state.clip))
            case 7:
                let color = paint(); _ = number()
                let width = Float(number()); _ = int(); _ = int(); _ = number()
                for _ in 0..<int() { _ = number() }
                _ = number()
                result.append(Drawing(kind: .stroke(color ?? 0, width: width), bounds: path().applying(state.matrix), opacity: state.opacity, clip: state.clip))
            case 8:
                let id = int(), p = point(), opacity = Float(number()), size = FakeAndroid.texts[id]?.size ?? .zero
                let place = CGRect(origin: p, size: size).applying(state.matrix)
                result.append(Drawing(kind: .text(id, x: place.minX, y: place.minY), bounds: place, opacity: state.opacity * opacity, clip: state.clip))
            case 9:
                let id = int(), place = box().applying(state.matrix)
                result.append(Drawing(kind: .image(id, tint: int() == 0 ? .none : paint().map(Tint.color) ?? .gradient), bounds: place, opacity: state.opacity, clip: state.clip))
            // Its content follows, read like the rest.
            case 10:
                let place = box().applying(state.matrix), glass = Renderer.Glass(rawValue: int()), page = int(), count = Int(int())
                guard let glass, count >= 0, at + count <= words.count else { Issue.record("unknown blur", sourceLocation: sourceLocation); return result }
                result.append(Drawing(kind: .glass(glass, page: page), bounds: place, opacity: state.opacity, clip: state.clip))
            case 11:
                let id = int(), place = CGRect(origin: point(), size: FakeAndroid.placed.first { $0.id == id }?.size ?? .zero).applying(state.matrix)
                result.append(Drawing(kind: .view(id), bounds: place, opacity: state.opacity, clip: state.clip))
            default: Issue.record("unknown drawing at word \(at - 1)", sourceLocation: sourceLocation); return result
            }
        }
        // Kotlin receives 32-bit numbers: their last digits mean nothing.
        func round(_ v: CGFloat) -> CGFloat { (v * 100).rounded() / 100 }
        result = result.map { Drawing(kind: $0.kind, bounds: $0.bounds.isNull ? .null : CGRect(x: round($0.bounds.minX), y: round($0.bounds.minY), width: round($0.bounds.width), height: round($0.bounds.height)), opacity: $0.opacity, clip: $0.clip, isApart: $0.isApart) }
        #expect(saved.isEmpty, "a save is never restored", sourceLocation: sourceLocation)
        return result
    }
}
/// What the actions of a page say.
@MainActor final class Log { var words: [String] = []; func callAsFunction(_ word: String) { words.append(word) } }
