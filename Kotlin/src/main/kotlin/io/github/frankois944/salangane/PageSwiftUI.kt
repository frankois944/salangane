package io.github.frankois944.salangane

import android.graphics.Color
import android.os.Bundle
import android.util.SizeF
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.SystemBarStyle
import androidx.activity.enableEdgeToEdge
import java.io.File

/**
 * La seule page d'une app écrite en SwiftUI. L'app en fait une sous-classe, déclarée dans son manifeste.
 *
 * `bibliotheque` : le nom de la bibliothèque Swift où se trouve le `@main`, sans « lib » ni « .so ».
 */
abstract class PageSwiftUI(private val bibliotheque: String) : ComponentActivity() {
    private lateinit var ecran: Ecran

    /** Pour une app faite pour de grands écrans : en dessous de cette taille, en points, tout rapetisse au lieu de se serrer. */
    protected open val tailleMinimale: SizeF? get() = null
    /** L'heure et la batterie. Une app au décor toujours sombre prend `SystemBarStyle.dark`. */
    protected open val barres: SystemBarStyle get() = SystemBarStyle.auto(Color.TRANSPARENT, Color.TRANSPARENT)

    override fun onCreate(savedInstanceState: Bundle?) {
        // Swift garde l'état de l'app : celui qu'Android aurait mis de côté ne sert pas.
        super.onCreate(null)
        enableEdgeToEdge(barres, barres)
        Salangane.contexte = applicationContext
        System.loadLibrary(bibliotheque)
        ecran = Ecran(this, tailleMinimale)
        val langues = resources.configuration.locales
        Pont.preparer(Systeme(this, ecran), bibliotheque, filesDir.path, cacheDir.path, sortirFichiers().path, (0 until langues.size()).joinToString(",") { langues[it].toLanguageTag() })
        setContentView(ecran)
        ecran.setOnApplyWindowInsetsListener { _, bords -> ecran.post { ecran.mesurerPlace() }; bords }
        onBackPressedDispatcher.addCallback(this, object : OnBackPressedCallback(true) {
            override fun handleOnBackPressed() {
                if (Pont.retour()) return
                // Plus rien à fermer dans l'app : Android fait comme d'habitude.
                isEnabled = false
                onBackPressedDispatcher.onBackPressed()
                isEnabled = true
            }
        })
    }

    override fun onConfigurationChanged(newConfig: android.content.res.Configuration) {
        super.onConfigurationChanged(newConfig)
        // Le thème sombre ou la taille du texte changent sans que la page change de taille.
        enableEdgeToEdge(barres, barres)
        ecran.mesurerPlace()
    }

    /** Swift lit de vrais fichiers, et non ceux rangés dans l'APK (`assets/app`). Ils sont refaits à chaque nouvelle version. */
    private fun sortirFichiers(): File {
        val dossier = File(filesDir, "swiftui-ressources")
        val version = File(filesDir, "swiftui-version")
        val actuelle = packageManager.getPackageInfo(packageName, 0).lastUpdateTime.toString()
        if (version.exists() && version.readText() == actuelle) return dossier
        dossier.deleteRecursively()
        dossier.mkdirs()
        for (nom in assets.list("app").orEmpty()) assets.open("app/$nom").use { source -> File(dossier, nom).outputStream().use { source.copyTo(it) } }
        version.writeText(actuelle)
        return dossier
    }

    override fun onResume() { super.onResume(); Pont.etat(2) }
    override fun onPause() { Pont.etat(1); super.onPause() }
    override fun onStop() { Pont.etat(0); super.onStop() }
}
