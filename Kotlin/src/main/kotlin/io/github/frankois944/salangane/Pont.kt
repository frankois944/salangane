package io.github.frankois944.salangane

/** L'app en Swift. Les mêmes noms sont dans `PontAndroid/Pont.swift` : les changer ensemble, paquet compris. */
internal object Pont {
    external fun preparer(systeme: Systeme, bibliotheque: String, dossier: String, cache: String, ressources: String, langues: String)
    external fun taille(largeur: Float, hauteur: Float, gauche: Float, haut: Float, droite: Float, bas: Float, immobile: Boolean, sombre: Boolean, texte: Float)
    /** Le premier nombre dit s'il faut une autre image ; les dessins suivent, s'ils ont changé. */
    external fun image(heure: Double): IntArray?
    external fun doigt(sorte: Int, id: Int, x: Float, y: Float, heure: Double)
    external fun retour(): Boolean
    external fun saisi(texte: String)
    external fun valide()
    external fun saisieFinie()
    external fun etat(etat: Int)
    external fun reponse(id: Long, etat: Int, corps: ByteArray?)
}
