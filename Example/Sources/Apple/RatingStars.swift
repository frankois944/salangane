import SwiftUI

/// Apple has no such component: five buttons. `Sources/Android` has another version, with the same name and the same `init`, which shows Android's own.
struct RatingStars: View {
    @Binding var value: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(1..<6) { star in
                Button { value = star } label: { Image(systemName: star <= value ? "star.fill" : "star").foregroundStyle(.orange) }
                    .buttonStyle(.plain)
            }
        }
        .font(.title2)
    }
}
