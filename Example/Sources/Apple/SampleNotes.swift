/// Sample data, in memory: only Android calls Firestore in this example.
@MainActor final class SampleNotes: NoteStore {
    let name = "Sample data"
    private var note: String?
    private var onChange: @MainActor (String) -> Void = { _ in }

    func open(_ onChange: @escaping @MainActor (String) -> Void) async throws {
        self.onChange = onChange
        if let note { onChange(note) }
    }

    func save(_ content: String) throws {
        note = content
        onChange(content)
    }

    func read() async throws -> String? { note }
}
