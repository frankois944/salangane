import SwiftUI

// Ce que SwiftUI n'a pas partout, même chez Apple. Les écrans se servent de ces noms, et les `#if` restent ici.

extension View {
    /// Un petit titre dans la barre. Le Mac et l'Apple TV n'ont qu'une seule sorte de titre.
    func titreDePage(_ titre: LocalizedStringKey) -> some View {
        #if os(macOS) || os(tvOS)
        navigationTitle(titre)
        #else
        navigationTitle(titre).navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// Un nombre à choisir : un curseur, ou deux boutons sur l'Apple TV, qui n'a pas de curseur.
struct ChoixDuNombre: View {
    @Binding var nombre: Double
    let limites: ClosedRange<Double>

    var body: some View {
        #if os(tvOS)
        HStack(spacing: 40) {
            Button { nombre = max(nombre - 1, limites.lowerBound) } label: { Image(systemName: "minus") }
            Button { nombre = min(nombre + 1, limites.upperBound) } label: { Image(systemName: "plus") }
        }
        #else
        Slider(value: $nombre, in: limites, step: 1)
        #endif
    }
}
