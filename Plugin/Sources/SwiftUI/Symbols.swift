import CoreGraphics

// Apple's symbols may not leave its devices: each one is redrawn here, in a 24-point square,
// or taken from Google's Material Icons (Apache 2.0 license).

@MainActor enum Symbols {
    /// A stroke of this width, or a filled surface without one.
    struct Part { let path: Path; let width: CGFloat? }
    private static var known: [String: [Part]] = [:], extents: [String: CGRect] = [:]

    /// Where Apple draws a symbol, in a font of 100 points: the place it takes, its baseline from the top, and its ink. Nothing of the drawing itself.
    struct Size { let width, height, baseline: CGFloat; let ink: CGRect }
    private static let sizes: [Substring: Size] = {
        let text = """
            arrow.clockwise 104 122.7 102 8.5 8.5 94.5 113.5|arrow.clockwise.circle.fill 117.3 117.3 93.7 8.5 8.5 108 108|arrow.counterclockwise 104 122.7 102 8.5 8.5 94.5 113.5|arrow.down 99 110 90 12.5 8.5 86.5 100.5|\
            arrow.down.circle.fill 117.3 117.3 93.7 8.5 8.5 108 108|arrow.down.right 97 90.3 80.3 12.5 9 84.5 81|arrow.down.to.line 99 118.7 94.3 12.5 8.5 86.5 109.5|arrow.left 115.3 92 81.3 12.5 8.5 103 82.5|\
            arrow.left.and.right.square 114.7 107.7 89 12.5 8.5 102.5 98.5|arrow.right 115.3 92 81.3 12.5 8.5 103 82.5|arrow.trianglehead.2.clockwise 117.3 138.7 104.7 8.5 9.5 108 128.5|\
            arrow.up.arrow.down 140 113 91.7 12.5 9 128 103|arrow.up.right 97 90.3 80 12.5 8.5 84.5 80.5|arrow.uturn.backward 117 109 89.7 12.5 8.5 104.5 99.5|backward.end.fill 115 92.3 81.3 12.5 8.5 103 83|\
            binoculars.fill 149.7 110.3 88.3 12.5 8.5 137 101|bolt.fill 96.7 130.7 101 13.5 10.5 82 119.5|cable.connector 57 129 100 12.5 31 44.5 120|calendar 122 107.7 89 12.5 8.5 110 98.5|\
            character.textbox 145 107.7 89 12.5 8.5 132.5 98.5|chart.bar.fill 147.7 109 90 12.5 8.5 135 100|chart.xyaxis.line 129.7 108 88.7 12.5 8.5 117.5 99|checkmark 109 101.3 84.7 12.5 8.5 96.5 92|\
            checkmark.circle.fill 117.3 117.3 93.7 8.5 8.5 108 108|checkmark.seal.fill 128.7 131.7 101.3 8.5 10 119.5 121|chevron.backward 73 102.7 86.7 6 8.5 53.5 93|chevron.down 109.7 65.3 66 12.5 8.5 97.5 56|\
            chevron.left 73 102.7 86.7 6 8.5 53.5 93|chevron.right 73 102.7 86.7 18.5 8.5 66 93|chevron.up 109.7 65.3 70 12.5 8.5 97.5 56|chevron.up.chevron.down 89.7 112 91.3 12.5 8.5 77.5 102.5|\
            circle 117.3 117.3 93.7 8.5 8.5 108 108|circle.dotted 117.3 116.7 93.3 8.5 8.5 108 107.5|circle.fill 117.3 117.3 93.7 8.5 8.5 108 108|crown.fill 150 113.3 95 12.5 8.5 137.5 104|ear 96 122 97.3 12.5 8.5 87.5 112.5|\
            ear.fill 96 122 97.3 12.5 8.5 87.5 112.5|ear.trianglebadge.exclamationmark 96.3 130 97 12.5 8.5 96.5 114.5|ellipsis 109 36 53.3 8.5 8.5 99.5 27|equal 92.7 57 63.7 12.5 8.5 80.5 48|\
            eraser.fill 118.7 117 93.7 11.5 9.5 107.5 105.5|exclamationmark.circle.fill 117.3 117.3 93.7 8.5 8.5 108 108|exclamationmark.triangle.fill 122.3 110.7 90.7 10 8.5 112.5 101.5|\
            eye.fill 152.7 100.7 85.3 10 8.5 142.5 91.5|figure.run 107 125.7 98 12.5 8.5 94 115.5|figure.walk 94 132 100.7 12.5 8.5 81.5 120|flag.checkered 112.7 113.7 92 15.5 8.5 102 104.5|\
            flag.fill 112.7 113.7 92 15.5 8.5 102 104.5|flame.fill 99 123.3 101.3 8.5 8.5 90 114|gamecontroller.fill 166 106.3 88.3 12.5 8.5 153.5 97|gearshape.fill 119.7 120 95.3 8.5 8.5 110.5 110.5|\
            graduationcap.fill 156 135.7 91.7 12.5 8.5 143.5 126.5|hand.point.up.fill 94.7 117.3 93.7 8.5 8.5 85.5 108|hand.raised.fill 118.3 122.3 98 24 8.5 102 113|\
            hand.raised.fingers.spread.fill 120.3 122.3 98 18.5 8.5 102 113|hand.tap.fill 111.7 128 106 8.5 8.5 102.5 116|hands.clap.fill 152.7 148 106.7 8.5 9 143 127.5|hare.fill 171.3 123 100 12.5 8.5 158.5 114|\
            highlighter 126 122 96 12.5 9.5 113.5 112.5|hourglass 82 107.7 89 12.5 8.5 69.5 98|ipad.landscape 140 107.7 89 12.5 8.5 127.5 98.5|lightbulb.fill 90.3 131 102.3 12.5 8.5 78 122|\
            list.bullet 123.3 89 79.7 12.5 8.5 111 80|lock.fill 94.3 113.7 93.3 13.5 8.5 80 104|magnifyingglass 118.3 114 92 11 8.5 106.5 105|medal.fill 118.3 128 99 12.5 8.5 105 118.5|metronome 122.3 110.7 90.7 10 8.5 112 101|\
            metronome.fill 122.7 110.7 90.7 10 8.5 112 101.5|mic 100 122.3 99.7 15 8.5 85 113|mic.fill 100 121.7 99 15 8.5 85 112.5|mic.slash.fill 99.7 121.7 99 9 8.5 92 112.5|minus 105.3 26.3 48.3 12.5 8.5 93 17.5|\
            music.note 84.3 116.7 92.7 12.5 9 72 107.5|music.note.list 124.7 116.7 92.7 12.5 9 113 107|music.quarternote.3 135.7 115 92.7 12.5 8.5 123.5 106|note.text 122 107.7 89 12.5 8.5 110 98.5|\
            paintpalette.fill 135 115.7 93.7 8.5 8.5 126 106.5|pause.fill 84.3 98.7 84.7 12.5 8.5 72 89|pencil 100.3 96.3 83.3 11.5 9 89 86.5|pencil.and.scribble 153.7 110 82 9 9 142.5 96.5|pencil.tip 82 110 90 10 8.5 71.5 101|\
            person.3.fill 209.3 112.3 88 12.5 8.5 196.5 96.5|person.fill 107 105.7 88 12.5 8.5 94.5 96.5|pianokeys 140 107.7 89 12.5 8.5 127.5 98.5|play.fill 87.3 99.7 85 12.5 8.5 85.5 90.5|plus 105.3 98.3 84.3 12.5 8.5 93 89|\
            point.topleft.down.to.point.bottomright.curvepath.fill 110.7 123.3 96.7 12.5 8.5 98.5 114|questionmark 78 111 90.3 12.5 8.5 65.5 101.5|questionmark.circle.fill 117.3 117.3 93.7 8.5 8.5 108 108|\
            questionmark.folder.fill 135.7 107.3 89.3 12.5 8.5 123.5 98|record.circle 117.3 117.3 93.7 8.5 8.5 108 108|scope 136.7 136.7 103.3 8.5 8.5 127 127|shuffle 137 106.3 88.3 12.5 8.5 124.5 97|\
            slider.horizontal.3 123.3 100.3 85.3 12.5 8.5 111 91|sparkles 111 129 104.3 10 8.5 100.5 120|speaker.fill 100 104 87 15 8.5 73 94.5|speaker.slash.fill 100 122.7 93 5 14.5 96 106.5|\
            speaker.wave.2.fill 139 104 87 15 8.5 124 94.5|speaker.wave.3.fill 161.7 113.3 92 15 9 146 103.5|square.and.arrow.up 111.3 134.7 111 12.5 16 99 126|star.fill 128.7 122 101.3 10 8.5 118.5 112|\
            stop.fill 104.3 97.3 83.7 12.5 8.5 92 88|target 117.3 117.3 93.7 8.5 8.5 108 108|text.magnifyingglass 118.3 114 92 11 8.5 106.5 105|textformat 136.7 90 80.3 12.5 8.5 124.5 80.5|\
            tortoise.fill 186 98.3 76 12.5 8.5 173.5 89|trash 109.3 126.7 103 7.5 8.5 102 117|trash.fill 109.3 126.7 103 7.5 8.5 102 117|trophy 120.3 124.7 97.3 12.5 8.5 108 115.5|trophy.fill 120.3 124.7 97.3 12.5 8.5 108 115.5|\
            tuningfork 126 121 95.7 11 9 114 112|waveform 114.7 120 95.3 12.5 8.5 102.5 110.5|wifi.slash 132 120.7 103 11.5 15 120 106|xmark 102.3 96 83 12.5 9 90 86.5|xmark.circle.fill 117.3 117.3 93.7 8.5 8.5 108 108
            """
        return Dictionary(uniqueKeysWithValues: text.split(separator: "|").map { line in
            let words = line.split(separator: " "), n = words.dropFirst().map { CGFloat(Double(String($0))!) }
            return (words[0], Size(width: n[0], height: n[1], baseline: n[2], ink: CGRect(x: n[3], y: n[4], width: n[5] - n[3], height: n[6] - n[4])))
        })
    }()
    static func size(_ name: String) -> Size { sizes[Substring(name)] ?? sizes["circle.dotted"]! }
    /// What our own drawing covers, the width of its strokes included.
    static func extent(_ name: String) -> CGRect {
        if let extent = extents[name] { return extent }
        var low = CGPoint(x: CGFloat.infinity, y: .infinity), high = CGPoint(x: -CGFloat.infinity, y: -.infinity)
        for part in parts(name) {
            let rect = part.path.boundingRect, side = (part.width ?? 0) / 2
            low = CGPoint(x: min(low.x, rect.minX - side), y: min(low.y, rect.minY - side))
            high = CGPoint(x: max(high.x, rect.maxX + side), y: max(high.y, rect.maxY + side))
        }
        let extent = CGRect(x: low.x, y: low.y, width: high.x - low.x, height: high.y - low.y)
        extents[name] = extent
        return extent
    }

