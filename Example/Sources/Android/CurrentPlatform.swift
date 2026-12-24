import Android
import KotlinImporter
import SalanganeKotlin

struct CurrentPlatform: Platform {
    /// A Kotlin class of the app (`Device.kt`), called like a Swift class.
    private let device = Device(try! JavaClass<Salangane>().getContext())

    var system: String {
        // 92: the longest possible value (`PROP_VALUE_MAX`), which Swift does not see.
        withUnsafeTemporaryAllocation(of: CChar.self, capacity: 92) { text in
            _ = __system_property_get("ro.build.version.release", text.baseAddress!)
            return "Android \(String(cString: text.baseAddress!))"
        }
    }
    var model: String { device.getModel() }
    func watchBattery(_ onChange: @escaping @MainActor (Int) -> Void) {
        // Kotlin expects an `(Int) -> Unit` lambda: this Swift function is what it will call.
        device.watchBattery(callback { values in
            guard let level = values.first??.as(JavaInteger.self)?.intValue() else { return }
            Task { @MainActor in onChange(Int(level)) }
        })
    }
}
