// What all of Apple's platforms have in common. The rest is in the folder of each: `iOS`, `macOS`, `tvOS`…

struct CurrentPlatform: Platform {
    let notes: any NoteStore = SampleNotes()
}

extension Platform {
    /// Only `iOS` watches it in this example.
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {}
}
