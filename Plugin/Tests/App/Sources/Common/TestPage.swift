import SwiftUI

@main struct TestApp: App { var body: some Scene { WindowGroup { TestPage() } } }

/// What the tests ask for, and what the page answers: `Link` passes them on.
@MainActor @Observable final class Orders {
    static let shared = Orders()
    var page = "controls"
    var showsSheet = false
    var theme: ColorScheme?
}

struct TestPage: View {
    private let orders = Orders.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var isStill
    @Environment(\.openURL) private var openURL
    var body: some View {
        @Bindable var orders = orders
        ZStack(alignment: .topLeading) {
            Color.white
            Anchor().frame(width: 1, height: 1).allowsHitTesting(false)
            switch orders.page {
            case "drawings": Drawings()
            case "texts": Texts()
            case "empty": EmptyView()
            default: Controls()
            }
        }
        .overlay { GeometryReader { space in Color.clear.onChange(of: space.size, initial: true) { report("size \(Int(space.size.width)) \(Int(space.size.height))") } }.allowsHitTesting(false) }
        .ignoresSafeArea()
        .foregroundStyle(.black)
        .sheet(isPresented: $orders.showsSheet) { Color.blue.onAppear { report("sheet opened") }.onDisappear { report("sheet closed") } }
        .onChange(of: scheme, initial: true) { report("scheme \(scheme)") }
        .onChange(of: phase, initial: true) { report("phase \(phase)") }
        .onChange(of: isStill, initial: true) { report("still \(isStill)") }
        .preferredColorScheme(orders.theme)
        .onAppear { listen { order in run(order) } ; report("ready") }
    }
    private func run(_ order: String) {
        let words = order.split(separator: " ", maxSplits: 1).map(String.init)
        switch words[0] {
        case "page": orders.page = words[1]
        case "theme": orders.theme = words[1] == "dark" ? .dark : words[1] == "light" ? .light : nil
        case "sheet": orders.showsSheet = true
        case "open": openURL(URL(string: words[1])!)
        case "language": report("language \(String(localized: "Hello, \("Ana")!")) \(String(localized: "\(1) apples"))")
        default: perform(words[0], words.count > 1 ? words[1] : "")
        }
        report("done \(order)")
    }
}

/// An UIKit view somewhere in the page: the only way to its window.
struct Anchor: UIViewRepresentable {
    @MainActor static var view: UIView?
    func makeUIView(context: Context) -> UIView { let view = UIView(); Self.view = view; return view }
    func updateUIView(_ view: UIView, context: Context) {}
}

/// Everything has a known place, in points.
private struct Controls: View {
    @State private var count = 0
    @State private var name = "old"
    var body: some View {
        ZStack(alignment: .topLeading) {
            Button { count += 1; report("tap \(count)") } label: { (count % 2 == 0 ? Color.red : .green).frame(width: 100, height: 50) }.buttonStyle(.plain).offset(x: 20, y: 100)
            Button { report("other") } label: { Color.orange.frame(width: 100, height: 50) }.buttonStyle(.plain).offset(x: 200, y: 100)
            TextField("Name", text: $name).font(.system(size: 20)).onSubmit { report("submit \(name)") }.frame(width: 300, height: 40).offset(x: 20, y: 170)
            ScrollView { VStack(spacing: 0) { ForEach(0..<10) { row in Button { report("row \(row)") } label: { (row % 2 == 0 ? Color.blue : .yellow).frame(width: 300, height: 100) }.buttonStyle(.plain) } } }
                .frame(width: 300, height: 200).offset(x: 20, y: 230)
            Color.gray.frame(width: 300, height: 100).gesture(DragGesture(minimumDistance: 0).onEnded { report("drag \(Int($0.translation.width.rounded())) \(Int($0.translation.height.rounded()))") }).offset(x: 20, y: 450)
        }
        .onChange(of: name) { report("name \(name)") }
    }
}

