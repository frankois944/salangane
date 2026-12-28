import AndroidSDK
import KotlinImporter
import SalanganeKotlin
import SwiftUI

/// A view of the app's Kotlin.
private struct CardView: AndroidViewRepresentable {
    let name: String, color: Int32
    var side: Float = 0, keeps = false
    var onTap: @MainActor () -> Void = {}
    /// Keeps what the view calls: the last closure given, not the first one.
    final class Coordinator { var onTap: @MainActor () -> Void = {} }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeView(context: ViewContext) -> Card {
        let card = Card(context.android(), name)
        if keeps { card.keepFingers() }
        let coordinator = SendableCoordinator(value: context.coordinator)
        card.onTap(callback { (_: [JavaObject?]) in MainActor.assumeIsolated { coordinator.value.onTap() } })
        return card
    }
    func updateView(_ view: Card, context: ViewContext) {
        context.coordinator.onTap = onTap
        view.show(color)
        if side > 0 { view.grow(side) }
    }
    static func dismantleView(_ view: Card, coordinator: Coordinator) { view.release() }
    private struct SendableCoordinator: @unchecked Sendable { let value: Coordinator }
}
/// Android's own, without any Kotlin.
private struct Label: AndroidViewRepresentable {
    let text: String
    func makeView(context: ViewContext) -> TextView { TextView(context.android()) }
    func updateView(_ view: TextView, context: ViewContext) { view.setText(JavaString(text).as(CharSequence.self)) }
}

/// Views of Android among those of SwiftUI. Everything has a known place, in points.
struct NativeViews: View {
    @State private var taps = 0
    @State private var side: Float = 40
    private let blue: Int32 = -0xFFFF01, black: Int32 = -0x1000000, red: Int32 = -0x10000, green: Int32 = -0xFF0100
    var body: some View {
        ZStack(alignment: .topLeading) {
            // Under a drawing, and cut.
            CardView(name: "under", color: blue, onTap: { taps += 1; report("card taps \(taps)") }).overlay { Color(red: 1, green: 1, blue: 0).frame(width: 20, height: 20) }
                .clipShape(Circle()).frame(width: 60, height: 60).offset(x: 20, y: 80)
            CardView(name: "faded", color: black).frame(width: 60, height: 60).opacity(0.5).offset(x: 100, y: 80)
            CardView(name: "large", color: green).frame(width: 40, height: 20).rotationEffect(.degrees(90)).scaleEffect(2).offset(x: 200, y: 100)
            // Its size is its own.
            HStack(spacing: 0) {
                CardView(name: "own", color: red, side: side)
                Button { side = 80 } label: { Color(red: 0, green: 1, blue: 0).frame(width: 30, height: 30) }.buttonStyle(.plain)
            }.offset(x: 20, y: 150)
            Label(text: taps == 0 ? "short" : "a much longer text").onGeometryChange(for: CGSize.self) { $0.size } action: { report("label \($0.width) \($0.height)") }.offset(x: 200, y: 180)
            ScrollView {
                VStack(spacing: 0) { ForEach(0..<8) { row in CardView(name: "row\(row)", color: row % 2 == 0 ? blue : red, keeps: row == 1).frame(width: 300, height: 100) } }
            }.frame(width: 300, height: 200).offset(x: 20, y: 240)
            CardView(name: "disabled", color: black).frame(width: 60, height: 40).disabled(true).offset(x: 20, y: 460)
            // It takes what the others leave.
            HStack(spacing: 0) { CardView(name: "wide", color: black).frame(height: 20); Color(red: 1, green: 0, blue: 0).frame(width: 40, height: 20) }.frame(width: 300).offset(x: 20, y: 510)
        }
    }
}
/// Rows the tests add, remove and move, and a branch: what is around the views of Android changes.
@MainActor @Observable final class Changing {
    static let shared = Changing()
    var rows = "abc"
    var isOther = false
}
struct ChangingViews: View {
    private let changing = Changing.shared
    private func color(_ row: Character) -> Int32 { switch row { case "a": -0xFFFF01; case "b": -0x10000; default: -0xFF0100 } }
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(changing.rows), id: \.self) { row in CardView(name: "\(row)", color: color(row), onTap: { report("row \(row) of \(changing.rows)") }).frame(width: 100, height: 40) }
            if changing.isOther { Label(text: "other").frame(height: 40) } else { CardView(name: "first", color: -0x1000000).frame(width: 100, height: 40) }
        }.padding(.top, 80)
    }
}
/// A page that scrolls down, with a component of Android that scrolls across: what happens to it when the page turns, changes size, leaves the screen or is closed.
struct LivingViews: View {
    private struct StripView: AndroidViewRepresentable {
        func makeView(context: ViewContext) -> Strip { Strip(context.android()) }
        func updateView(_ view: Strip, context: ViewContext) { view.phase("\(context.environment.scenePhase)") }
        static func dismantleView(_ view: Strip, coordinator: ()) { view.release() }
    }
    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 0) {
                CardView(name: "wide", color: -0xFF0100).frame(height: 100)
                StripView().frame(height: 80)
                ForEach(0..<30) { row in (row % 2 == 0 ? Color.white : .black).frame(height: 60) }
            }
        }
    }
}
@MainActor func checkViews() {
    // What Kotlin says when it is not given a view, rather than a page that closes.
    do { _ = try JavaClass<AndroidViews>().add(Stone().as(JavaObject.self)); report("stone added") } catch { report("stone \(error)") }
}
