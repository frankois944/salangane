// L'équivalent de expect/actual : ici, ce que les écrans attendent ; dans le dossier de chaque
// plateforme, un `PlateformeActuelle` qui le fournit, avec les fonctions de son système. `Apple` sert à toutes celles d'Apple.

@MainActor protocol Plateforme {
    /// Le nom et la version du système, comme « iPadOS 27 ».
    var systeme: String { get }
    /// Le modèle de l'appareil.
    var modele: String { get }
    /// Dit la charge de la batterie, de 0 à 100, puis à chaque changement. Jamais, si l'appareil ne la connaît pas.
    func suivreBatterie(_ quand: @escaping @MainActor (Int) -> Void)
}

/// S'il manque un `PlateformeActuelle`, ou une de ses fonctions, l'app de ce côté-là ne compile pas.
@MainActor let plateforme: any Plateforme = PlateformeActuelle()
