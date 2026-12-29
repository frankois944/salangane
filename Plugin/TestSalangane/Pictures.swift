import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The same screens of the example (`Gallery.swift`) on an iPhone and on Android, side by side: where each element is, what is drawn, and what changed on Android since the last time.
///
/// With Liquid Glass, on the newest iOS, then without, on iOS 18: what an Android that cannot draw the glass must look like.
struct Pictures: Side {
    let root: URL, settings: Settings, device: String, phone: Simulators.Phone, oldPhone: Simulators.Phone
    /// Keeps today's Android pictures as the reference.
    let records: Bool
    private static let id = "io.github.frankois944.salangane.example"

    /// The biggest gap allowed with the iPhone, for each screen, in light and in dark mode. `points`: for places, in points. `picture`: the part of what is drawn that may look different, in percent.
    ///
    /// Just above what is measured today, not goals: a better number should be written here.
    private struct Limit {
        let name: String, points: Double, picture: Double, why: String
        /// From before Liquid Glass.
        var isOld = false
        /// In the report, and in the names of the files.
        var title: String { isOld ? name + "-ios18" : name }
        /// Both themes of a screen must be as close to the iPhone.
        var themes: [Limit] { [self, Limit(name: name + "-dark", points: points, picture: picture, why: why, isOld: isOld)] }
    }
    private static let limits = [
        Limit(name: "stacks", points: 0.1, picture: 0.2, why: "No letter: everything must be the same."),
        Limit(name: "shapes", points: 0.1, picture: 1, why: "The iPhone starts the dashes of a rounded rectangle somewhere else, and its rounded corners are a little softer."),
        Limit(name: "drawing", points: 0.1, picture: 0.2, why: "No letter: everything must be the same."),
        Limit(name: "grid", points: 0.1, picture: 0.2, why: "No letter: everything must be the same."),
        Limit(name: "scroll", points: 0.1, picture: 0.2, why: "No letter: everything must be the same."),
        Limit(name: "views", points: 0.1, picture: 0.5, why: "Views of UIKit and of Android, without a letter. Only the rounded corners differ: the iPhone's are a little softer, as in the form."),
        Limit(name: "bar", points: 0.1, picture: 2, why: "The title has the font of the system. In the dark, the wide blur of the bar is a little lighter than the iPhone's, by 2 or 3 levels out of 255 more than what nobody sees."),
        Limit(name: "edge", points: 0.1, picture: 0.4, why: "The same font on both sides: only the smoothing of the letters differs."),
        Limit(name: "images", points: 0.3, picture: 0.3, why: "The same files on both sides, but a VectorDrawable is a whole number of dots."),
        Limit(name: "fonts", points: 0.4, picture: 1.5, why: "The same font on both sides: only the smoothing of the letters differs."),
        Limit(name: "texts", points: 0.1, picture: 7, why: "The same font on both sides: only the smoothing of the letters differs, and there is nothing else on this screen."),
        Limit(name: "buttons", points: 0.1, picture: 0.8, why: "The ends of the iPhone's capsules are a little softer than a half circle."),
        Limit(name: "controls", points: 0.1, picture: 1.2, why: "As for the buttons; segments, and the value of a menu, keep the font of the system."),
        Limit(name: "disabled", points: 0.1, picture: 0.8, why: "As for the controls."),
        Limit(name: "form", points: 0.1, picture: 0.5, why: "The corners of the iPhone's cards are a little softer."),
        Limit(name: "list", points: 0.1, picture: 0.8, why: "As for the form and the controls."),
        Limit(name: "symbols", points: 2, picture: 18, why: "Redrawn: Apple's may not leave its devices. Same place, not quite the same shape."),
        Limit(name: "system", points: 8, picture: 45, why: "Each system has its own font: other letters, more or less wide."),
    ].flatMap(\.themes)
    /// The same with iOS 18, for the ten screens Liquid Glass changed. The others only show places, files and letters, which it left alone.
    ///
    /// Android has its colors, not yet its shapes nor its sizes: these numbers say how far it still is, and must go down with each part that is drawn (`PLAN.md`, 4.10).
    private static let oldLimits = [
        Limit(name: "stacks", points: 0.1, picture: 0.2, why: "No letter: everything must be the same.", isOld: true),
        Limit(name: "shapes", points: 0.1, picture: 1, why: "As with Liquid Glass: the dashes, and rounded corners that are a little softer.", isOld: true),
        Limit(name: "drawing", points: 0.1, picture: 0.2, why: "No letter: everything must be the same.", isOld: true),
        Limit(name: "bar", points: 0.1, picture: 84, why: "The title bar is lower, so every row is higher; its glass is another one.", isOld: true),
        Limit(name: "edge", points: 0.1, picture: 50, why: "The rows are lower, and start further from the edge.", isOld: true),
        Limit(name: "buttons", points: 0.1, picture: 5, why: "The corners are not capsules.", isOld: true),
        Limit(name: "controls", points: 7.4, picture: 45, why: "Another switch, slider, stepper and segments.", isOld: true),
        Limit(name: "disabled", points: 7.4, picture: 45, why: "As for the controls.", isOld: true),
        Limit(name: "form", points: 37.1, picture: 33, why: "The rows are lower, the margins wider, the corners smaller, and the headers in capitals.", isOld: true),
        Limit(name: "list", points: 67.6, picture: 55, why: "As for the form and the controls.", isOld: true),
    ].flatMap(\.themes)

