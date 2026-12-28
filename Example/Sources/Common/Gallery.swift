import Foundation
import SwiftUI

/// Small screens with fixed content, photographed on both sides by `test-salangane` and compared. Opened by their name: the `gallery` setting, `-gallery texts` on Apple's side.
///
/// Every named element says its place, in points: letters are not the same on both sides, places are.
struct Gallery: View {
    let name: String
    /// The same everywhere, whatever the size of the device.
    static let size = CGSize(width: 320, height: 480)

    var body: some View {
        Group {
            switch screen {
            case "bar": GalleryBar()
            case "edge": GalleryEdge()
            default:
                content
                    .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
                    .background(isDark ? Color.black : .white)
                    .place("canvas")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .preferredColorScheme(isDark ? .dark : .light)
    }
    private var isDark: Bool { name.hasSuffix("-dark") }
    private var screen: String { name.replacingOccurrences(of: "-dark", with: "") }

    @ViewBuilder private var content: some View {
        switch screen {
        case "texts": GalleryTexts { size, _ in .shared(size) }
        case "system": GalleryTexts(isCut: true) { _, style in .system(style) }
        case "symbols": GallerySymbols()
        case "stacks": GalleryStacks()
        case "shapes": GalleryShapes()
        case "drawing": GalleryDrawing()
        case "buttons": GalleryButtons().font(.shared(17))
        case "controls": GalleryControls().font(.shared(17))
        case "disabled": GalleryControls().font(.shared(17)).disabled(true)
        case "form": GalleryForm().font(.shared(17))
        case "list": GalleryList().font(.shared(17))
        case "grid": GalleryGrid()
        case "scroll": GalleryScroll()
        case "views": GalleryViews()
        case "images": GalleryImages()
        case "fonts": GalleryFonts()
        default: Text(verbatim: "?")
        }
    }
}

private extension View {
    /// Writes its place where the tests read it, which count from the corner of "canvas".
    func place(_ name: String) -> some View {
        background(GeometryReader { proxy in
            let frame = proxy.frame(in: .global)
            Color.clear.onAppear {
                print("[place]", name, frame.minX, frame.minY, frame.width, frame.height)
                // Otherwise the text waits for more, when it goes to a file.
                fflush(nil)
            }
        })
    }
}

private extension Font {
    /// The same file on both sides. With it, what still differs is not the letters: each system has its own font, which may not leave it.
    static func shared(_ size: CGFloat) -> Font { .custom("Salangane Test", size: size) }
}

/// With the shared font, then with the one of the system.
private struct GalleryTexts: View {
    /// The shared font has no "…": each system takes its own.
    var isCut = false
    let font: (CGFloat, Font.TextStyle) -> Font
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "Large title").font(font(34, .largeTitle)).place("text.largeTitle")
            Text(verbatim: "Title").font(font(28, .title)).place("text.title")
            Text(verbatim: "Headline").font(font(17, .headline).weight(.semibold)).place("text.headline")
            Text(verbatim: "Body").font(font(17, .body)).place("text.body")
            Text(verbatim: "Caption").font(font(12, .caption)).foregroundStyle(.secondary).place("text.caption")
            Text(verbatim: "Bold, red").bold().foregroundStyle(.red).place("text.bold")
            Text(verbatim: "A longer text, which needs several lines to be read from start to end.").place("text.lines")
            if isCut { Text(verbatim: "A longer text, which is cut at the end of its only line.").lineLimit(1).place("text.cut") }
            Text(verbatim: "Centered\non two lines").multilineTextAlignment(.center).frame(maxWidth: .infinity).place("centered")
            HStack(alignment: .firstTextBaseline) { Text(verbatim: "Base").font(font(28, .title)).place("text.base"); Text(verbatim: "line").font(font(12, .caption)).place("text.line") }
        }
        .font(font(17, .body))
        .padding()
    }
}

