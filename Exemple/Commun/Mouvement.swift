import SwiftUI

struct Mouvement: View {
    @State private var isOpen = false

    var body: some View {
        VStack(spacing: 40) {
            GeometryReader { place in
                // Dessiné pour 320 points de côté, et réduit s'il y a moins de place, comme sur une montre.
                let unite = min(place.size.width, place.size.height) / 320
                ZStack {
                    ForEach(0..<5, id: \.self) { index in
                        RoundedRectangle(cornerRadius: (isOpen ? 40 : 12) * unite)
                            .fill(Color(hue: Double(index) / 5, saturation: 0.65, brightness: 0.95))
                            .frame(width: 80 * unite, height: 80 * unite)
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                            .offset(y: isOpen ? -110 * unite : 0)
                            .rotationEffect(.degrees(isOpen ? Double(index) * 72 : 0))
                    }
                }
                .frame(width: place.size.width, height: place.size.height)
            }
            .frame(maxWidth: 320, maxHeight: 320)
            Button(isOpen ? "Refermer" : "Ouvrir") {
                withAnimation(.bouncy(duration: 0.8)) { isOpen.toggle() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .titreDePage("Une animation")
    }
}
