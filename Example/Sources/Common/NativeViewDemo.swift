import SwiftUI

/// A component each system draws in its own way, among those of SwiftUI: `RatingStars` is Android's `RatingBar` on Android. The rows come, go and move around it as around any other view.
struct NativeViewDemo: View {
    private struct Bird: Identifiable { let id: String; var stars: Int }
    private static let names = ["Swiftlet", "Heron", "Kingfisher", "Owl", "Swallow", "Wren"]
    @State private var birds = names.prefix(3).enumerated().map { Bird(id: $1, stars: $0 + 1) }

    var body: some View {
        List {
            Section("Rate these birds") {
                ForEach(birds) { bird in
                    VStack(alignment: .leading) {
                        HStack { Text(verbatim: bird.id); Spacer(); Text(verbatim: "\(bird.stars) / 5").foregroundStyle(.secondary) }
                        RatingStars(value: stars(of: bird.id))
                    }
                }
            }
            Section("Change the list") {
                Button("Best first") { withAnimation { birds.sort { $0.stars > $1.stars } } }
                Button("Add") { if let name = Self.names.first(where: { name in !birds.contains { $0.id == name } }) { birds.append(Bird(id: name, stars: 0)) } }
                    .disabled(birds.count == Self.names.count)
                Button("Remove the first one", role: .destructive) { birds.removeFirst() }.disabled(birds.isEmpty)
            }
        }
        .pageTitle("Views of the system")
    }

    private func stars(of id: String) -> Binding<Int> {
        Binding { birds.first { $0.id == id }?.stars ?? 0 } set: { stars in
            if let index = birds.firstIndex(where: { $0.id == id }) { birds[index].stars = stars }
        }
    }
}
