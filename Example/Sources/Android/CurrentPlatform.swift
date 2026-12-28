import KotlinImporter
import SalanganeKotlin

struct CurrentPlatform: Platform {
    /// A Kotlin class of the app (`Device.kt`), called like a Swift class.
    private let device = Device(try! JavaClass<Salangane>().getContext())
    private let speaker = Speaker()
    let notes: any NoteStore = FirestoreNotes()

    var system: String { device.getSystem() }
    var model: String { device.getModel() }
    func play(_ samples: [Int16], rate: Int, onEnd: @escaping @MainActor () -> Void) throws { try speaker.play(samples, rate: rate, onEnd: onEnd) }
    func watchSoundOutputs(_ onChange: @escaping @MainActor ([String]) -> Void) { speaker.watchOutputs(onChange) }
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {
        // Kotlin expects an `(Int) -> Unit` lambda: this Swift function is what it will call.
        device.watchBattery(callback { values in
            guard let level = values.first??.as(JavaInteger.self)?.intValue() else { return }
            Task { @MainActor in onChange(Int(level)) }
        })
    }
}
