import SwiftUI

/// The version for all of Apple's platforms. `Sources/Android` has another one, with the same name and the same `init`:
/// a screen of `Common` writes `PlatformBadge(…)`, and each build only knows its own.
struct PlatformBadge: View {
    let name: String

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "apple.logo").font(.title2)
            VStack(alignment: .leading) {
                Text(verbatim: name).font(.headline)
                Text("Drawn by Apple's SwiftUI").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}
