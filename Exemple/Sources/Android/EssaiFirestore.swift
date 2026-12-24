import Firestore
import JavaUtil
import KotlinImporter
import SalanganeKotlin
import SwiftUI

/// Écrit une note dans Firestore, la relit et la suit. Le réseau de Firestore est coupé : tout reste sur l'appareil.
struct EssaiFirestore: View {
    @State private var texte = ""
    @State private var lue = "—"
    @State private var suivie = "—"
    @State private var erreur = ""
    @State private var note: DocumentReference?

    var body: some View {
        List {
            Section("Firestore, depuis Swift") {
                TextField("Une note", text: $texte)
                Button("Enregistrer") { enregistrer(texte) }
            }
            Section("Relu dans Firestore") {
                HStack { Text("Lecture"); Spacer(); Text(lue) }
                HStack { Text("Écouteur"); Spacer(); Text(suivie) }
                if !erreur.isEmpty { Text(erreur) }
            }
        }
        .task { await ouvrir() }
    }

    private func ouvrir() async {
        do {
            let options = FirebaseOptions.Builder().setApplicationId("1:1:android:1").setApiKey("essai").setProjectId("essai").build()
            let app = try JavaClass<FirebaseApp>().initializeApp(JavaClass<Salangane>().getContexte(), options)
            let base = try JavaClass<FirebaseFirestore>().getInstance(app)!
            _ = try await base.disableNetwork().attendre()
            note = base.collection("notes").document("essai")
            _ = note?.addSnapshotListener(rappel { (valeurs: [JavaObject?]) in
                let contenu = valeurs.first??.as(DocumentSnapshot.self)?.getString("texte") ?? ""
                Task { @MainActor in suivie = contenu }
            })
            enregistrer("Bonjour de Swift")
        } catch { erreur = "\(error)" }
    }

    private func enregistrer(_ contenu: String) {
        let valeurs = HashMap<JavaString, JavaString>()
        _ = valeurs.put(JavaString("texte"), JavaString(contenu))
        // Sans réseau, Firestore ne confirme jamais l'écriture : on ne l'attend pas, elle se relit tout de suite.
        _ = note?.set(valeurs)
        Task {
            do { lue = try await note?.get().attendre()?.as(DocumentSnapshot.self)?.getString("texte") ?? "rien" } catch { erreur = "\(error)" }
        }
    }
}
