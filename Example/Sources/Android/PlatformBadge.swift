import SwiftUI

/// The version for Android. `Sources/Apple` has another one, with the same name and the same `init`:
/// a screen of `Common` writes `PlatformBadge(…)`, and each build only knows its own.
struct PlatformBadge: View {
    let name: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: name).font(.headline)
            Text("Drawn by Salangane").font(.caption)
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.green, in: RoundedRectangle(cornerRadius: 12))
    }
}
