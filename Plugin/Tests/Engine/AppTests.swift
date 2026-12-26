import Charts
import CoreGraphics
import Testing
@testable import SwiftUI

private extension EnvironmentValues {
    @Entry var isTight = false
    @Entry var note: String? = nil
}
@MainActor @Suite struct EntryTests {
    private struct Reader: View { @Environment(\.isTight) var isTight; @Environment(\.note) var note; var body: some View { Text(verbatim: "\(isTight) \(note ?? "none")") } }
    @Test func defaultThenWritten() {
        let bench = Bench { VStack { Reader(); Reader().environment(\.isTight, true).environment(\.note, "a") } }
        #expect(bench.texts == ["false none", "true a"])
    }
}

@MainActor @Suite struct AppTests {
    private struct Sample: App { @State private var count = 0; var body: some Scene { WindowGroup { Button { count += 1 } label: { Text(verbatim: "count \(count)") } } } }
    /// `main` only remembers the app: Android opens the page later.
    @Test func launch() {
        Sample.main()
        let root = Launch.root!, bench = Bench { root }
        bench.tap("count 0")
        #expect(bench.shows("count 1"))
    }
}

/// A view that follows the fingers itself, as those written for UIKit do.
private final class PadView: UIView {
    var log: Log?
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { say("began", touches) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { say("moved", touches) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { say("ended", touches) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { log?("cancelled") }
    private func say(_ what: String, _ touches: Set<UITouch>) { for touch in touches { let p = touch.location(in: self); log?("\(what) \(Int(p.x)),\(Int(p.y))") } }
}
private struct Pad: UIViewRepresentable {
    let log: Log
    func makeUIView(context: Context) -> PadView {
        let view = PadView(), shape = CAShapeLayer()
        shape.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 50, height: 50), transform: nil)
        shape.fillColor = .red
        view.layer.addSublayer(shape)
        view.log = log
        log("made")
        return view
    }
    func updateUIView(_ view: PadView, context: Context) {}
}
@MainActor @Suite struct UIKitTests {
    @Test func fingersInItsOwnPlace() {
        let log = Log(), bench = Bench { Pad(log: log).frame(width: 100, height: 100) }
        #expect(log.words == ["made"] && bench.shapes(.red) == [CGRect(x: 150, y: 350, width: 50, height: 50)])
        bench.down(160, 370); bench.move(170, 380); bench.up(170, 380)
        #expect(log.words == ["made", "began 10,20", "moved 20,30", "ended 20,30"])
        bench.down(160, 370); bench.host.fingers.cancel()
        #expect(log.words.last == "cancelled")
    }
}

@MainActor @Suite struct ChartTests {
    private struct Sample: View {
        let log: Log
        @State private var selection: Int?
        var body: some View {
            Chart {
                ForEach(0..<3, id: \.self) { LineMark(x: .value("x", $0), y: .value("y", $0 * 5)).foregroundStyle(Color.red) }
                if let selection { RuleMark(x: .value("x", selection)).foregroundStyle(Color.green).annotation { Text(verbatim: "at \(selection)") } }
            }
            .chartXScale(domain: 0...2).chartYScale(domain: 0...10)
            .chartXAxis { AxisMarks(values: [0, 1, 2]) { _ in AxisValueLabel().foregroundStyle(Color.black) } }
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 2)) { _ in AxisGridLine().foregroundStyle(Color.blue); AxisValueLabel().foregroundStyle(Color.black) } }
            .chartXSelection(value: $selection)
            .frame(width: 366, height: 328)
        }
    }
    // The curve has 300 points in both directions: from 43 to 343 across, and from 242 to 542 down.
    @Test func curveAndAxes() {
        let bench = Bench { Sample(log: Log()) }
        let curve = bench.drawings.first { if case .stroke = $0.kind { true } else { false } }
        #expect(curve?.bounds == CGRect(x: 43, y: 242, width: 300, height: 300))
        #expect(bench.texts.sorted() == ["0", "0", "1", "10", "2", "5"])
        #expect(bench.shapes(.blue).map(\.midY).sorted() == [242, 392, 542])
    }
    @Test func selection() {
        let bench = Bench { Sample(log: Log()) }
        bench.down(200, 400); bench.rest()
        #expect(bench.shows("at 1") && bench.shapes(.green).first?.midX == 193)
        bench.up(200, 400); bench.rest()
        #expect(!bench.shows("at 1") && bench.shapes(.green).isEmpty)
    }
}