    static func parts(_ name: String) -> [Part] {
        if let parts = known[name] { return parts }
        let parts = (drawings[name] ?? drawings["circle.dotted"]!).split(separator: "|").map { text -> Part in
            // "2:M4,12…": a stroke 2 wide.
            if let colon = text.firstIndex(of: ":") { return Part(path: parse(text[text.index(after: colon)...]), width: CGFloat(Double(text[..<colon]) ?? 2)) }
            return Part(path: parse(text), width: nil)
        }
        known[name] = parts
        return parts
    }

    /// The SVG path language, arcs included.
    static func parse(_ text: Substring) -> Path {
        var path = Path(), scanner = Array(text.utf8)[...], point = CGPoint.zero, start = CGPoint.zero, control: CGPoint?, command: UInt8 = 0
        func isNumber(_ c: UInt8) -> Bool { (48...57).contains(c) || c == 45 || c == 46 || c == 43 }
        func skip() { while let c = scanner.first, c == 32 || c == 44 || c == 10 { scanner.removeFirst() } }
        func number() -> CGFloat {
            skip()
            var digits: [UInt8] = [], hasDot = false
            while let c = scanner.first, isNumber(c) {
                if c == 45 || c == 43, !digits.isEmpty { break }
                if c == 46 { if hasDot { break }; hasDot = true }
                digits.append(c); scanner.removeFirst()
            }
            return CGFloat(Double(String(decoding: digits, as: UTF8.self)) ?? 0)
        }
        func flag() -> Bool { skip(); return scanner.popFirst() == 49 }
        func pair(_ relative: Bool) -> CGPoint { let x = number(), y = number(); return relative ? CGPoint(x: point.x + x, y: point.y + y) : CGPoint(x: x, y: y) }
        while true {
            skip()
            guard let c = scanner.first else { break }
            if !isNumber(c) { command = c; scanner.removeFirst() } else if command == 0 { break }
            let relative = command > 96
            var next: CGPoint?
            switch command | 32 {
            case 109: point = pair(relative); start = point; path.move(to: point); command = relative ? 108 : 76
            case 108: point = pair(relative); path.addLine(to: point)
            case 104: let x = number(); point.x = relative ? point.x + x : x; path.addLine(to: point)
            case 118: let y = number(); point.y = relative ? point.y + y : y; path.addLine(to: point)
            case 99, 115:
                let a = command | 32 == 99 ? pair(relative) : control.map { CGPoint(x: 2 * point.x - $0.x, y: 2 * point.y - $0.y) } ?? point
                let b = pair(relative), end = pair(relative)
                path.addCurve(to: end, control1: a, control2: b); point = end; next = b
            case 113: let a = pair(relative), end = pair(relative); path.addQuadCurve(to: end, control: a); point = end
            case 97:
                let rx = number(), _ = number(), _ = number(), large = flag(), sweep = flag(), end = pair(relative)
                arc(&path, from: point, to: end, radius: rx, large: large, sweep: sweep); point = end
            case 122: path.closeSubpath(); point = start; command = 0
            default: return path
            }
            control = next
        }
        return path
    }
    private static func arc(_ path: inout Path, from a: CGPoint, to b: CGPoint, radius: CGFloat, large: Bool, sweep: Bool) {
        let dx = b.x - a.x, dy = b.y - a.y, d = hypot(dx, dy), r = max(radius, d / 2)
        guard d > 0 else { return }
        let h = max(r * r - d * d / 4, 0).squareRoot() * (large == sweep ? -1 : 1), center = CGPoint(x: (a.x + b.x) / 2 - dy / d * h, y: (a.y + b.y) / 2 + dx / d * h)
        path.addArc(center: center, radius: r, startAngle: .radians(atan2(a.y - center.y, a.x - center.x)), endAngle: .radians(atan2(b.y - center.y, b.x - center.x)), clockwise: !sweep)
    }