    private var folder: URL { root.appending(path: "Plugin/Tests/.build/gallery", directoryHint: .isDirectory) }
    private var references: URL { root.appending(path: "Plugin/Tests/References", directoryHint: .isDirectory) }

    func run() throws -> (text: String, passed: Bool) {
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Both at the same time: they share nothing.
        let sides = try both({ try self.iPhones() }, { try self.android() })
        // Each comparison looks at every dot, and needs no other one.
        let limits = Self.limits + Self.oldLimits, results = Results(count: limits.count)
        DispatchQueue.concurrentPerform(iterations: limits.count) { at in
            let limit = limits[at], apple = sides.0[limit.title], ours = sides.1[limit.title]
            results[at] = Result { if let apple, let ours { try self.compare(limit, apple, ours) } else { (["not taken"], 0, "") } }
        }
        let rows = try zip(limits, results.all).map { limit, result in (limit: limit, result: try result.get()) }
        let lines = rows.flatMap { limit, result in result.problems.map { "FAILED picture \(limit.title): \($0)" } }
        let report = folder.appending(path: "index.html")
        try ("<!doctype html><meta charset=utf-8><title>iPhone, Android, difference</title><style>body{font:15px system-ui;margin:2em}img{width:320px;border:1px solid #ccc;margin-right:1em}td,th{padding:0 1em;text-align:left}</style>"
            + [false, true].map { isOld in "<h1>\(isOld ? "Without Liquid Glass: iOS 18" : "With Liquid Glass")</h1>" + rows.filter { $0.limit.isOld == isOld }.sorted { $0.result.share > $1.result.share }.map(\.result.html).joined() }.joined()).write(to: report, atomically: true, encoding: .utf8)
        let failed = rows.count { !$0.result.problems.isEmpty }
        return ((lines + ["Pictures: \(rows.count - failed) passed, \(failed) failed, see \(report.path)"]).joined(separator: "\n"), lines.isEmpty)
    }

    private typealias Compared = (problems: [String], share: Double, html: String)
    /// Each comparison writes its own, from its own thread.
    private final class Results: @unchecked Sendable {
        private var kept: [Result<Compared, any Error>?], lock = NSLock()
        init(count: Int) { kept = Array(repeating: nil, count: count) }
        subscript(at: Int) -> Result<Compared, any Error>? { get { lock.withLock { kept[at] } } set { lock.withLock { kept[at] = newValue } } }
        var all: [Result<Compared, any Error>] { lock.withLock { kept.compactMap { $0 } } }
    }

