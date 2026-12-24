import SwiftUI

/// Un `Canvas` : des pétales, dont on choisit le nombre, autour d'un cœur.
struct Dessin: View {
    @State private var petals = 8.0

    var body: some View {
        VStack(spacing: 24) {
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = min(size.width, size.height) / 2 - 8
                let count = Int(petals)
                for index in 0..<count {
                    var petal = context
                    petal.translateBy(x: center.x, y: center.y)
                    petal.rotate(by: .degrees(Double(index) / Double(count) * 360))
                    let shape = Path(ellipseIn: CGRect(x: radius * 0.2, y: -radius * 0.16, width: radius * 0.8, height: radius * 0.32))
                    petal.fill(shape, with: .color(Color(hue: Double(index) / Double(count), saturation: 0.7, brightness: 0.95).opacity(0.75)))
                    petal.stroke(shape, with: .color(.white), lineWidth: 2)
                }
                let heart = CGRect(x: center.x - radius * 0.2, y: center.y - radius * 0.2, width: radius * 0.4, height: radius * 0.4)
                context.fill(Path(ellipseIn: heart), with: .color(.yellow))
            }
            .frame(maxWidth: 420, maxHeight: 420)
            Text("\(Int(petals)) pétales").font(.headline).monospacedDigit()
            ChoixDuNombre(nombre: $petals, limites: 3...16).frame(maxWidth: 420)
        }
        .padding()
        .titreDePage("Un dessin")
    }
}
