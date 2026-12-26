import CoreGraphics
import Testing
@testable import SwiftUI

/// How the images of a catalog are drawn. Their places are in the common tests.
@MainActor @Suite struct ImageDrawingTests {
    private struct Drawn: Equatable { let id: Int32, tint: Drawing.Tint, size: CGSize }
    private func images(_ bench: Bench) -> [Drawn] { bench.drawings.compactMap { if case .image(let id, let tint) = $0.kind { Drawn(id: id, tint: tint, size: $0.bounds.size) } else { nil } } }
    private func drawn(isDark: Bool = false, @ViewBuilder _ view: () -> some View) -> Drawn? { let all = images(Bench(isDark: isDark, view)); return all.count == 1 ? all[0] : nil }
    private let small = CGSize(width: 10, height: 10), sun = CGSize(width: 30, height: 20)

    @Test func itsOwnColors() {
        #expect(drawn { Image("sun") } == Drawn(id: 1, tint: .none, size: sun))
        #expect(drawn { Image("sun").foregroundStyle(.red) } == Drawn(id: 1, tint: .none, size: sun))
        #expect(drawn { Button {} label: { Image("sun") } }?.tint == Drawing.Tint.none)
        #expect(drawn { Image("sun").resizable().frame(width: 90, height: 10) } == Drawn(id: 1, tint: .none, size: CGSize(width: 90, height: 10)))
    }
    @Test func onlyItsShape() {
        #expect(drawn { Image("mark") } == Drawn(id: 3, tint: .color(Color.black.argb), size: small))
        #expect(drawn { Image("mark").foregroundStyle(.red) } == Drawn(id: 3, tint: .color(Color.red.argb), size: small))
        #expect(drawn { Image("mark").foregroundStyle(LinearGradient(colors: [.red, .blue], startPoint: .top, endPoint: .bottom)) }?.tint == .gradient)
        // The code wins over the catalog.
        #expect(drawn { Image("mark").renderingMode(.original).foregroundStyle(.red) }?.tint == Drawing.Tint.none)
        #expect(drawn { Image("sun").renderingMode(.template).foregroundStyle(.red) } == Drawn(id: 1, tint: .color(Color.red.argb), size: sun))
        #expect(drawn { Image("mark").renderingMode(nil).foregroundStyle(.red) }?.tint == .color(Color.red.argb))
    }
    @Test func aButtonTintsIt() {
        let symbol = Bench { Button {} label: { Rectangle().frame(width: 7, height: 7) } }.drawings.compactMap { if case .fill(let color) = $0.kind { color } else { nil } }.last!
        #expect(drawn { Button {} label: { Image("mark") } }?.tint == .color(symbol))
        #expect(drawn { Button {} label: { Image("mark") }.tint(.red) }?.tint == .color(Color.red.argb))
    }
    @Test func darkTheme() {
        let dark = Drawn(id: 2, tint: .none, size: CGSize(width: 60, height: 40))
        #expect(drawn(isDark: true) { Image("sun") } == dark)
        #expect(drawn { Image("sun").environment(\.colorScheme, .dark) } == dark)
        #expect(drawn(isDark: true) { Image("sun").environment(\.colorScheme, .light) } == Drawn(id: 1, tint: .none, size: sun))
        #expect(drawn(isDark: true) { Image("mark") } == Drawn(id: 3, tint: .color(Color.white.argb), size: small))
    }
    /// Its dark version, and the size of it, follow the theme a page asks for, beside the view that asks.
    @Test func forcedTheme() async {
        let choice = Asked(), forced = Bench { AskedPage(choice: choice) }
        #expect(images(forced).map(\.id) == [1])
        choice.scheme = .dark; await forced.settle()
        #expect(images(forced) == [Drawn(id: 2, tint: .none, size: CGSize(width: 60, height: 40))])
        forced.setDevice(.dark); choice.scheme = .light; await forced.settle()
        #expect(images(forced) == [Drawn(id: 1, tint: .none, size: sun)])
        choice.scheme = nil; await forced.settle()
        #expect(images(forced).map(\.id) == [2])
    }
    @Test func nothingToDraw() {
        #expect(images(Bench { Image("lost"); Image("lost").resizable(); Image("sun").resizable().frame(width: 0, height: 10); Image("sun").resizable().frame(width: 10, height: 0) }) == [])
        // Kotlin says once in the log that it is missing.
        FakeAndroid.askedImages = []
        let bench = Bench { VStack { Image("away"); Image("away").resizable() } }
        bench.frame()
        #expect(FakeAndroid.askedImages.filter { $0 == "away" } == ["away"])
    }
    @Test func aroundIt() {
        let bench = Bench { Image("sun").resizable().scaledToFill().frame(width: 40, height: 40).clipped().opacity(0.5) }
        let image = bench.drawings.last!
        #expect(image.bounds == CGRect(x: 170, y: 380, width: 60, height: 40) && image.clip == CGRect(x: 180, y: 380, width: 40, height: 40) && image.opacity == 0.5)
        #expect(Bench { Image("sun").scaleEffect(2) }.drawings.last!.bounds == CGRect(x: 170, y: 380, width: 60, height: 40))
    }
    @Test func finger() {
        let log = Log(), bench = Bench { Image("sun").onTapGesture { log("sun") } }
        bench.tap(200, 400); bench.tap(186, 391); bench.tap(180, 400); bench.tap(200, 385)
        #expect(log.words == ["sun", "sun"])
    }
    /// The same view shows a symbol, then an image.
    @Test func fromASymbolToAnImage() async {
        let state = Shown(), bench = Bench { Icon(state: state) }
        #expect(images(bench).isEmpty && !bench.drawings.isEmpty)
        state.isImage = true
        await bench.settle()
        #expect(images(bench).map(\.id) == [1])
        state.isImage = false
        await bench.settle()
        #expect(images(bench).isEmpty)
    }
}
@MainActor @Observable private final class Shown { var isImage = false }
private struct Icon: View { let state: Shown; var body: some View { state.isImage ? Image("sun") : Image(systemName: "star") } }
@MainActor @Observable private final class Asked { var scheme: ColorScheme? }
private struct AskedPage: View { let choice: Asked; var body: some View { VStack { Image("sun"); Color.red.preferredColorScheme(choice.scheme) } } }
