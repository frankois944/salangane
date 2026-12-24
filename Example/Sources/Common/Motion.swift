import SwiftUI

struct Motion: View {
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 40) {
            GeometryReader { place in
                // Drawn for a 320-point square, and scaled down when there is less room, as on a watch.
                let unit = min(place.size.width, place.size.height) / 320
                ZStack {
                    ForEach(0..<5, id: \.self) { index in
                        RoundedRectangle(cornerRadius: (isOpen ? 40 : 12) * unit)
                            .fill(Color(hue: Double(index) / 5, saturation: 0.65, brightness: 0.95))
                            .frame(width: 80 * unit, height: 80 * unit)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                            .offset(y: isOpen ? -110 * unit : 0)
                            .rotationEffect(.degrees(isOpen ? Double(index) * 72 : 0))
                    }
                }
                .frame(width: place.size.width, height: place.size.height)
            }
            .frame(maxWidth: 320, maxHeight: 320)
            Button(isOpen ? "Close up" : "Open") {
                withAnimation(.bouncy(duration: 0.8)) { isOpen.toggle() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .pageTitle("An animation")
    }
}