    private func compare(_ limit: Limit, _ apple: Shot, _ ours: Shot) throws -> Compared {
        var problems: [String] = []
        // Places
        let names = Set(apple.places.keys).union(ours.places.keys).sorted()
        var worst = 0.0
        var places = ""
        for name in names {
            guard let a = apple.places[name], let b = ours.places[name] else { problems.append("\(name) is only on one side"); continue }
            let gap = zip(a, b).map { abs($0 - $1) }.max() ?? 0
            worst = max(worst, gap)
            if gap > limit.points { problems.append(String(format: "%@ is %.1f points away", name, gap)) }
            places += "<tr><td>\(name)</td><td>\(a.map { String(format: "%.1f", $0) }.joined(separator: " "))</td><td>\(b.map { String(format: "%.1f", $0) }.joined(separator: " "))</td><td>\(String(format: "%.1f", gap))</td></tr>"
        }
        // Picture
        let (share, difference) = apple.picture.compared(with: ours.picture)
        try difference.write(to: folder.appending(path: "\(limit.title)-difference.png"))
        if share > limit.picture { problems.append(String(format: "%.1f %% of the picture is different, more than %.1f %%", share, limit.picture)) }
        // Android's former picture: nothing should move.
        let reference = references.appending(path: "\(limit.title).png")
        if records {
            try FileManager.default.createDirectory(at: references, withIntermediateDirectories: true)
            try ours.picture.write(to: reference)
        } else if let before = Picture(contentsOf: reference) {
            let changed = before.compared(with: ours.picture, isSameDevice: true).share
            if changed > 0.1 { problems.append(String(format: "%.1f %% of Android's picture changed; if it is on purpose, --record", changed)) }
        } else { problems.append("no reference: --record") }
        return (problems, share, """
            <h2>\(limit.title) \(problems.isEmpty ? "" : "✗")</h2><p>\(String(format: "%.1f", share)) % different (limit \(limit.picture)), places up to \(String(format: "%.1f", worst)) points away. \(limit.why)</p><p>\(problems.joined(separator: "<br>"))</p>
            <img src="\(limit.title)-iphone.png"><img src="\(limit.title)-android.png"><img src="\(limit.title)-difference.png">
            <details><summary>Places: x y width height</summary><table><tr><th></th><th>iPhone</th><th>Android</th><th>gap</th></tr>\(places)</table></details>
            """)
    }

    private struct Shot: Sendable { let picture: Picture, places: [String: [Double]] }

    /// The same app on both iPhones: only the system changes.
    private func iPhones() throws -> [String: Shot] {
        let builds = root.appending(path: "Plugin/Tests/.build/example")
        let built = try start(URL(filePath: "/usr/bin/xcodebuild"), ["-project", root.appending(path: "Example/Example.xcodeproj").path, "-scheme", "Example", "-destination", "platform=iOS Simulator,id=\(phone.id)", "-derivedDataPath", builds.path, "build"], forXcode: true)
        guard built.status == 0 else { throw Failure(built.text.split(separator: "\n").filter { $0.contains("error:") }.joined(separator: "\n")) }
        let app = builds.appending(path: "Build/Products/Debug-iphonesimulator/Example.app")
        let (new, old) = try both({ try self.shots(phone, Self.limits, app) }, { try self.shots(oldPhone, Self.oldLimits, app) })
        return new.merging(old) { new, _ in new }
    }