    private static let disc = "M12,2a10,10 0 1 1 0,20a10,10 0 1 1 0,-20z", ring = "2:M12,3a9,9 0 1 1 0,18a9,9 0 1 1 0,-18"
    private static let star = "M12,17.27L18.18,21l-1.64,-7.03L22,9.24l-7.19,-0.61L12,2 9.19,8.63 2,9.24l5.46,4.73L5.82,21z"
    private static let mic = "M12,14c1.66,0 2.99,-1.34 2.99,-3L15,5c0,-1.66 -1.34,-3 -3,-3S9,3.34 9,5v6c0,1.66 1.34,3 3,3zM17.3,11c0,3 -2.54,5.1 -5.3,5.1S6.7,14 6.7,11H5c0,3.41 2.72,6.23 6,6.72V21h2v-3.28c3.28,-0.48 6,-3.3 6,-6.72h-1.7z"
    private static let warning = "M1,21h22L12,2 1,21zM13,18h-2v-2h2v2zM13,14h-2v-4h2v4z"
    private static let note = "M12,3v10.55c-0.59,-0.34 -1.27,-0.55 -2,-0.55 -2.21,0 -4,1.79 -4,4s1.79,4 4,4 4,-1.79 4,-4V7h4V3h-6z"
    private static let trash = "M6,19c0,1.1 0.9,2 2,2h8c1.1,0 2,-0.9 2,-2V7H6v12zM19,4h-3.5l-1,-1h-5l-1,1H5v2h14V4z"
    private static let restart = "M12,5V1L7,6l5,5V7c3.31,0 6,2.69 6,6s-2.69,6 -6,6 -6,-2.69 -6,-6H4c0,4.42 3.58,8 8,8s8,-3.58 8,-8 -3.58,-8 -8,-8z"
    private static let metronome = "2:M9,3h6l4,18H5zM12,15L18,5M6.5,15h11"
    private static let person = "M12,12c2.21,0 4,-1.79 4,-4s-1.79,-4 -4,-4 -4,1.79 -4,4 1.79,4 4,4zM12,14c-2.67,0 -8,1.34 -8,4v2h16v-2c0,-2.66 -5.33,-4 -8,-4z"
    private static let hare = "M7,20c-3,0 -5,-1.6 -5,-4c0,-3 2.6,-5.2 6,-5.2h4.2L9.5,3.6C9.2,2.4 10.8,2 11.4,3l3.2,5.4L14.4,2.8c0,-1.2 1.6,-1.3 1.9,-0.2l1.4,6.2c2.4,0.6 4.3,2.2 4.3,4.2c0,1.6 -1.4,2.4 -3.4,2.6L20,20h-4l-2,-3h-3l1,3z"
    private static let tortoise = "M3,15c0,-5 3.4,-8 7.5,-8s7.5,3 7.5,7h0.6c0.3,-1.6 0.4,-4 2,-4.6c1.6,-0.6 2.9,0.6 2.9,2.2c0,2.4 -2,4.8 -4.5,5.4l1,3h-3.4l-1,-2.6H8.4L7.4,20H4l1,-3.2C3.6,16.6 3,16 3,15z"
    private static let ear = "M17,20c-0.29,0 -0.56,-0.06 -0.76,-0.15 -0.71,-0.37 -1.21,-0.88 -1.71,-2.38 -0.51,-1.56 -1.47,-2.29 -2.39,-3 -0.79,-0.61 -1.61,-1.24 -2.32,-2.53C9.29,10.98 9,9.93 9,9c0,-2.8 2.2,-5 5,-5s5,2.2 5,5h2c0,-3.93 -3.07,-7 -7,-7S7,5.07 7,9c0,1.26 0.38,2.65 1.07,3.9 0.91,1.65 1.98,2.48 2.85,3.15 0.81,0.62 1.39,1.07 1.71,2.05 0.6,1.82 1.37,2.84 2.73,3.55 0.51,0.23 1.07,0.35 1.64,0.35 2.21,0 4,-1.79 4,-4h-2c0,1.1 -0.9,2 -2,2zM11.5,9c0,1.38 1.12,2.5 2.5,2.5s2.5,-1.12 2.5,-2.5 -1.12,-2.5 -2.5,-2.5 -2.5,1.12 -2.5,2.5z"
    private static let hand = "M23,5.5V20c0,2.2 -1.8,4 -4,4h-7.3c-1.08,0 -2.1,-0.43 -2.85,-1.19L1,14.83s1.26,-1.23 1.3,-1.25c0.22,-0.19 0.49,-0.29 0.79,-0.29 0.22,0 0.42,0.06 0.6,0.16 0.04,0.01 4.31,2.46 4.31,2.46V4c0,-0.83 0.67,-1.5 1.5,-1.5S11,3.17 11,4v7h1V1.5c0,-0.83 0.67,-1.5 1.5,-1.5S15,0.67 15,1.5V11h1V2.5c0,-0.83 0.67,-1.5 1.5,-1.5s1.5,0.67 1.5,1.5V11h1V5.5c0,-0.83 0.67,-1.5 1.5,-1.5s1.5,0.67 1.5,1.5z"
    private static let finger = "M9,11.24V7.5C9,6.12 10.12,5 11.5,5S14,6.12 14,7.5v3.74c1.21,-0.81 2,-2.18 2,-3.74C16,5.01 13.99,3 11.5,3S7,5.01 7,7.5c0,1.56 0.79,2.93 2,3.74zM18.84,15.87l-4.54,-2.26c-0.17,-0.07 -0.35,-0.11 -0.54,-0.11H13v-6c0,-0.83 -0.67,-1.5 -1.5,-1.5S10,6.67 10,7.5v10.74l-3.43,-0.72c-0.08,-0.01 -0.15,-0.03 -0.24,-0.03 -0.31,0 -0.59,0.13 -0.79,0.33l-0.79,0.8 4.94,4.94c0.27,0.27 0.65,0.44 1.06,0.44h6.79c0.75,0 1.33,-0.55 1.44,-1.28l0.75,-5.27c0.01,-0.07 0.02,-0.14 0.02,-0.2 0,-0.62 -0.38,-1.16 -0.91,-1.38z"
    private static let walk = "M13.5,5.5c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2 -2,0.9 -2,2 0.9,2 2,2zM9.8,8.9L7,23h2.1l1.8,-8 2.1,2v6h2v-7.5l-2.1,-2 0.6,-3C14.8,12 16.8,13 19,13v-2c-1.9,0 -3.5,-1 -4.3,-2.4l-1,-1.6c-0.4,-0.6 -1,-1 -1.7,-1 -0.3,0 -0.5,0.1 -0.8,0.1L6,8.3V13h2V9.6l1.8,-0.7"
    private static let pencil = "M3,17.25V21h3.75L17.81,9.94l-3.75,-3.75L3,17.25zM20.71,7.04c0.39,-0.39 0.39,-1.02 0,-1.41l-2.34,-2.34c-0.39,-0.39 -1.02,-0.39 -1.41,0l-1.83,1.83 3.75,3.75 1.83,-1.83z"
    private static let speaker = "M3,9v6h4l5,5V4L7,9H3z", glass = "2:M10,4a6,6 0 1 1 0,12a6,6 0 1 1 0,-12M14.5,14.5L21,21"
    private static let flag = "M14.4,6L14,4H5v17h2v-7h5.6l0.4,2h7V6z"