private struct GalleryStacks: View {
    private func block(_ name: String, _ color: Color, _ width: CGFloat, _ height: CGFloat) -> some View { color.frame(width: width, height: height).place(name) }
    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .bottom, spacing: 8) { block("a", .red, 40, 20); block("b", .green, 60, 50); Spacer(); block("c", .blue, 30, 30) }.place("row")
            HStack(spacing: 0) { Color.orange.place("half.1"); Color.purple.place("half.2"); Color.brown.frame(width: 50).place("half.3") }.frame(height: 40)
            ZStack(alignment: .bottomTrailing) { block("back", .gray, 200, 80); block("front", .yellow, 50, 30).padding(6) }
            Color.pink.frame(width: 100, height: 40).offset(x: 30, y: 10).place("moved")
            Color.purple.frame(maxWidth: .infinity).frame(height: 30).padding(.horizontal, 40).place("padded")
            Color.green.aspectRatio(2, contentMode: .fit).frame(height: 60).place("ratio")
            Divider().place("divider")
            HStack { block("low", .brown, 40, 20); block("high", .blue, 40, 20).layoutPriority(1) }.frame(maxWidth: .infinity, alignment: .trailing).place("trailing")
        }
        .padding()
    }
}

private struct GalleryShapes: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 14) { Circle().fill(.red).place("circle"); Rectangle().fill(.green); RoundedRectangle(cornerRadius: 16).fill(.blue); Capsule().fill(.orange) }.frame(height: 50)
            HStack(spacing: 14) { Circle().stroke(.red, lineWidth: 6); Rectangle().strokeBorder(.green, lineWidth: 6); RoundedRectangle(cornerRadius: 16).strokeBorder(.blue, style: StrokeStyle(lineWidth: 4, dash: [8, 4])); Ellipse().stroke(.orange, lineWidth: 2) }.frame(height: 50)
            LinearGradient(colors: [.red, .yellow, .blue], startPoint: .leading, endPoint: .trailing).frame(height: 50).place("linear")
            RadialGradient(colors: [.white, .purple], center: .center, startRadius: 0, endRadius: 60).frame(height: 80).clipShape(RoundedRectangle(cornerRadius: 20)).place("radial")
            HStack(spacing: 14) {
                Color.red.opacity(0.4).frame(width: 60, height: 60)
                Color.blue.frame(width: 60, height: 60).rotationEffect(.degrees(30))
                Color.green.frame(width: 60, height: 60).scaleEffect(0.6)
            }.place("effects")
        }
        .padding()
    }
}

private struct GalleryDrawing: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.yellow.opacity(0.3)))
            context.stroke(Path { $0.move(to: CGPoint(x: 20, y: 200)); $0.addCurve(to: CGPoint(x: 260, y: 40), control1: CGPoint(x: 100, y: 0), control2: CGPoint(x: 160, y: 300)) }, with: .color(.blue), style: StrokeStyle(lineWidth: 8, lineCap: .round))
            context.fill(Path { $0.addArc(center: CGPoint(x: 80, y: 280), radius: 50, startAngle: .degrees(0), endAngle: .degrees(250), clockwise: false); $0.closeSubpath() }, with: .color(.red))
            var turned = context
            turned.translateBy(x: 200, y: 280)
            turned.rotate(by: .degrees(45))
            turned.fill(Path(roundedRect: CGRect(x: -40, y: -40, width: 80, height: 80), cornerRadius: 12), with: .linearGradient(Gradient(colors: [.green, .blue]), startPoint: CGPoint(x: -40, y: 0), endPoint: CGPoint(x: 40, y: 0)))
            var mixed = context
            mixed.blendMode = .multiply
            mixed.fill(Path(ellipseIn: CGRect(x: 100, y: 230, width: 100, height: 100)), with: .color(.orange))
        }
        .frame(width: 280, height: 360).place("canvas.inner").padding()
    }
}

/// Drawn for the example: the same on both sides, unlike the symbols of the system.
private struct SharedIcon: View {
    let image: ImageResource
    var side: CGFloat = 20
    var body: some View { Image(image).resizable().frame(width: side, height: side) }
}

