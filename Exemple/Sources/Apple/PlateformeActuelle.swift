// Ce que toutes les plateformes d'Apple ont en commun. Le reste est dans le dossier de chacune : `iOS`, `macOS`, `tvOS`…

struct PlateformeActuelle: Plateforme {}

extension Plateforme {
    /// Seul `iOS` la suit dans cet exemple.
    func suivreBatterie(_ quand: @escaping @MainActor (Int) -> Void) {}
}
