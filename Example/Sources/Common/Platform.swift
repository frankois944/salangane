// The equivalent of expect/actual: here, what the screens expect; in the folder of each
// platform, a `CurrentPlatform` that provides it, with the functions of its system. `Apple` serves all of Apple's platforms.

@MainActor protocol Platform {
    /// The name and version of the system, such as "iPadOS 27".
    var system: String { get }
    /// The model of the device.
    var model: String { get }
    /// Gives the battery level, from 0 to 100, then again on every change. Never, if the device does not know it.
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void)
    /// Where the note of `FirestoreDemo` is kept: Firestore on Android, sample data elsewhere.
    var notes: any NoteStore { get }
    /// Plays a sound on one channel, `rate` samples per second. It replaces the one still playing. `onEnd` is called when it has been played to its end.
    func play(_ samples: [Int16], rate: Int, onEnd: @escaping @MainActor () -> Void) throws
    /// Gives the names of what the sound can come out of, then again on every change. Never, if the platform does not say it.
    func watchSoundOutputs(_ onChange: @escaping @MainActor ([String]) -> Void)
}

/// Keeps one note.
@MainActor protocol NoteStore: AnyObject {
    /// What the screen calls it.
    var name: String { get }
    /// To call first. Gives the note, then again on every change.
    func open(_ onChange: @escaping @MainActor (String) -> Void) async throws
    func save(_ content: String) throws
    func read() async throws -> String?
}

/// If a `CurrentPlatform`, or one of its functions, is missing, the app does not build on that side.
@MainActor let platform: any Platform = CurrentPlatform()