private struct GalleryButtons: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 20) {
                Button {} label: { Text(verbatim: "Plain button") }.place("plain")
                Button {} label: { Text(verbatim: "Off") }.disabled(true).place("plain.off")
                Button(role: .destructive) {} label: { Text(verbatim: "Delete") }.place("plain.delete")
            }
            Button {} label: { Text(verbatim: "Bordered") }.buttonStyle(.bordered).place("bordered")
            Button {} label: { Text(verbatim: "Prominent") }.buttonStyle(.borderedProminent).place("prominent")
            HStack(spacing: 12) {
                Button {} label: { Text(verbatim: "Disabled") }.buttonStyle(.borderedProminent).disabled(true).place("disabled")
                Button {} label: { Text(verbatim: "Off") }.buttonStyle(.bordered).disabled(true).place("off")
            }
            HStack(spacing: 12) {
                Button(role: .destructive) {} label: { Text(verbatim: "Delete") }.buttonStyle(.bordered).place("delete")
                Button {} label: { Text(verbatim: "Tinted") }.buttonStyle(.bordered).tint(.orange).place("tinted")
            }
            HStack(spacing: 12) {
                Button {} label: { Text(verbatim: "Small") }.buttonStyle(.bordered).small().place("small")
                Button {} label: { Text(verbatim: "Large") }.buttonStyle(.borderedProminent).large().place("large")
            }
            Button {} label: { Label { Text(verbatim: "With an icon") } icon: { SharedIcon(image: .starIcon) } }.place("label")
            HStack(spacing: 16) { SharedIcon(image: .personIcon).place("person"); SharedIcon(image: .plusIcon).foregroundStyle(.red).place("plus"); SharedIcon(image: .chevronIcon, side: 14).foregroundStyle(.secondary).place("chevron") }
            Button {} label: { Text(verbatim: "Whole width").frame(maxWidth: .infinity) }.buttonStyle(.borderedProminent).tint(.green).place("wide")
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding()
    }
}

/// Redrawn on Android, where Apple's may not go: same place, same size, nearly the same shape.
private struct GallerySymbols: View {
    private let names = ["star.fill", "person.fill", "gearshape.fill", "plus", "minus", "chevron.right", "chevron.left", "chevron.up", "chevron.down", "xmark", "checkmark", "circle.fill", "checkmark.circle.fill", "xmark.circle.fill", "play.fill", "pause.fill", "stop.fill", "trash", "trash.fill", "magnifyingglass", "ellipsis", "bolt.fill", "flag.fill", "lock.fill", "eye.fill", "pencil", "calendar", "arrow.right", "arrow.left", "arrow.clockwise"]
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(40), spacing: 8), count: 6), spacing: 12) { ForEach(names, id: \.self) { Image(systemName: $0).font(.title2).place("symbol.\($0)").frame(height: 30) } }
            HStack(alignment: .firstTextBaseline, spacing: 12) { ForEach([Font.caption, .body, .title, .largeTitle], id: \.self) { Image(systemName: "star.fill").font($0) } }.foregroundStyle(.orange).place("sizes")
            HStack(spacing: 12) { ForEach([Font.Weight.light, .regular, .semibold, .bold], id: \.self) { Image(systemName: "chevron.right").font(.system(size: 28, weight: $0)) } }.place("weights")
            HStack(spacing: 12) { Image(systemName: "star.fill").resizable().frame(width: 80, height: 40).place("stretched"); Image(systemName: "star.fill").resizable().scaledToFit().frame(width: 40, height: 60).place("fit") }
        }
        .padding()
    }
}

private struct GalleryControls: View {
    @State private var isOn = true
    @State private var isOff = false
    @State private var number = 5.0
    @State private var name = ""
    @State private var choice = 1
    var body: some View {
        VStack(spacing: 18) {
            Toggle(isOn: $isOn) { Text(verbatim: "On") }.place("toggle.on")
            Toggle(isOn: $isOff) { Text(verbatim: "Off") }.place("toggle.off")
            NumberPicker(number: $number, bounds: 0...10).place("slider")
            StepPicker(number: $choice, bounds: 1...3) { Text(verbatim: "Steps") }.place("stepper")
            TextField(String("Name"), text: $name).place("field")
            Picker(selection: $choice) { Text(verbatim: "One").tag(1); Text(verbatim: "Two").tag(2); Text(verbatim: "Three").tag(3) } label: { Text(verbatim: "Choice") }.segments().place("segments")
        }
        .padding()
    }
}

