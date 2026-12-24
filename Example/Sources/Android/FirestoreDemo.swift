import Firestore
import JavaUtil
import KotlinImporter
import SalanganeKotlin
import SwiftUI

/// Writes a note to Firestore, reads it back and listens to it. Firestore's network is off: everything stays on the device.
struct FirestoreDemo: View {
    @State private var text = ""
    @State private var readBack = "—"
    @State private var heard = "—"
    @State private var failure = ""
    @State private var note: DocumentReference?

    var body: some View {
        List {
            Section("Firestore, from Swift") {
                TextField("A note", text: $text)
                Button("Save") { save(text) }
            }
            Section("Read back from Firestore") {
                HStack { Text("Read"); Spacer(); Text(readBack) }
                HStack { Text("Listener"); Spacer(); Text(heard) }
                if !failure.isEmpty { Text(failure) }
            }
        }
        .task { await open() }
    }

    private func open() async {
        do {
            let options = FirebaseOptions.Builder().setApplicationId("1:1:android:1").setApiKey("demo").setProjectId("demo").build()
            let app = try JavaClass<FirebaseApp>().initializeApp(JavaClass<Salangane>().getContext(), options)
            let base = try JavaClass<FirebaseFirestore>().getInstance(app)!
            _ = try await base.disableNetwork().awaitResult()
            note = base.collection("notes").document("demo")
            _ = note?.addSnapshotListener(callback { (values: [JavaObject?]) in
                let content = values.first??.as(DocumentSnapshot.self)?.getString("text") ?? ""
                Task { @MainActor in heard = content }
            })
            save("Hello from Swift")
        } catch { failure = "\(error)" }
    }

    private func save(_ content: String) {
        let values = HashMap<JavaString, JavaString>()
        _ = values.put(JavaString("text"), JavaString(content))
        // Without a network, Firestore never confirms the write: do not wait for it, it can be read back right away.
        _ = note?.set(values)
        Task {
            do { readBack = try await note?.get().awaitResult()?.as(DocumentSnapshot.self)?.getString("text") ?? "nothing" } catch { failure = "\(error)" }
        }
    }
}
