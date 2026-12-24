package io.github.frankois944.salangane

import android.content.Intent
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.util.Log
import android.view.WindowManager
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors

internal const val TAG = "SwiftUI"

/** Ce que Swift demande à Android. Toujours sur le fil de l'écran ; les noms sont connus de `Pont.swift`. */
@Suppress("unused")
internal class Systeme(private val activite: PageSwiftUI, private val ecran: Ecran) {
    private val fil = Handler(Looper.getMainLooper())

    // Les écrans

    fun mesurer(texte: String, morceaux: IntArray, largeur: Float, lignes: Int, alignement: Int) = ecran.textes.mesurer(texte, morceaux, largeur, lignes, alignement)
    fun oublier(id: Int) = ecran.textes.oublier(id)
    fun nommerPolice(id: Int, nom: String) = ecran.textes.nommer(id, nom)
    fun demanderImage() = ecran.demanderImage()
    fun editer(texte: String, invite: String, x: Float, y: Float, largeur: Float, hauteur: Float, taille: Float, couleur: Int) = ecran.editer(texte, invite, x, y, largeur, hauteur, taille, couleur)
    fun finirSaisie() = ecran.finirSaisie()
    fun veiller(allume: Boolean) {
        if (allume) activite.window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON) else activite.window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }

    // Les autres apps

    fun ouvrir(adresse: String) {
        // Sur l'iPad, cette adresse ouvre les réglages de l'app.
        val intention = if (adresse.startsWith("app-settings")) Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", activite.packageName, null))
        else Intent(Intent.ACTION_VIEW, Uri.parse(adresse))
        runCatching { activite.startActivity(intention) }.onFailure { Log.w(TAG, "Rien pour ouvrir $adresse", it) }
    }

    fun partager(chemins: String) {
        // Des copies, dans le seul dossier que les autres apps ont le droit de lire.
        val dossier = File(activite.cacheDir, "swiftui-partage").apply { deleteRecursively(); mkdirs() }
        val fichiers = ArrayList(chemins.split("\n").map { chemin ->
            FileProvider.getUriForFile(activite, "${activite.packageName}.swiftui.fichiers", File(chemin).let { it.copyTo(File(dossier, it.name), overwrite = true) })
        })
        val sortes = chemins.split("\n").map { MimeTypeMap.getSingleton().getMimeTypeFromExtension(File(it).extension.lowercase()) ?: "application/octet-stream" }.distinct()
        val intention = Intent(if (fichiers.size == 1) Intent.ACTION_SEND else Intent.ACTION_SEND_MULTIPLE).apply {
            type = sortes.singleOrNull() ?: "*/*"
            if (fichiers.size == 1) putExtra(Intent.EXTRA_STREAM, fichiers[0]) else putParcelableArrayListExtra(Intent.EXTRA_STREAM, fichiers)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        activite.startActivity(Intent.createChooser(intention, null))
    }

    // Internet. L'app doit demander elle-même la permission INTERNET ; sans elle, Swift reçoit « pas de réseau ».

    fun chercher(id: Long, adresse: String, secondes: Double) {
        reseau.execute {
            var etat = 0
            var corps: ByteArray? = null
            try {
                val lien = URL(adresse).openConnection() as HttpURLConnection
                lien.connectTimeout = (secondes * 1_000).toInt()
                lien.readTimeout = lien.connectTimeout
                lien.useCaches = false
                try {
                    etat = lien.responseCode
                    corps = (if (etat < 400) lien.inputStream else lien.errorStream)?.use { it.readBytes() }
                } finally { lien.disconnect() }
            } catch (e: IOException) { Log.w(TAG, "Internet ne répond pas", e); etat = 0 }
            catch (e: SecurityException) { Log.w(TAG, "Internet n'est pas permis", e); etat = 0 }
            fil.post { Pont.reponse(id, etat, corps) }
        }
    }

    // Partagé entre les pages : une demande en route doit toujours avoir sa réponse, sinon Swift l'attendrait sans fin.
    private companion object { val reseau = Executors.newFixedThreadPool(2) }
}
