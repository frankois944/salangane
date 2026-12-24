import SwiftUI

/// Les écrans où mène la liste.
enum Etape: Hashable, CaseIterable {
    case dessin, animation, defilement
}

struct Accueil: View {
    @State private var count = 0
    @State private var name = ""
    @State private var showsSheet = false
    @State private var batterie: Int?

    var body: some View {
        NavigationStack {
            List {
                Section("État") {
                    HStack {
                        Text("Le bouton a servi \(count) fois.")
                        Spacer()
                        Button("Ajouter") { count += 1 }.buttonStyle(.borderedProminent)
                    }
                    TextField("Ton prénom", text: $name)
                    if !name.isEmpty { Text("Bonjour, \(name) !").foregroundStyle(.secondary) }
                }
                Section("Écrans") {
                    NavigationLink("Un dessin", value: Etape.dessin)
                    NavigationLink("Une animation", value: Etape.animation)
                    NavigationLink("Un défilement", value: Etape.defilement)
                    Button("Ouvrir une feuille") { showsSheet = true }
                }
                Section("Propre à chaque plateforme") {
                    HStack { Text("Système"); Spacer(); Text(verbatim: plateforme.systeme).foregroundStyle(.secondary) }
                    HStack { Text("Modèle"); Spacer(); Text(verbatim: plateforme.modele).foregroundStyle(.secondary) }
                    if let batterie {
                        HStack { Text("Batterie"); Spacer(); Text("\(batterie) %").foregroundStyle(.secondary) }
                    }
                }
            }
            .titreDePage("Exemple")
            .navigationDestination(for: Etape.self) { etape in
                switch etape {
                case .dessin: Dessin()
                case .animation: Mouvement()
                case .defilement: Defilement()
                }
            }
            .onAppear { if batterie == nil { plateforme.suivreBatterie { batterie = $0 } } }
            .sheet(isPresented: $showsSheet) { Feuille(count: $count) }
        }
    }
}

struct Feuille: View {
    @Binding var count: Int
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 24) {
            Image(systemName: "sparkles").font(.system(size: 60)).foregroundStyle(.orange)
            Text("Une feuille").font(.title.bold())
            Text("Le bouton a servi \(count) fois.").foregroundStyle(.secondary)
            Button("Remettre à zéro") { count = 0 }.buttonStyle(.bordered)
            Button("Fermer") { dismiss() }.buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}