private struct GalleryForm: View {
    @State private var isOn = true
    var body: some View {
        Form {
            Section { Text(verbatim: "First row").place("row.1"); Toggle(isOn: $isOn) { Text(verbatim: "Setting") }.place("row.2"); LabeledContent { Text(verbatim: "Value") } label: { Text(verbatim: "Name") }.place("row.3") } header: { Text(verbatim: "Header").place("text.header") } footer: { Text(verbatim: "Footer").place("text.footer") }
            Section { ForEach(1..<4) { row in Text(verbatim: "Row \(row)").place("other.\(row)") } }
        }
    }
}

private struct GalleryList: View {
    @State private var isOn = false
    @State private var number = 3.0
    @State private var choice = 1
    var body: some View {
        List {
            Label { Text(verbatim: "With an icon").place("label") } icon: { SharedIcon(image: .starIcon, side: 24) }
            HStack { Text(verbatim: "Left").place("left"); Spacer(); Text(verbatim: "Right").foregroundStyle(.secondary).place("right") }
            Toggle(isOn: $isOn) { Text(verbatim: "Setting") }.place("toggle")
            StepPicker(number: $choice, bounds: 1...3) { Text(verbatim: "Steps") }.place("stepper")
            NumberPicker(number: $number, bounds: 0...10).place("slider")
            Picker(selection: $choice) { Text(verbatim: "One").tag(1); Text(verbatim: "Two").tag(2) } label: { Text(verbatim: "Choice") }.segments().place("segments")
            Picker(selection: $choice) { Text(verbatim: "One").tag(1); Text(verbatim: "Two").tag(2) } label: { Text(verbatim: "Choice") }.place("picker")
        }
    }
}

private struct GalleryGrid: View {
    var body: some View {
        VStack(spacing: 16) {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.fixed(60))], spacing: 8) { ForEach(0..<9) { cell in Color(hue: Double(cell) / 9, saturation: 0.6, brightness: 0.9).frame(height: 40).place("flexible.\(cell)") } }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 50), spacing: 10)], spacing: 10) { ForEach(0..<8) { cell in Color.gray.frame(height: 30).place("adaptive.\(cell)") } }
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 6) {
                GridRow { Color.red.frame(width: 40, height: 20).place("cell.1"); Color.green.frame(width: 80, height: 30).place("cell.2") }
                GridRow { Color.blue.frame(width: 60, height: 20).place("cell.3"); Color.orange.frame(width: 30, height: 20).place("cell.4") }
            }.place("grid")
        }
        .padding()
    }
}

private struct GalleryScroll: View {
    var body: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 10) { ForEach(0..<8) { item in RoundedRectangle(cornerRadius: 10).fill(.blue).frame(width: 90, height: 70).place("card.\(item)") } }.padding(.horizontal) }.place("cards")
            ScrollView(showsIndicators: false) { VStack(spacing: 4) { ForEach(0..<20) { row in (row % 2 == 0 ? Color.orange : .brown).frame(height: 44) } } }.place("rows")
        }
    }
}

/// Views of each system, UIKit's and Android's, among those of SwiftUI: in a stack, cut, see-through, under a drawing, turned, and in a page that scrolls.
private struct GalleryViews: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) { NativeColor(rgb: 0xFF3B30).frame(width: 50, height: 40).place("fixed"); NativeColor(rgb: 0x34C759).frame(height: 40).place("wide"); Color.orange.frame(width: 40, height: 40).place("after") }.place("row")
            HStack(spacing: 14) {
                NativeColor(rgb: 0x007AFF).clipShape(RoundedRectangle(cornerRadius: 20)).frame(width: 80, height: 80).place("cut")
                NativeColor(rgb: 0x007AFF).overlay { Color.yellow.frame(width: 40, height: 40) }.frame(width: 80, height: 80).place("under")
                ZStack { Color.red.frame(width: 80, height: 30); NativeColor(rgb: 0x007AFF).frame(width: 40, height: 80).opacity(0.5) }.place("faded")
            }
            NativeColor(rgb: 0xAF52DE).frame(width: 60, height: 30).rotationEffect(.degrees(30)).scaleEffect(1.5).frame(height: 90).place("turned")
            // The first row on the screen is cut by the edge of the page.
            ScrollViewReader { reader in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 6) { ForEach(0..<12) { row in NativeColor(rgb: row % 2 == 0 ? 0xFF9500 : 0x8E8E93).frame(height: 44).padding(.horizontal, 20).id(row) } }
                }
                .onAppear { reader.scrollTo(6, anchor: .bottom) }
            }
            .place("page")
        }
        .padding()
    }
}

