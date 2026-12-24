import KotlinImporter
import SalanganeKotlin

struct CurrentPlatform: Platform {
    /// A Kotlin class of the app (`Device.kt`), called like a Swift class.
    private let device = Device(try! JavaClass<Salangane>().getContext())
    let notes: any NoteStore = FirestoreNotes()

    var system: String { device.getSystem() }
    var model: String { device.getModel() }
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {
        // Kotlin expects an `(Int) -> Unit` lambda: this Swift function is what it will call.
        device.watchBattery(callback { values in
            guard let level = values.first??.as(JavaInteger.self)?.intValue() else { return }
            Task { @MainActor in onChange(Int(level)) }
        })
    }
}