    private func shots(_ phone: Simulators.Phone, _ limits: [Limit], _ app: URL) throws -> [String: Shot] {
        let xcrun = URL(filePath: "/usr/bin/xcrun")
        func simctl(_ arguments: String...) throws { let result = try start(xcrun, ["simctl"] + arguments, forXcode: true); guard result.status == 0 else { throw Failure("simctl \(arguments[0]) failed on \(phone.name)\n\(result.text.suffix(500))") } }
        // Already open is not a mistake.
        try start(xcrun, ["simctl", "bootstatus", phone.id, "-b"], forXcode: true)
        let isOld = limits.contains(where: \.isOld)
        let found = try start(xcrun, ["simctl", "ui", phone.id, "appearance"], forXcode: true).text.trimmingCharacters(in: .whitespacesAndNewlines)
        var theme = found
        defer {
            // The one of iOS 18 is only there for these pictures: left as it was found, and closed unless it was open.
            if isOld { _ = try? start(xcrun, ["simctl", "ui", phone.id, "appearance", found], forXcode: true) }
            if isOld, !phone.isOpen { _ = try? start(xcrun, ["simctl", "shutdown", phone.id], forXcode: true) }
        }
        try simctl("install", phone.id, app.path)
        let shots = try take("iphone", limits) { limit, picture in
            // An app that changes its theme when it opens makes iOS 18 forget where a page was scrolled. The other iPhone stays as it is: the common tests run on it at the same time.
            let wanted = limit.name.hasSuffix("-dark") ? "dark" : "light"
            if isOld, wanted != theme { try simctl("ui", phone.id, "appearance", wanted); theme = wanted }
            let output = folder.appending(path: "\(limit.title)-iphone.txt")
            try simctl("launch", "--terminate-running-process", "--stdout=\(output.path)", phone.id, Self.id, "-gallery", limit.name)
            return (output, { try simctl("io", phone.id, "screenshot", picture.path) })
        }
        try simctl("terminate", phone.id, Self.id)
        return shots
    }

    private func android() throws -> [String: Shot] {
        let built = try deploy(root.appending(path: "Example"), ["--device", device], settings)
        guard built.status == 0 else { throw Failure(built.text.split(separator: "\n").filter { $0.contains("error:") }.joined(separator: "\n")) }
        func adb(_ command: String) throws -> String { try start(settings.adb, ["-s", device, "shell", command]).text }
        // The choice goes through the app's own settings, put back at the end.
        let file = "files/settings.json", before = try adb("run-as \(Self.id) cat \(file) 2>/dev/null")
        defer {
            _ = try? adb("am force-stop \(Self.id)")
            _ = try? adb("run-as \(Self.id) sh -c '\(before.isEmpty ? "rm -f \(file)" : "echo \(Data(before.utf8).base64EncodedString()) | base64 -d > \(file)")'")
        }
        return try take("android", Self.limits + Self.oldLimits) { limit, picture in
            _ = try adb("am force-stop \(Self.id)")
            let text = Data("{\"gallery\":{\"text\":{\"_0\":\"\(limit.name)\"}}}".utf8).base64EncodedString()
            _ = try adb("run-as \(Self.id) sh -c 'echo \(text) | base64 -d > \(file)'")
            _ = try adb("logcat -c; am start -W -n \(Self.id)/.MainActivity --ez liquidGlass \(!limit.isOld)")
            let output = folder.appending(path: "\(limit.title)-android.txt")
            return (output, {
                try adb("logcat -d -v raw -s Swift").write(to: output, atomically: true, encoding: .utf8)
                let shot = Process()
                FileManager.default.createFile(atPath: picture.path, contents: nil)
                (shot.executableURL, shot.arguments, shot.standardOutput) = (settings.adb, ["-s", device, "exec-out", "screencap", "-p"], try FileHandle(forWritingTo: picture))
                try shot.run()
                shot.waitUntilExit()
            })
        }
    }