/// The top of a page as tall as the screen: what was scrolled goes on behind the bar.
private struct GalleryBar: View {
    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
                ScrollView(showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(0..<30) { row in
                            HStack(spacing: 12) {
                                Circle().fill(row % 2 == 0 ? Color.orange : .blue).frame(width: 30, height: 30)
                                Text(verbatim: "Row \(row)").font(.shared(17))
                                Spacer()
                                Color.primary.frame(width: 60, height: 20)
                            }
                            .frame(width: Gallery.size.width - 40, height: 50)
                            .id(row)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .onAppear { reader.scrollTo(5, anchor: .top) }
            }
            .pageTitle("Title")
        }
        .overlay(alignment: .top) { Color.clear.frame(width: Gallery.size.width, height: Gallery.size.height).place("canvas").allowsHitTesting(false) }
    }
}

/// The bottom of a page as tall as the screen: a list goes on under the line of the system. Its top is as far from the bottom of the screen on every device.
private struct GalleryEdge: View {
    var body: some View {
        GeometryReader { page in
            List { ForEach(0..<30) { row in Text(verbatim: "Row \(row)").font(.shared(17)) } }
                .frame(width: Gallery.size.width, height: Gallery.size.height - page.safeAreaInsets.bottom)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .overlay {
            // The line of the system belongs to each device: the tests leave it out.
            Color.clear.frame(width: 180, height: 24).place("hole")
                .frame(width: Gallery.size.width, height: Gallery.size.height, alignment: .bottom).place("canvas")
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
    }
}

private struct GalleryImages: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(.landscape).place("jpeg")
            HStack(spacing: 12) {
                Image(.sky).place("png")
                Image(.sky).resizable().frame(width: 70, height: 30).place("stretched")
                Image(.landscape).resizable().scaledToFit().frame(width: 60, height: 60).background(.yellow).place("fit")
                Image(.landscape).resizable().scaledToFill().frame(width: 60, height: 60).clipShape(Circle()).place("fill")
            }
            HStack(spacing: 12) {
                Image(.swiftlet).place("svg")
                Image(.swiftlet).renderingMode(.template).foregroundStyle(.red).place("tinted")
                Image(.swiftlet).renderingMode(.template).foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .leading, endPoint: .trailing))
                Image(.swiftlet).opacity(0.4)
                Image(.swiftlet).rotationEffect(.degrees(45))
            }
            HStack(spacing: 12) {
                Image(.swiftlet).resizable().frame(width: 130, height: 130).place("large")
                VStack(alignment: .leading, spacing: 12) {
                    Button {} label: { Image(.swiftlet).renderingMode(.template).resizable().frame(width: 30, height: 30) }.place("button")
                    HStack(alignment: .firstTextBaseline) { Image(.sky).resizable().frame(width: 24, height: 24).place("text.baseline"); Text(verbatim: "Baseline") }
                    Image("no such image").place("missing")
                }
            }
        }
        .padding(10)
    }
}

/// The same file on both sides: unlike with the font of the system, the letters are the same.
private struct GalleryFonts: View {
    private func script(_ size: CGFloat) -> Font { .custom("Dancing Script", size: size) }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: "Salangane").font(script(48)).place("title")
            Text(verbatim: "Regular, 400").font(script(24)).place("regular")
            Text(verbatim: "Medium, 500").font(script(24).weight(.medium)).place("medium")
            Text(verbatim: "Bold, 700").font(script(24).weight(.bold)).place("bold")
            Text(verbatim: "Bold by a trait").font(script(24)).bold().place("trait")
            Text(verbatim: "Fixed, by its full name").font(.custom("DancingScript-Regular", fixedSize: 18)).foregroundStyle(.blue).place("fixed")
            Text(verbatim: "A longer text, which needs several lines to be read from start to end.").font(script(22)).place("text.lines")
            Text(verbatim: "A longer text, which is cut at the end of its only line.").font(script(22)).lineLimit(1).place("cut")
            HStack(alignment: .firstTextBaseline) { Text(verbatim: "Base").font(script(40)).place("base"); Text(verbatim: "line").font(script(16)).place("line") }
        }
        .padding()
    }
}
