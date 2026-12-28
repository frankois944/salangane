import SwiftUI

/// A place to show on a map.
struct City: Hashable, Identifiable {
    let id: String, latitude: Double, longitude: Double
    static let all = [
        City(id: "Lisbon", latitude: 38.7223, longitude: -9.1393), City(id: "Singapore", latitude: 1.2897, longitude: 103.8501),
        City(id: "Quito", latitude: -0.2202, longitude: -78.5123),
    ]
}

/// A whole component of each system in a page that scrolls: cut in a rounded shape, under a text of SwiftUI, and told of each new city. `CityMap` is written in `Apple` and in `Android`.
struct MapDemo: View {
    @State private var city = City.all[0]

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("City", selection: $city) { ForEach(City.all) { Text(verbatim: $0.id).tag($0) } }
                    .labelsHidden().segments()
                CityMap(city: city)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 24))
                    .overlay(alignment: .top) {
                        Text(verbatim: city.id).font(.headline).foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 6)
                            .background(.black.opacity(0.6), in: Capsule())
                            .padding(12)
                            .allowsHitTesting(false)
                    }
                    .frame(maxWidth: 600)
                Text("The map keeps the fingers put on it: the page scrolls from everywhere else.").font(.footnote).foregroundStyle(.secondary)
                ForEach(1..<6) { row in RoundedRectangle(cornerRadius: 12).fill(.orange.opacity(Double(row) / 6)).frame(height: 60) }
            }
            .padding()
        }
        .pageTitle("A map")
    }
}
