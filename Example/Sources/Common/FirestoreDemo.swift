import SwiftUI

/// Writes a note, reads it back and listens to it. Where the notes are kept depends on the platform: see `NoteStore`.
struct FirestoreDemo: View {
    @State private var text = ""
    @State private var readBack = "—"
    @State private var heard = "—"
    @State private var failure = ""

    var body: some View {
        List {
            Section("\(platform.notes.name), from Swift") {
                TextField("A note", text: $text)
                Button("Save") { Task { await save(text) } }
            }
            Section("Read back from \(platform.notes.name)") {
                HStack { Text("Read"); Spacer(); Text(verbatim: readBack) }
                HStack { Text("Listener"); Spacer(); Text(verbatim: heard) }
                if !failure.isEmpty { Text(verbatim: failure) }
            }
        }
        .pageTitle("Firestore")
        .task {
            do {
                try await platform.notes.open { heard = $0 }
                await save("Hello from Swift")
            } catch { failure = "\(error)" }
        }
    }

    private func save(_ content: String) async {
        do {
            try platform.notes.save(content)
            readBack = try await platform.notes.read() ?? "—"
        } catch { failure = "\(error)" }
    }
}