/// One drawing per cell of 50 points, six per row, from (10, 100): `AppTests` looks at the color of their pixels.
private struct Drawings: View {
    var body: some View {
        Canvas { pen, _ in
            let r = CGRect(x: 0, y: 0, width: 40, height: 40), red = Color(red: 1, green: 0, blue: 0), green = Color(red: 0, green: 1, blue: 0), blue = Color(red: 0, green: 0, blue: 1)
            let circle = Path(ellipseIn: r), half = Path(CGRect(x: 0, y: 0, width: 20, height: 40))
            let ways: [(inout GraphicsContext) -> Void] = [
                { $0.fill(Path(r), with: .color(red)) },
                { $0.fill(circle, with: .color(green)) },
                { $0.fill(Path(roundedRect: r, cornerRadius: 15), with: .color(blue)) },
                { $0.fill(Path { $0.addLines([.zero, CGPoint(x: 40, y: 0), CGPoint(x: 0, y: 40)]); $0.closeSubpath() }, with: .color(red)) },
                { $0.fill(Path(r), with: .linearGradient(Gradient(colors: [red, blue]), startPoint: .zero, endPoint: CGPoint(x: 40, y: 0))) },
                { $0.fill(Path(r), with: .radialGradient(Gradient(colors: [green, red]), center: CGPoint(x: 20, y: 20), startRadius: 0, endRadius: 20)) },
                { $0.stroke(Path(CGRect(x: 5, y: 5, width: 30, height: 30)), with: .color(blue), lineWidth: 10) },
                { $0.stroke(Path { $0.move(to: CGPoint(x: 0, y: 20)); $0.addLine(to: CGPoint(x: 40, y: 20)) }, with: .color(red), style: StrokeStyle(lineWidth: 20, dash: [10])) },
                { $0.fill(Path { $0.addRect(r); $0.addRect(r.insetBy(dx: 10, dy: 10)) }, with: .color(red), style: FillStyle(eoFill: true)) },
                { $0.opacity = 0.5; $0.fill(Path(r), with: .color(.black)) },
                { $0.fill(Path(r), with: .color(red: 1, green: 1, blue: 0)); $0.blendMode = .multiply; $0.fill(Path(r), with: .color(red: 0, green: 1, blue: 1)) },
                { $0.clip(to: circle); $0.fill(Path(r), with: .color(red)) },
                { $0.clip(to: half, options: .inverse); $0.fill(Path(r), with: .color(red)) },
                { $0.fill(half.union(circle), with: .color(red)) },
                { $0.fill(circle.subtracting(half), with: .color(red)) },
                { $0.addFilter(.blur(radius: 6)); $0.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 40)), with: .color(.black)) },
                { $0.translateBy(x: 20, y: 20); $0.rotate(by: .degrees(90)); $0.fill(Path(CGRect(x: 0, y: 0, width: 20, height: 20)), with: .color(red)) },
                { $0.fill(Path { $0.move(to: .zero); $0.addQuadCurve(to: CGPoint(x: 40, y: 0), control: CGPoint(x: 20, y: 80)); $0.closeSubpath() }, with: .color(red)) },
                { $0.draw(Text(verbatim: "MMMM").font(.system(size: 14)).bold(), at: CGPoint(x: 20, y: 20)) },
                { $0.opacity = 0.5; $0.drawLayer { $0.fill(Path(r), with: .color(.black)); $0.fill(Path(r), with: .color(.black)) } },
                { $0.fill(Path(r), with: .linearGradient(Gradient(colors: [green]), startPoint: .zero, endPoint: CGPoint(x: 40, y: 0))) },
                { $0.stroke(circle, with: .color(red), style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .bevel, dash: [4, 2, 1], dashPhase: 1)) },
            ]
            for (index, draw) in ways.enumerated() {
                var copy = pen
                copy.translateBy(x: CGFloat(index % 6) * 50, y: CGFloat(index / 6) * 50)
                draw(&copy)
            }
        }
        .frame(width: 300, height: 300).offset(x: 10, y: 100)
    }
}

/// Texts measured by Android: only their proportions are known.
private struct Texts: View {
    private func measured(_ name: String, _ text: Text) -> some View { text.onGeometryChange(for: CGSize.self) { $0.size } action: { report("text \(name) \($0.width) \($0.height)") } }
    var body: some View {
        VStack(alignment: .leading) {
            measured("small", Text(verbatim: "Hello").font(.system(size: 10)))
            measured("large", Text(verbatim: "Hello").font(.system(size: 20)))
            measured("bold", Text(verbatim: "Hello").font(.system(size: 20, weight: .black)))
            measured("ones", Text(verbatim: "1111").font(.system(size: 20)).monospacedDigit())
            measured("eights", Text(verbatim: "8888").font(.system(size: 20)).monospacedDigit())
            measured("serif", Text(verbatim: "Hello").font(.system(size: 20, design: .serif)).italic())
            measured("missing", Text(verbatim: "Hello").font(.custom("No such font", fixedSize: 20)))
            measured("lines", Text(verbatim: "one two three four five six").font(.system(size: 20))).frame(width: 100)
            measured("cut", Text(verbatim: "one two three four five six").font(.system(size: 20))).lineLimit(1).frame(width: 100)
            measured("centered", Text(verbatim: "one two three four").font(.system(size: 20))).multilineTextAlignment(.center).frame(width: 100)
            measured("trailing", Text(verbatim: "one two three four").font(.system(size: 20))).multilineTextAlignment(.trailing).frame(width: 100)
            measured("emoji", Text(verbatim: "🐦👨‍👩‍👧é").font(.system(size: 20)))
        }
        .offset(x: 20, y: 60)
    }
}
