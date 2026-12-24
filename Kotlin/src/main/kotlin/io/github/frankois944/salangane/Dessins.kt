package io.github.frankois944.salangane

import android.graphics.BlurMaskFilter
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.LinearGradient
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RadialGradient
import android.graphics.RectF
import android.graphics.Region
import android.graphics.Shader
import android.os.Build

/** Rejoue la liste de dessins que Swift prépare. Les nombres à virgule y gardent leurs bits (`Renderer`, dans `Hote.swift`). */
internal class Dessins(private val textes: Textes) {
    private var mots = IntArray(0)
    private var place = 0
    private val pinceau = Paint(Paint.ANTI_ALIAS_FLAG)
    private val calque = Paint()
    private val matrice = Matrix()
    private val valeurs = FloatArray(9).also { it[8] = 1f }
    private val boite = RectF()

    /** Un tracé déjà vu se redessine bien plus vite : la carte graphique le garde. */
    private class Garde<T : Any>(private val taille: Int) : LinkedHashMap<Long, T>(taille, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<Long, T>) = size > taille
    }
    private val traces = Garde<Path>(3_000)
    private val degrades = Garde<Shader>(600)
    private val flous = Garde<BlurMaskFilter>(40)

    private fun entier() = mots[place++]
    private fun nombre() = Float.fromBits(mots[place++])
    private fun empreinte(debut: Int, fin: Int): Long {
        var h = -3750763034362895579L
        for (i in debut until fin) h = (h xor mots[i].toLong()) * 1099511628211L + (h ushr 29)
        return h
    }

    /** `depart` : le premier mot des dessins. */
    fun rejouer(canvas: Canvas, liste: IntArray, depart: Int) {
        mots = liste
        place = depart
        while (place < mots.size) when (entier()) {
            1 -> canvas.save()
            2 -> canvas.restore()
            3 -> {
                valeurs[0] = nombre(); valeurs[3] = nombre(); valeurs[1] = nombre(); valeurs[4] = nombre(); valeurs[2] = nombre(); valeurs[5] = nombre()
                matrice.setValues(valeurs)
                canvas.concat(matrice)
            }
            4 -> if (entier() == 1) decouper(canvas, trace(false)) else {
                if (mots[place] == 1) { place++; lireBoite(); canvas.clipRect(boite) } else canvas.clipPath(trace(false))
            }
            5 -> {
                calque.alpha = (nombre().coerceIn(0f, 1f) * 255 + 0.5f).toInt()
                calque.xfermode = if (entier() == 1) MULTIPLIE else null
                canvas.saveLayer(null, calque)
            }
            6 -> {
                pinceau.style = Paint.Style.FILL
                peinture()
                flou()
                val pairImpair = entier() == 1
                tracer(canvas, pairImpair)
            }
            7 -> {
                pinceau.style = Paint.Style.STROKE
                peinture()
                flou()
                pinceau.strokeWidth = nombre()
                pinceau.strokeCap = CAPS[entier()]
                pinceau.strokeJoin = JOINS[entier()]
                pinceau.strokeMiter = nombre()
                val combien = entier()
                if (combien > 0) {
                    // Android veut un nombre pair de traits.
                    val traits = FloatArray(if (combien % 2 == 0) combien else combien * 2)
                    for (i in 0 until combien) { traits[i] = nombre(); if (combien % 2 == 1) traits[i + combien] = traits[i] }
                    pinceau.pathEffect = DashPathEffect(traits, nombre())
                } else { place++; pinceau.pathEffect = null }
                tracer(canvas, false)
                pinceau.pathEffect = null
            }
            8 -> textes.dessiner(canvas, entier(), nombre(), nombre(), nombre())
            else -> error("Dessin inconnu au mot ${place - 1}")
        }
    }

    /** Ne plus dessiner dans ce tracé. Avant Android 8, il n'y a que l'ancienne fonction, interdite depuis Android 9. */
    private fun decouper(canvas: Canvas, trace: Path) {
        if (Build.VERSION.SDK_INT >= 26) canvas.clipOutPath(trace) else @Suppress("DEPRECATION") canvas.clipPath(trace, Region.Op.DIFFERENCE)
    }

    private fun lireBoite() { boite.set(nombre(), nombre(), nombre(), nombre()) }

    /** Un rectangle ou un rond n'a pas besoin de tracé. */
    private fun tracer(canvas: Canvas, pairImpair: Boolean) {
        when (mots[place]) {
            1 -> { place++; lireBoite(); canvas.drawRect(boite, pinceau) }
            2 -> { place++; lireBoite(); val x = nombre(); canvas.drawRoundRect(boite, x, nombre(), pinceau) }
            3 -> { place++; lireBoite(); canvas.drawOval(boite, pinceau) }
            else -> canvas.drawPath(trace(pairImpair), pinceau)
        }
    }

    private fun peinture() {
        val debut = place
        when (val sorte = entier()) {
            0 -> { pinceau.shader = null; pinceau.color = entier() }
            else -> {
                place += if (sorte == 1) 4 else 3
                val combien = entier()
                place += combien * 2
                pinceau.color = -0x1000000
                pinceau.shader = degrades.getOrPut(empreinte(debut, place)) {
                    val lieux = FloatArray(combien) { Float.fromBits(mots[place - combien * 2 + it * 2]) }
                    val couleurs = IntArray(combien) { mots[place - combien * 2 + it * 2 + 1] }
                    fun f(i: Int) = Float.fromBits(mots[debut + 1 + i])
                    if (combien < 2) LinearGradient(0f, 0f, 1f, 0f, couleurs.firstOrNull() ?: 0, couleurs.firstOrNull() ?: 0, Shader.TileMode.CLAMP)
                    else if (sorte == 1) LinearGradient(f(0), f(1), f(2), f(3), couleurs, lieux, Shader.TileMode.CLAMP)
                    else RadialGradient(f(0), f(1), f(2).coerceAtLeast(0.01f), couleurs, lieux, Shader.TileMode.CLAMP)
                }
            }
        }
    }

    private fun flou() {
        val bits = mots[place]
        val rayon = nombre()
        pinceau.maskFilter = if (rayon > 0) flous.getOrPut(bits.toLong()) { BlurMaskFilter(rayon * 1.7f, BlurMaskFilter.Blur.NORMAL) } else null
    }

    private fun trace(pairImpair: Boolean): Path {
        val debut = place
        sauter()
        val fin = place
        return traces.getOrPut(empreinte(debut, fin) * 2 + if (pairImpair) 1 else 0) {
            place = debut
            Path().also { lire(it); if (pairImpair) it.fillType = Path.FillType.EVEN_ODD; place = fin }
        }
    }
    private fun sauter() {
        when (entier()) {
            0 -> repeat(entier()) { val pas = PAS[entier()]; place += pas }
            1, 3 -> place += 4
            2 -> place += 6
            else -> repeat(entier()) { sauter() }
        }
    }
    private fun lire(path: Path) {
        when (val sorte = entier()) {
            0 -> repeat(entier()) {
                when (entier()) {
                    0 -> path.moveTo(nombre(), nombre())
                    1 -> path.lineTo(nombre(), nombre())
                    2 -> path.quadTo(nombre(), nombre(), nombre(), nombre())
                    3 -> path.cubicTo(nombre(), nombre(), nombre(), nombre(), nombre(), nombre())
                    else -> path.close()
                }
            }
            1 -> { lireBoite(); path.addRect(boite, Path.Direction.CW) }
            2 -> { lireBoite(); path.addRoundRect(boite, nombre(), nombre(), Path.Direction.CW) }
            3 -> { lireBoite(); path.addOval(boite, Path.Direction.CW) }
            else -> repeat(entier()) { rang ->
                if (rang == 0) lire(path)
                else path.op(Path().also { lire(it) }, if (sorte == 4) Path.Op.UNION else Path.Op.DIFFERENCE)
            }
        }
    }

    private companion object {
        val MULTIPLIE = PorterDuffXfermode(PorterDuff.Mode.MULTIPLY)
        val CAPS = arrayOf(Paint.Cap.BUTT, Paint.Cap.ROUND, Paint.Cap.SQUARE)
        val JOINS = arrayOf(Paint.Join.MITER, Paint.Join.ROUND, Paint.Join.BEVEL)
        val PAS = intArrayOf(2, 2, 4, 6, 0)
    }
}
