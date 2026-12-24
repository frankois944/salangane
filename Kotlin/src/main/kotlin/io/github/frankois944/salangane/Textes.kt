package io.github.frankois944.salangane

import android.content.res.AssetManager
import android.graphics.Canvas
import android.graphics.Typeface
import android.os.Build
import android.text.Layout
import android.text.SpannableString
import android.text.Spanned
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import android.text.style.MetricAffectingSpan
import android.util.Log
import kotlin.math.ceil

/** Mesure et dessine les textes. Swift n'en garde que le numéro et la taille. */
internal class Textes(private val fichiers: AssetManager) {
    private class Texte(val mise: Layout, val decalage: Float)
    private val textes = HashMap<Int, Texte>()
    private val polices = HashMap<Int, Typeface>()
    private val rapportees = HashMap<Int, Typeface>()
    private var dernier = 0

    /** `morceaux`, pour chaque morceau : sa longueur, sa taille, son épaisseur, son style et sa couleur. Une largeur négative : autant qu'il faut. */
    fun mesurer(texte: String, morceaux: IntArray, largeur: Float, lignes: Int, alignement: Int): FloatArray {
        val riche = SpannableString(texte)
        var debut = 0
        val pinceau = TextPaint(TextPaint.ANTI_ALIAS_FLAG or TextPaint.SUBPIXEL_TEXT_FLAG or TextPaint.LINEAR_TEXT_FLAG)
        for (i in morceaux.indices step 5) {
            val style = Style(Float.fromBits(morceaux[i + 1]), police(morceaux[i + 2], morceaux[i + 3]), morceaux[i + 3] and 2 != 0, morceaux[i + 4])
            if (i == 0) style.updateMeasureState(pinceau)
            if (morceaux[i] > 0) riche.setSpan(style, debut, debut + morceaux[i], Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
            debut += morceaux[i]
        }
        val libre = ceil(Layout.getDesiredWidth(riche, pinceau)).toInt()
        val place = if (largeur < 0) libre else minOf(libre, largeur.toInt()).coerceAtLeast(1)
        val mise = StaticLayout.Builder.obtain(riche, 0, riche.length, pinceau, place)
            .setAlignment(when (alignement) { 0 -> Layout.Alignment.ALIGN_NORMAL; 1 -> Layout.Alignment.ALIGN_CENTER; else -> Layout.Alignment.ALIGN_OPPOSITE })
            .setIncludePad(false)
            .setMaxLines(if (lignes > 0) lignes else Int.MAX_VALUE)
            .setEllipsize(if (lignes > 0) TextUtils.TruncateAt.END else null)
            .build()
        val derniere = mise.lineCount - 1
        var gauche = Float.MAX_VALUE
        var droite = 0f
        for (ligne in 0..derniere) { gauche = minOf(gauche, mise.getLineLeft(ligne)); droite = maxOf(droite, mise.getLineRight(ligne)) }
        val coupe = lignes > 0 && derniere >= 0 && (mise.getEllipsisCount(derniere) > 0 || mise.getLineEnd(derniere) < texte.length)
        dernier++
        textes[dernier] = Texte(mise, -gauche)
        return floatArrayOf(dernier.toFloat(), droite - gauche, mise.height.toFloat(), mise.getLineBaseline(0).toFloat(), mise.getLineBaseline(derniere).toFloat(), if (coupe) 1f else 0f)
    }

    /** Une police rapportée est un fichier de l'app, `assets/polices/<nom>.ttf` ou `.otf`. Sans lui, c'est celle du système. */
    fun nommer(id: Int, nom: String) {
        val fichier = fichiers.list("polices").orEmpty().firstOrNull { it.substringBeforeLast('.') == nom }
        if (fichier == null) Log.w(TAG, "Police absente : $nom") else rapportees[id] = Typeface.createFromAsset(fichiers, "polices/$fichier")
    }

    fun oublier(id: Int) { textes.remove(id) }

    fun dessiner(canvas: Canvas, id: Int, x: Float, y: Float, opacite: Float) {
        val texte = textes[id] ?: return
        val mise = texte.mise
        val calque = if (opacite < 0.999f) canvas.saveLayerAlpha(x, y, x + mise.width, y + mise.height, (opacite * 255).toInt()) else canvas.save()
        canvas.translate(x + texte.decalage, y)
        mise.draw(canvas)
        canvas.restoreToCount(calque)
    }

    fun police(epaisseur: Int, style: Int): Typeface = polices.getOrPut(epaisseur + style * 1_024) {
        val rapportee = rapportees[style shr 8]
        val serif = style and 8 != 0
        val italique = style and 1 != 0
        if (Build.VERSION.SDK_INT >= 28) Typeface.create(rapportee ?: if (serif) Typeface.SERIF else Typeface.SANS_SERIF, epaisseur, italique)
        else ancienne(rapportee, serif, epaisseur, italique)
    }

    /** Avant Android 9, une épaisseur ne se demande pas par un nombre : la police du système en a six, sous des noms à part, et les autres n'ont que le gras. */
    private fun ancienne(rapportee: Typeface?, serif: Boolean, epaisseur: Int, italique: Boolean): Typeface {
        val penche = if (italique) Typeface.ITALIC else Typeface.NORMAL
        if (rapportee == null && !serif) when {
            epaisseur < 200 -> return Typeface.create("sans-serif-thin", penche)
            epaisseur < 350 -> return Typeface.create("sans-serif-light", penche)
            epaisseur in 450..549 -> return Typeface.create("sans-serif-medium", penche)
            epaisseur >= 800 -> return Typeface.create("sans-serif-black", penche)
        }
        val gras = if (italique) Typeface.BOLD_ITALIC else Typeface.BOLD
        return Typeface.create(rapportee ?: if (serif) Typeface.SERIF else Typeface.SANS_SERIF, if (epaisseur >= 550) gras else penche)
    }

    private class Style(val taille: Float, val police: Typeface, val memeLargeur: Boolean, val couleur: Int) : MetricAffectingSpan() {
        override fun updateMeasureState(p: TextPaint) {
            p.textSize = taille
            p.typeface = police
            if (memeLargeur) p.fontFeatureSettings = "tnum"
        }
        override fun updateDrawState(p: TextPaint) { updateMeasureState(p); p.color = couleur }
    }
}
