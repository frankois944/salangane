import Firestore
import JavaUtil
import KotlinImporter
import SalanganeKotlin

/// The note kept by the real Firestore. Its network is off: everything stays on the device.
@MainActor final class FirestoreNotes: NoteStore {
    let name = "Firestore Android"
    private var note: DocumentReference?
    private var heard: String?
    private var onChange: @MainActor (String) -> Void = { _ in }

    func open(_ onChange: @escaping @MainActor (String) -> Void) async throws {
        self.onChange = onChange
        // Firebase refuses to start twice: when the screen comes back, the same note is used again.
        if note != nil {
            if let heard { onChange(heard) }
            return
        }
        let options = FirebaseOptions.Builder().setApplicationId("1:1:android:1").setApiKey("demo").setProjectId("demo").build()
        let app = try JavaClass<FirebaseApp>().initializeApp(JavaClass<Salangane>().getContext(), options)
        let base = try JavaClass<FirebaseFirestore>().getInstance(app)!
        // Asked before anything else, so already in effect for what follows: no need to wait for it.
        _ = base.disableNetwork()
        note = base.collection("notes").document("demo")
        _ = note?.addSnapshotListener(callback { (values: [JavaObject?]) in
            let content = values.first??.as(DocumentSnapshot.self)?.getString("text") ?? ""
            Task { @MainActor in
                self.heard = content
                self.onChange(content)
            }
        })
    }

    func save(_ content: String) throws {
        let values = HashMap<JavaString, JavaString>()
        _ = values.put(JavaString("text"), JavaString(content))
        // Without a network, Firestore never confirms the write: do not wait for it, it can be read back right away.
        _ = note?.set(values)
    }

    func read() async throws -> String? {
        try await note?.get().awaitResult()?.as(DocumentSnapshot.self)?.getString("text")
    }
}
