import Android
import KotlinImporter
import SalanganeKotlin

struct PlateformeActuelle: Plateforme {
    /// Une classe Kotlin de l'app (`Appareil.kt`), appelée comme une classe Swift.
    private let appareil = Appareil(try! JavaClass<Salangane>().getContexte())

    var systeme: String {
        // 92 : la plus longue valeur possible (`PROP_VALUE_MAX`), que Swift ne voit pas.
        withUnsafeTemporaryAllocation(of: CChar.self, capacity: 92) { text in
            _ = __system_property_get("ro.build.version.release", text.baseAddress!)
            return "Android \(String(cString: text.baseAddress!))"
        }
    }
    var modele: String { appareil.getModele() }
    func suivreBatterie(_ quand: @escaping @MainActor (Int) -> Void) {
        // Kotlin attend une lambda `(Int) -> Unit` : c'est cette fonction Swift qu'il appellera.
        appareil.suivreBatterie(rappel { valeurs in
            guard let charge = valeurs.first??.as(JavaInteger.self)?.intValue() else { return }
            Task { @MainActor in quand(Int(charge)) }
        })
    }
}