    /// Opens each screen, waits until two pictures in a row are the same, and keeps the part both sides share.
    private func take(_ side: String, _ limits: [Limit], _ open: (_ limit: Limit, _ picture: URL) throws -> (output: URL, shoot: () throws -> Void)) throws -> [String: Shot] {
        var shots: [String: Shot] = [:]
        for limit in limits {
            let file = folder.appending(path: "\(limit.title)-\(side)-whole.png"), (output, shoot) = try open(limit, file)
            var places: [String: [Double]] = [:]
            let picture: Picture
            do {
                picture = try settled(within: 300, pause: { Thread.sleep(forTimeInterval: 0.3) }) {
                    try shoot()
                    places = [:]
                    for line in ((try? String(contentsOf: output, encoding: .utf8)) ?? "").split(whereSeparator: \.isNewline) where line.hasPrefix("[place] ") {
                        let words = line.split(separator: " ")
                        if words.count == 6 { places[String(words[1])] = words[2...].compactMap { Double($0) } }
                    }
                    guard let canvas = places.removeValue(forKey: "canvas"), canvas.count == 4, var picture = Picture(contentsOf: file, canvas: CGRect(x: canvas[0], y: canvas[1], width: canvas[2], height: canvas[3])) else { return .noPlaces }
                    if let hole = places.removeValue(forKey: "hole"), hole.count == 4 { picture.erase(CGRect(x: hole[0] - canvas[0], y: hole[1] - canvas[1], width: hole[2], height: hole[3])) }
                    // The places are counted from the canvas, as the picture is cut to it.
                    for (name, place) in places { places[name] = [place[0] - canvas[0], place[1] - canvas[1], place[2], place[3]] }
                    // A single color is the screen iOS 18 shows while the app opens, longer than the newer ones.
                    return picture.isEmpty ? .blank : .picture(picture)
                }
            } catch {
                // The next ones would fail too, one by one.
                throw Failure("The screen \(limit.title) never showed up on \(side): \(error)")
            }
            shots[limit.title] = Shot(picture: picture, places: places)
            try picture.write(to: folder.appending(path: "\(limit.title)-\(side).png"))
            try? FileManager.default.removeItem(at: file)
        }
        return shots
    }
}

/// A picture of 320 × 480 points, two dots per point: finer details are only the smoothing of the edges, which each system does in its own way.
struct Picture: Sendable, Equatable {
    static let width = 640, height = 960
    /// Red, green, blue, unused.
    private var dots: [UInt8]

    private static func canvas(_ dots: UnsafeMutableRawPointer?) -> CGContext? {
        CGContext(data: dots, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    /// `canvas`: the part to keep, in points of the device. Without it, the whole file.
    init?(contentsOf file: URL, canvas: CGRect? = nil) {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil), var image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        if let canvas {
            // The canvas is centered in the page: its place says how wide the screen is.
            let scale = Double(image.width) / (canvas.minX * 2 + canvas.width)
            // On whole dots: a hair too far, and the picture would gain a line of what is around it.
            guard let part = image.cropping(to: CGRect(x: (canvas.minX * scale).rounded(), y: (canvas.minY * scale).rounded(), width: (canvas.width * scale).rounded(), height: (canvas.height * scale).rounded())) else { return nil }
            image = part
        }
        var dots = [UInt8](repeating: 0, count: Self.width * Self.height * 4)
        guard dots.withUnsafeMutableBytes({ bytes in
            guard let context = Self.canvas(bytes.baseAddress) else { return false }
            context.interpolationQuality = .high
            context.draw(image, in: CGRect(x: 0, y: 0, width: Self.width, height: Self.height))
            return true
        }) else { return nil }
        self.dots = dots
    }

    /// Leaves out what the system draws there, in points of the picture.
    mutating func erase(_ place: CGRect) {
        let dot = Double(Self.width) / 320, empty = background
        for y in max(Int(place.minY * dot), 0)..<min(Int(place.maxY * dot), Self.height) { for x in max(Int(place.minX * dot), 0)..<min(Int(place.maxX * dot), Self.width) {
            for part in 0..<3 { dots[(y * Self.width + x) * 4 + part] = empty[part] }
        } }
    }

    func write(to file: URL) throws {
        var copy = dots
        let image = copy.withUnsafeMutableBytes { Self.canvas($0.baseAddress)?.makeImage() }
        guard let image, let output = CGImageDestinationCreateWithURL(file as CFURL, UTType.png.identifier as CFString, 1, nil) else { throw Failure("\(file.path) cannot be written") }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output) else { throw Failure("\(file.path) cannot be written") }
    }

