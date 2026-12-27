import SwiftUI
import Testing

/// The first and last lines of text go through every container. The font is not the same on both sides: only the gap between two equal texts is checked.
@MainActor @Suite struct BaselineTests {
    private func letter(_ name: String) -> some View { Text(verbatim: "A").named(name) }
    /// How much lower the second text is than the first, once their lines are aligned.
    private func gap<V: View>(_ alignment: VerticalAlignment = .firstTextBaseline, @ViewBuilder _ second: () -> V) -> CGFloat? {
        let stage = Stage { HStack(alignment: alignment) { letter("a"); second() } }
        guard let a = stage["a"], let b = stage["b"] else { return nil }
        return b.minY - a.minY
    }
    private func isZero(_ gap: CGFloat?) -> Bool { abs(gap ?? 99) < 0.51 }

    @Test func throughWhatSurroundsAText() {
        #expect(isZero(gap { letter("b").padding(20) }))
        #expect(isZero(gap { letter("b").frame(width: 50, height: 90, alignment: .bottom) }))
        #expect(isZero(gap { letter("b").frame(maxHeight: 120) }))
        #expect(isZero(gap { letter("b").fixedSize() }))
        #expect(isZero(gap { letter("b").background(Color.red).overlay { Color.blue.opacity(0.1) } }))
        #expect(isZero(gap { Button {} label: { letter("b") }.buttonStyle(.plain) }))
    }
    @Test func throughWhatIsNextToAText() {
        #expect(isZero(gap { Label { letter("b") } icon: { Color.red.frame(width: 20, height: 20) } }))
        #expect(isZero(gap { LabeledContent { Color.red.frame(width: 20, height: 20) } label: { letter("b") } }))
    }
    @Test func throughStacks() {
        #expect(isZero(gap { VStack { letter("b"); Color.red.frame(width: 10, height: 50) } }))
        #expect(isZero(gap(.lastTextBaseline) { VStack { Color.red.frame(width: 10, height: 50); letter("b") } }))
        #expect(isZero(gap { HStack(alignment: .firstTextBaseline) { letter("b"); Text(verbatim: "B").font(.caption) } }))
        #expect(isZero(gap { ZStack { letter("b") } }))
        #expect(isZero(gap { ViewThatFits { letter("b"); Color.red } }))
    }
    @Test func aCircleIsAlwaysASquare() {
        let stage = Stage { HStack(spacing: 0) { Circle().named("circle"); Rectangle().named("rest") }.frame(width: 200, height: 40) }
        expect(stage, "circle", 50, 180, 40, 40)
        expect(stage, "rest", 90, 180, 160, 40)
        expect(Stage { Circle().named("circle").fixedSize() }, "circle", 145, 195, 10, 10)
    }
}
