import SwiftUI

struct Defilement: View {
    @State private var chosen: Int?

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(1...40, id: \.self) { number in
                    Button { chosen = chosen == number ? nil : number } label: {
                        HStack {
                            Text("Ligne \(number)").font(.headline)
                            Spacer()
                            if chosen == number { Image(systemName: "checkmark") }
                        }
                        .foregroundStyle(.white)
                        .padding()
                        .background(Color(hue: Double(number) / 40, saturation: 0.6, brightness: 0.8), in: .rect(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .titreDePage("Un défilement")
    }
}