    /// The part of what is drawn that looks different, in percent, and a picture of it: the darker, the more different. An empty background does not count, otherwise a small mistake on a large page would hide in it.
    ///
    /// Where the color is the same all around, on both sides, it must be the same color. On an edge or a letter, which each system smooths in its own way, a dot counts if nothing close to it, half a point around, has its color on the other side.
    ///
    /// `isSameDevice`: it smooths its edges in the same way every time, so they must be the same too.
    func compared(with other: Picture, isSameDevice: Bool = false) -> (share: Double, difference: Picture) {
        var result = self, count = 0, drawn = 0
        let empty = background
        // Straight in the memory: this code runs without the optimizer, on millions of dots.
        dots.withUnsafeBufferPointer { a in other.dots.withUnsafeBufferPointer { b in empty.withUnsafeBufferPointer { empty in result.dots.withUnsafeMutableBufferPointer { result in
            func gap(_ a: UnsafeBufferPointer<UInt8>, _ i: Int, _ b: UnsafeBufferPointer<UInt8>, _ j: Int) -> Int { max(abs(Int(a[i]) - Int(b[j])), abs(Int(a[i + 1]) - Int(b[j + 1])), abs(Int(a[i + 2]) - Int(b[j + 2]))) }
            for y in 0..<Self.height { for x in 0..<Self.width {
                let here = (y * Self.width + x) * 4, straight = gap(a, here, b, here)
                if max(gap(a, here, empty, 0), gap(b, here, empty, 0)) > Self.flat { drawn += 1 }
                var worst = straight, limit = Self.flat
                // The same color needs no look around.
                if straight > 0, !isSameDevice {
                    var ours = 255, theirs = 255, change = 0
                    for v in max(y - 1, 0)...min(y + 1, Self.height - 1) { for u in max(x - 1, 0)...min(x + 1, Self.width - 1) {
                        let near = (v * Self.width + u) * 4
                        ours = min(ours, gap(a, here, b, near))
                        theirs = min(theirs, gap(b, here, a, near))
                        change = max(change, gap(a, here, a, near), gap(b, here, b, near))
                    } }
                    if change > Self.flat { (worst, limit) = (max(ours, theirs), Self.edge) }
                }
                if worst > limit { count += 1 }
                for part in 0..<3 { result[here + part] = UInt8(255 - worst) }
            } }
        } } } }
        return (100 * Double(count) / Double(max(drawn, 1)), result)
    }
    /// A difference of color nobody sees, out of 255, and the one that smoothing alone can make on an edge. With these, a screen moved by one point is 3 to 40 % different.
    private static let flat = 6, edge = 64
    /// Nothing is drawn: only one color.
    var isEmpty: Bool { stride(from: 4, to: dots.count, by: 4).allSatisfy { dots[$0] == dots[0] && dots[$0 + 1] == dots[1] && dots[$0 + 2] == dots[2] } }
    /// The most common color.
    private var background: [UInt8] {
        var counts: [UInt32: Int] = [:]
        for at in stride(from: 0, to: dots.count, by: 4) { counts[UInt32(dots[at]) << 16 | UInt32(dots[at + 1]) << 8 | UInt32(dots[at + 2]), default: 0] += 1 }
        let color = counts.max { $0.value < $1.value }?.key ?? 0
        return [UInt8(color >> 16 & 255), UInt8(color >> 8 & 255), UInt8(color & 255)]
    }
}

final class Kept<A, B>: @unchecked Sendable { var first: Result<A, any Error>?, second: Result<B, any Error>? }
/// Two things at once, each on a thread of its own: they wait for other programs.
func both<A: Sendable, B: Sendable>(_ first: @escaping @Sendable () throws -> A, _ second: @escaping @Sendable () throws -> B) throws -> (A, B) {
    let kept = Kept<A, B>(), group = DispatchGroup()
    group.enter()
    Thread.detachNewThread { kept.first = Result { try first() }; group.leave() }
    kept.second = Result { try second() }
    group.wait()
    return (try kept.first!.get(), try kept.second!.get())
}