    static let drawings: [String: String] = [
        "circle": "2:M21,12a9,9 0 1 1 -18,0a9,9 0 1 1 18,0z", "equal": "3:M5,9H19M5,15H19", "questionmark": "2.6:M8,8.5C8,6 9.7,4.5 12,4.5S16,6 16,8.3C16,11.2 12,11.3 12,14.5M12,19.2h0.1",
        "target": "2:M21,12a9,9 0 1 1 -18,0a9,9 0 1 1 18,0z|2:M17,12a5,5 0 1 1 -10,0a5,5 0 1 1 10,0z|M13.6,12a1.6,1.6 0 1 1 -3.2,0a1.6,1.6 0 1 1 3.2,0z",
        "textformat": "2.4:M2.5,18.5L7.5,5.5L12.5,18.5M4.3,14H10.7|2.2:M21,10.5V18.5M21,14.5a3.2,3.6 0 1 1 -6.4,0a3.2,3.6 0 1 1 6.4,0z",
        "trophy": "1.8:M7,4H17V10a5,5 0 0 1 -10,0zM7,6H4V7.5C4,9.6 5.3,11 7.3,11.3M17,6H20V7.5C20,9.6 18.7,11 16.7,11.3M12,15V20M8,20H16",
        "highlighter": "1.8:M9,14L17.5,4L21,7L12.5,17zM9,14L7,18.5L12.5,17M3,21H14", "calendar": "2:M4,6H20V20H4zM4,10.5H20M8,3.5V7M16,3.5V7",
        "star.fill": star, "circle.fill": disc, "checkmark": "1.8:M4.5,12.5L10,18L20,6.5",
        "checkmark.circle.fill": disc + "M10,17l-5,-5 1.41,-1.41L10,14.17l7.59,-7.59L19,8l-9,9z",
        "checkmark.seal.fill": "M23,12l-2.44,-2.79 0.34,-3.69 -3.61,-0.82 -1.89,-3.2L12,2.96 8.6,1.5 6.71,4.69 3.1,5.5l0.34,3.7L1,12l2.44,2.79 -0.34,3.7 3.61,0.82L8.6,22.5l3.4,-1.47 3.4,1.46 1.89,-3.19 3.61,-0.82 -0.34,-3.69L23,12zM10,17l-4,-4 1.41,-1.41L10,14.17l6.59,-6.59L18,9l-8,8z",
        "pianokeys": "M4,4h16c1.1,0 2,0.9 2,2v12c0,1.1 -0.9,2 -2,2H4c-1.1,0 -2,-0.9 -2,-2V6c0,-1.1 0.9,-2 2,-2zM4,6v12h3.4v-5H6V6zM9,6v7H8.4v5h7.2v-5H15V6h-2.2v7h-1.6V6zM18,6v7h-1.4v5H20V6z",
        "play.fill": "M8,5v14l11,-7z", "pause.fill": "M6,19h4V5H6v14zM14,5v14h4V5h-4z", "stop.fill": "M6,6h12v12H6z",
        "backward.end.fill": "M6,6h2v12H6zM9.5,12l8.5,6V6z", "record.circle": ring + "|M12,8a4,4 0 1 1 0,8a4,4 0 1 1 0,-8z",
        "speaker.fill": speaker, "speaker.wave.2.fill": speaker + "|1.8:M14.5,9a4,4 0 0 1 0,6M17,6.2a8,8 0 0 1 0,11.6",
        "speaker.wave.3.fill": speaker + "|1.6:M14,9.4a4,4 0 0 1 0,5.2M16.4,7a7.4,7.4 0 0 1 0,10M18.8,4.8a10.6,10.6 0 0 1 0,14.4",
        "speaker.slash.fill": speaker + "|2:M15,9l6,6M21,9l-6,6",
        "exclamationmark.triangle.fill": warning, "exclamationmark.circle.fill": disc + "M11,7h2v7h-2zM11,15.5h2v2h-2z",
        "chart.xyaxis.line": "2:M4,3v17h17M7.5,15l4,-5 3.5,3 5,-7", "chart.bar.fill": "M4,13h4v7H4zM10,8h4v12h-4zM16,4h4v16h-4z",
        "arrow.counterclockwise": restart, "arrow.clockwise": "M12,5V1l5,5l-5,5V7c-3.31,0 -6,2.69 -6,6s2.69,6 6,6 6,-2.69 6,-6h2c0,4.42 -3.58,8 -8,8s-8,-3.58 -8,-8 3.58,-8 8,-8z",
        "arrow.clockwise.circle.fill": disc + "M12,7V4.5l4,3.7l-4,3.7V9c-2.2,0 -3.6,1.5 -3.6,3.4S9.9,16 12,16s3.6,-1.5 3.6,-3.6h2c0,3.2 -2.4,5.6 -5.6,5.6s-5.6,-2.4 -5.6,-5.6S8.8,7 12,7z",
        "arrow.trianglehead.2.clockwise": "2:M5,10a7.4,7.4 0 0 1 13,-2M19,14a7.4,7.4 0 0 1 -13,2M18.4,3.6v4.6h-4.6M5.6,20.4v-4.6h4.6",
        "lightbulb.fill": "M9,21c0,0.55 0.45,1 1,1h4c0.55,0 1,-0.45 1,-1v-1H9v1zM12,2C8.14,2 5,5.14 5,9c0,2.38 1.19,4.47 3,5.74V17c0,0.55 0.45,1 1,1h6c0.55,0 1,-0.45 1,-1v-2.26c1.81,-1.27 3,-3.36 3,-5.74 0,-3.86 -3.14,-7 -7,-7z",
        "arrow.right": "1.7:M4,12h15M13,6l6,6l-6,6", "arrow.left": "1.7:M20,12H5M11,6l-6,6l6,6", "arrow.down": "1.7:M12,4v15M6,13l6,6l6,-6",
        "arrow.up.right": "1.7:M6,18L18,6M9,6h9v9", "arrow.down.right": "1.7:M6,6l12,12M18,9v9H9", "arrow.up.arrow.down": "2:M8,20V5M4.5,8.5L8,5l3.5,3.5M16,4v15M12.5,15.5L16,19l3.5,-3.5",
        "arrow.down.to.line": "2.2:M12,3v12M7,10.5l5,5l5,-5M5,20h14", "arrow.down.circle.fill": disc + "M11,7h2v6.2l2.6,-2.6L17,12l-5,5l-5,-5l1.4,-1.4L11,13.2z",
        "arrow.uturn.backward": "2.2:M9,19h5.5a5,5 0 0 0 0,-10H5M9,5L5,9l4,4", "arrow.left.and.right.square": "2:M4,4h16v16H4zM7,12h10M9.5,9.5L7,12l2.5,2.5M14.5,9.5L17,12l-2.5,2.5",
        "chevron.right": "1.8:M9,5l7,7l-7,7", "chevron.left": "1.8:M15,5l-7,7l7,7", "chevron.backward": "1.8:M15,5l-7,7l7,7", "chevron.up": "1.8:M5,15l7,-7l7,7", "chevron.down": "1.8:M5,9l7,7l7,-7", "chevron.up.chevron.down": "2.2:M8,9l4,-4l4,4M8,15l4,4l4,-4",
        "trophy.fill": "M19,5h-2V3H7v2H5C3.9,5 3,5.9 3,7v1c0,2.55 1.92,4.63 4.39,4.94C8.02,14.44 9.37,15.57 11,15.9V19H7v2h10v-2h-4v-3.1c1.63,-0.33 2.98,-1.46 3.61,-2.96C19.08,12.63 21,10.55 21,8V7C21,5.9 20.1,5 19,5zM5,8V7h2v3.82C5.84,10.4 5,9.3 5,8zM19,8c0,1.3 -0.84,2.4 -2,2.82V7h2V8z",
        "medal.fill": "M7,2h4l1.5,4L14,2h3l-2.6,7.2a6.6,6.6 0 1 1 -4.8,0zM12,11.5l-1.1,2.4l-2.6,0.3l1.9,1.8l-0.5,2.6l2.3,-1.3l2.3,1.3l-0.5,-2.6l1.9,-1.8l-2.6,-0.3z",
        "crown.fill": "M5,16L3,5l5.5,5L12,4l3.5,6L21,5l-2,11H5zM19,19c0,0.6 -0.4,1 -1,1H6c-0.6,0 -1,-0.4 -1,-1v-1h14v1z",
        "trash": "1.9:M6.5,7.5l1,12.5h9l1,-12.5M4,6.5h16M9.5,6V3.8h5V6M10.3,10.5v6.5M13.7,10.5v6.5", "trash.fill": trash,
        "music.note": note, "music.note.list": "M15,6H3v2h12V6zM15,10H3v2h12v-2zM3,16h8v-2H3v2zM17,6v8.18c-0.31,-0.11 -0.65,-0.18 -1,-0.18 -1.66,0 -3,1.34 -3,3s1.34,3 3,3 3,-1.34 3,-3V8h3V6h-5z",
        "music.quarternote.3": "M4,15.5a2,1.6 0 1 0 2,1.6V7H4.8v8.6zM11,13.5a2,1.6 0 1 0 2,1.6V5h-1.2v8.6zM18,11.5a2,1.6 0 1 0 2,1.6V3h-1.2v8.6z",
        "note.text": "M4,4h16v11l-5,5H4zM7,8v1.6h10V8zM7,12v1.6h7V12z", "mic.fill": mic, "mic": mic,
        "mic.slash.fill": "M19,11h-1.7c0,0.74 -0.16,1.43 -0.43,2.05l1.23,1.23c0.56,-0.98 0.9,-2.09 0.9,-3.28zM14.98,11.17c0,-0.06 0.02,-0.11 0.02,-0.17V5c0,-1.66 -1.34,-3 -3,-3S9,3.34 9,5v0.18l5.98,5.99zM4.27,3L3,4.27l6.01,6.01V11c0,1.66 1.33,3 2.99,3 0.22,0 0.44,-0.03 0.65,-0.08l1.66,1.66c-0.71,0.33 -1.5,0.52 -2.31,0.52 -2.76,0 -5.3,-2.1 -5.3,-5.1H5c0,3.41 2.72,6.23 6,6.72V21h2v-3.28c0.91,-0.13 1.77,-0.45 2.54,-0.9L19.73,21 21,19.73 4.27,3z",
        "metronome": metronome, "metronome.fill": "M8.5,2.5h7L20,21H4zM11,14h1.4l6.8,-9.6l-1.4,-1z", "tortoise.fill": tortoise, "hare.fill": hare,
        "figure.walk": walk, "figure.run": "M13.49,5.48c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2 -2,0.9 -2,2 0.9,2 2,2zM9.89,19.38l1,-4.4 2.1,2v6h2v-7.5l-2.1,-2 0.6,-3c1.3,1.5 3.3,2.5 5.5,2.5v-2c-1.9,0 -3.5,-1 -4.3,-2.4l-1,-1.6c-0.4,-0.6 -1,-1 -1.7,-1 -0.3,0 -0.5,0.1 -0.8,0.1l-5.2,2.2v4.7h2v-3.4l1.8,-0.7 -1.6,8.1 -4.9,-1 -0.4,2 7,1.4z",
        "waveform": "2.2:M4,10v4M8,6v12M12,3v18M16,7v10M20,10v4", "slider.horizontal.3": "2:M3,6h9M18,6h3M3,12h3M12,12h9M3,18h9M18,18h3M15,3.6a2.4,2.4 0 1 1 0,4.8a2.4,2.4 0 1 1 0,-4.8M9,9.6a2.4,2.4 0 1 1 0,4.8a2.4,2.4 0 1 1 0,-4.8M15,15.6a2.4,2.4 0 1 1 0,4.8a2.4,2.4 0 1 1 0,-4.8",
        "scope": "2:M12,5a7,7 0 1 1 0,14a7,7 0 1 1 0,-14M12,2v6M12,16v6M2,12h6M16,12h6",
        "lock.fill": "M18,8h-1V6c0,-2.76 -2.24,-5 -5,-5S7,3.24 7,6v2H6c-1.1,0 -2,0.9 -2,2v10c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2V10c0,-1.1 -0.9,-2 -2,-2zM12,17c-1.1,0 -2,-0.9 -2,-2s0.9,-2 2,-2 2,0.9 2,2 -0.9,2 -2,2zM15.1,8H8.9V6c0,-1.71 1.39,-3.1 3.1,-3.1 1.71,0 3.1,1.39 3.1,3.1v2z",
        "flag.fill": flag, "flag.checkered": "2:M5,21V3h15v11H5|M5,3h5v3.7H5zM15,3h5v3.7h-5zM10,6.7h5v3.6h-5zM5,10.3h5V14H5zM15,10.3h5V14h-5z",
        "cable.connector": "M9,2h6v5h1.5v7H13v3.5c0,2.6 3,2.6 3,0h2c0,5 -7,5 -7,0V14H7.5V7H9z", "xmark": "1.8:M6,6l12,12M18,6L6,18",
        "xmark.circle.fill": disc + "M17,15.59L15.59,17 12,13.41 8.41,17 7,15.59 10.59,12 7,8.41 8.41,7 12,10.59 15.59,7 17,8.41 13.41,12 17,15.59z",
        "magnifyingglass": glass, "text.magnifyingglass": "1.9:M3,5h11M3,10h5M3,15h5M15,9a4.4,4.4 0 1 1 0,8.8a4.4,4.4 0 1 1 0,-8.8M18.3,16.8L22,20.5",
        "sparkles": "M10,4l1.8,5.2L17,11l-5.2,1.8L10,18l-1.8,-5.2L3,11l5.2,-1.8zM18.5,14l0.9,2.6l2.6,0.9l-2.6,0.9l-0.9,2.6l-0.9,-2.6l-2.6,-0.9l2.6,-0.9zM18,2l0.7,2.3l2.3,0.7l-2.3,0.7l-0.7,2.3l-0.7,-2.3l-2.3,-0.7l2.3,-0.7z",
        "questionmark.circle.fill": disc + "M13,19h-2v-2h2v2zM15.07,11.25l-0.9,0.92C13.45,12.9 13,13.5 13,15h-2v-0.5c0,-1.1 0.45,-2.1 1.17,-2.83l1.24,-1.26c0.37,-0.36 0.59,-0.86 0.59,-1.41 0,-1.1 -0.9,-2 -2,-2s-2,0.9 -2,2H8c0,-2.21 1.79,-4 4,-4s4,1.79 4,4c0,0.88 -0.36,1.68 -0.93,2.25z",
        "questionmark.folder.fill": "M10,4H4C2.9,4 2,4.9 2,6v12c0,1.1 0.9,2 2,2h16c1.1,0 2,-0.9 2,-2V8c0,-1.1 -0.9,-2 -2,-2h-8zM11.2,16.6h1.8v1.8h-1.8zM9,11.6c0,-4 6.2,-4 6.2,-0.4c0,2 -2.2,2 -2.2,4h-1.8c0,-2.8 2.2,-2.8 2.2,-4c0,-1.4 -2.6,-1.4 -2.6,0.4z",
        "plus": "1.8:M12,5v14M5,12h14", "minus": "1.8:M5,12h14", "ellipsis": "M6,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM18,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2zM12,10c-1.1,0 -2,0.9 -2,2s0.9,2 2,2 2,-0.9 2,-2 -0.9,-2 -2,-2z",
        "list.bullet": "2:M9,6h12M9,12h12M9,18h12M4.5,6h0.1M4.5,12h0.1M4.5,18h0.1",
        "person.fill": person, "person.3.fill": "M12,12.75c1.63,0 3.07,0.39 4.24,0.9 1.08,0.48 1.76,1.56 1.76,2.73V18H6v-1.61c0,-1.18 0.68,-2.26 1.76,-2.73C8.93,13.14 10.37,12.75 12,12.75zM4,13c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2 -2,0.9 -2,2 0.9,2 2,2zM5.13,14.1C4.76,14.04 4.39,14 4,14c-0.99,0 -1.93,0.21 -2.78,0.58C0.48,14.9 0,15.62 0,16.43V18h4.5v-1.61c0,-0.83 0.23,-1.61 0.63,-2.29zM20,13c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2 -2,0.9 -2,2 0.9,2 2,2zM24,16.43c0,-0.81 -0.48,-1.53 -1.22,-1.85C21.93,14.21 20.99,14 20,14c-0.39,0 -0.76,0.04 -1.13,0.1 0.4,0.68 0.63,1.46 0.63,2.29V18H24v-1.57zM12,6c1.66,0 3,1.34 3,3s-1.34,3 -3,3 -3,-1.34 -3,-3 1.34,-3 3,-3z",
        "pencil": pencil, "pencil.tip": pencil, "pencil.and.scribble": pencil + "|1.8:M12,20.5c2,-3 3,1 5,-1c1.4,-1.4 2,0 4,0",
        "eraser.fill": "M16.2,3.6l4.9,4.9c0.8,0.8 0.8,2 0,2.8L12.4,20H21v2H5.5l-2.6,-2.6c-0.8,-0.8 -0.8,-2 0,-2.8L13.4,3.6c0.8,-0.8 2,-0.8 2.8,0zM4.7,18l2,2h2.9l2.1,-2.1l-4.9,-4.9L4.7,18z",
        "paintpalette.fill": "M12,3c-4.97,0 -9,4.03 -9,9s4.03,9 9,9c0.83,0 1.5,-0.67 1.5,-1.5 0,-0.39 -0.15,-0.74 -0.39,-1.01 -0.23,-0.26 -0.38,-0.61 -0.38,-0.99 0,-0.83 0.67,-1.5 1.5,-1.5L16,16c2.76,0 5,-2.24 5,-5 0,-4.42 -4.03,-8 -9,-8zM6.5,12c-0.83,0 -1.5,-0.67 -1.5,-1.5S5.67,9 6.5,9 8,9.67 8,10.5 7.33,12 6.5,12zM9.5,8C8.67,8 8,7.33 8,6.5S8.67,5 9.5,5s1.5,0.67 1.5,1.5S10.33,8 9.5,8zM14.5,8c-0.83,0 -1.5,-0.67 -1.5,-1.5S13.67,5 14.5,5s1.5,0.67 1.5,1.5S15.33,8 14.5,8zM17.5,12c-0.83,0 -1.5,-0.67 -1.5,-1.5S16.67,9 17.5,9s1.5,0.67 1.5,1.5 -0.67,1.5 -1.5,1.5z",
        "gamecontroller.fill": "M7,6h10c3.3,0 5,3 5.6,8.6c0.4,3.4 -3,4.6 -4.8,2.2L16,14.5H8l-1.8,2.3c-1.8,2.4 -5.2,1.2 -4.8,-2.2C2,9 3.7,6 7,6zM7,8.4v1.6H5.4v1.6H7v1.6h1.6v-1.6h1.6V10H8.6V8.4zM15,10.6a1.2,1.2 0 1 0 0.1,0zM17.6,8.4a1.2,1.2 0 1 0 0.1,0z",
        "eye.fill": "M12,4.5C7,4.5 2.73,7.61 1,12c1.73,4.39 6,7.5 11,7.5s9.27,-3.11 11,-7.5c-1.73,-4.39 -6,-7.5 -11,-7.5zM12,17c-2.76,0 -5,-2.24 -5,-5s2.24,-5 5,-5 5,2.24 5,5 -2.24,5 -5,5zM12,9c-1.66,0 -3,1.34 -3,3s1.34,3 3,3 3,-1.34 3,-3 -1.34,-3 -3,-3z",
        "wifi.slash": "2:M3,9a13,13 0 0 1 18,0M6.5,12.8a8,8 0 0 1 11,0M9.8,16.4a3.4,3.4 0 0 1 4.4,0M12,19.6h0.1M4,3l16,18", "tuningfork": "2.4:M8,3v7a4,4 0 0 0 8,0V3M12,14v7",
        "square.and.arrow.up": "2:M8,10H5v11h14V10h-3M12,15V3M8,6.5L12,2.8l4,3.7", "shuffle": "2.2:M3,7h4l9,10h4M3,17h4l2.6,-2.9M13.4,9.9L16,7h4M18,4.4L20.6,7L18,9.6M18,14.4l2.6,2.6L18,19.6",
        "point.topleft.down.to.point.bottomright.curvepath.fill": "2:M6,6h7a3.5,3.5 0 0 1 0,7h-2a2.5,2.5 0 0 0 0,5h7|M5,3a3,3 0 1 1 0,6a3,3 0 1 1 0,-6zM19,15a3,3 0 1 1 0,6a3,3 0 1 1 0,-6z",
        "ipad.landscape": "2:M3,5h18v14H3zM10,16.4h4", "hand.raised.fill": hand, "hand.raised.fingers.spread.fill": hand, "hand.tap.fill": finger, "hand.point.up.fill": finger,
        "hands.clap.fill": hand, "graduationcap.fill": "M5,13.18v4L12,21l7,-3.82v-4L12,17l-7,-3.82zM12,3L1,9l11,6 9,-4.91V17h2V9L12,3z",
        "gearshape.fill": "M19.14,12.94c0.04,-0.3 0.06,-0.61 0.06,-0.94 0,-0.32 -0.02,-0.64 -0.07,-0.94l2.03,-1.58c0.18,-0.14 0.23,-0.41 0.12,-0.61l-1.92,-3.32c-0.12,-0.22 -0.37,-0.29 -0.59,-0.22l-2.39,0.96c-0.5,-0.38 -1.03,-0.7 -1.62,-0.94L14.4,2.81c-0.04,-0.24 -0.24,-0.41 -0.48,-0.41h-3.84c-0.24,0 -0.43,0.17 -0.47,0.41L9.25,5.35C8.66,5.59 8.12,5.92 7.63,6.29L5.24,5.33c-0.22,-0.08 -0.47,0 -0.59,0.22L2.74,8.87C2.62,9.08 2.66,9.34 2.86,9.48l2.03,1.58C4.84,11.36 4.8,11.69 4.8,12s0.02,0.64 0.07,0.94l-2.03,1.58c-0.18,0.14 -0.23,0.41 -0.12,0.61l1.92,3.32c0.12,0.22 0.37,0.29 0.59,0.22l2.39,-0.96c0.5,0.38 1.03,0.7 1.62,0.94l0.36,2.54c0.05,0.24 0.24,0.41 0.48,0.41h3.84c0.24,0 0.44,-0.17 0.47,-0.41l0.36,-2.54c0.59,-0.24 1.13,-0.56 1.62,-0.94l2.39,0.96c0.22,0.08 0.47,0 0.59,-0.22l1.92,-3.32c0.12,-0.22 0.07,-0.47 -0.12,-0.61L19.14,12.94zM12,15.6c-1.98,0 -3.6,-1.62 -3.6,-3.6s1.62,-3.6 3.6,-3.6 3.6,1.62 3.6,3.6 -1.62,3.6 -3.6,3.6z",
        "flame.fill": "M13.5,0.67s0.74,2.65 0.74,4.8c0,2.06 -1.35,3.73 -3.41,3.73 -2.07,0 -3.63,-1.67 -3.63,-3.73l0.03,-0.36C5.21,7.51 4,10.62 4,14c0,4.42 3.58,8 8,8s8,-3.58 8,-8C20,8.61 17.41,3.8 13.5,0.67zM11.71,19c-1.78,0 -3.22,-1.4 -3.22,-3.14 0,-1.62 1.05,-2.76 2.81,-3.12 1.77,-0.36 3.6,-1.21 4.62,-2.58 0.39,1.29 0.59,2.65 0.59,4.04 0,2.65 -2.15,4.8 -4.8,4.8z",
        "ear": ear, "ear.fill": ear, "ear.trianglebadge.exclamationmark": ear, "circle.dotted": "2.2:M12,3h0.1M18.4,5.6h0.1M21,12h0.1M18.4,18.4h0.1M12,21h0.1M5.6,18.4h0.1M3,12h0.1M5.6,5.6h0.1",
        "character.textbox": "2:M3,5h18v14H3zM8.5,15.5L12,8l3.5,7.5M9.8,13h4.4", "bolt.fill": "M11,21h-1l1,-7H7.5c-0.58,0 -0.57,-0.32 -0.38,-0.66 0.19,-0.34 0.05,-0.08 0.07,-0.12C8.48,10.94 10.42,7.54 13,3h1l-1,7h3.5c0.49,0 0.56,0.33 0.47,0.51l-0.07,0.15C12.96,17.55 11,21 11,21z",
        "binoculars.fill": "M4,4h5v3H4zM15,4h5v3h-5zM3.5,8H10v12H2v-7zM14,8h6.5l1.5,5v7h-8zM10.6,10h2.8v5h-2.8z", "hourglass": "2:M6,3h12M6,21h12M7.5,3v3.5L12,12l4.5,-5.5V3M7.5,21v-3.5L12,12l4.5,5.5V21",
    ]
}
