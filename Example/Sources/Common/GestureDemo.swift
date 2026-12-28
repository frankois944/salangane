import SwiftUI

/// A card that follows the finger, and marks left where the page is touched.
struct GestureDemo: View {
    @State private var offset = CGSize.zero
    @State private var isHeld = false
    @State private var marks: [CGPoint] = []

    var body: some View {
        VStack(spacing: 24) {
            RoundedRectangle(cornerRadius: 24)
                .fill(LinearGradient(colors: [.blue, .purple], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { Text("Drag me").font(.headline).foregroundStyle(.white) }
                .frame(maxWidth: 160, maxHeight: 110)
                .scaleEffect(isHeld ? 1.08 : 1)
                .rotationEffect(.degrees(Double(offset.width) / 12))
                .offset(offset)
                .onDragged { move in
                    offset = move
                    withAnimation(.snappy) { isHeld = true }
                } onEnd: {
                    withAnimation(.bouncy) { (offset, isHeld) = (.zero, false) }
                }
            ZStack {
                RoundedRectangle(cornerRadius: 24).fill(.gray.opacity(0.15))
                Text("Touch here").foregroundStyle(.secondary)
                ForEach(Array(marks.enumerated()), id: \.offset) { _, mark in
                    Circle().fill(.orange).frame(width: 24, height: 24).position(mark).transition(.scale)
                }
            }
            .contentShape(.rect)
            .onTouched { place in withAnimation(.bouncy) { marks.append(place) } }
            Button("Clear") { withAnimation { marks = [] } }.buttonStyle(.bordered).disabled(marks.isEmpty)
        }
        .padding()
        .pageTitle("Gestures")
    }
}
