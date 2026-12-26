package io.github.frankois944.salangane

import android.graphics.Typeface
import android.os.Build
import android.util.Log
import java.io.File
import java.io.RandomAccessFile
import kotlin.math.abs

/** The fonts of the app: every `.ttf` and `.otf` file among its own. They are found as on Apple's side, by the names written in them, never by the name of the file. */
internal class Fonts(private val folder: File) {
    /** `axes`: for a font that varies, the values that give this one. */
    class Face(val file: File, val names: Set<String>, val family: String, val weight: Int, val isItalic: Boolean, val axes: Map<String, Float>, val weights: IntRange?) {
        /** Its weight, or the closest one it can take. */
        fun reach(wanted: Int) = weights?.let(wanted::coerceIn) ?: weight
    }
    private val faces by lazy { folder.listFiles { file -> file.extension.lowercase() in setOf("ttf", "otf") }.orEmpty().sorted().flatMap { file ->
        try { read(file) } catch (e: Exception) { Log.w(TAG, "${file.name} is not a font", e); emptyList() }
    } }
    private val typefaces = HashMap<Pair<File, Map<String, Float>>, Typeface>()

    /** The PostScript name, the full name, or the family, which gives its regular font. */
    fun find(name: String): Face? = name.lowercase().let { wanted ->
        faces.firstOrNull { wanted in it.names } ?: faces.filter { it.family == wanted }.minWithOrNull(compareBy({ it.isItalic }, { distance(it.weight, 400) }))
    }

    /**
     * The font of its family that Apple would take. `weight`: 0 for its own. `style` as in `Platform.TextRun`.
     *
     * A weight gives the closest font, italic or not. `bold()` and `italic()`, one after the other, only change what the family has with what is already chosen. Nothing is ever made bold or slanted.
     */
    fun typeface(face: Face, weight: Int, style: Int): Typeface {
        val isItalic = style and 1 != 0
        val asksBold = style and 4 != 0
        val family = faces.filter { it.family == face.family }
        var best = face
        var now = face.weight
        fun take(wanted: Int, among: List<Face>) { among.minWithOrNull(compareBy({ distance(it.reach(wanted), wanted) }, { it.isItalic != (isItalic || face.isItalic) }))?.let { best = it; now = it.reach(wanted) } }
        val steps = listOf<Pair<Boolean, () -> Unit>>(
            (weight != 0 && !asksBold) to { take(weight, family) },
            (isItalic && style and 16 != 0) to { take(now, family.filter { it.isItalic && it.reach(now) >= BOLD == now >= BOLD }) },
            asksBold to { take(700, family.filter { it.isItalic == best.isItalic && it.reach(700) >= BOLD }) },
            (isItalic && style and 16 == 0) to { take(now, family.filter { it.isItalic && it.reach(now) >= BOLD == now >= BOLD }) },
        )
        for ((isAsked, step) in steps) if (isAsked) step()
        return open(best, if (best.weights != null) best.axes + ("wght" to now.toFloat()) else best.axes)
    }

    private fun open(face: Face, axes: Map<String, Float>) = typefaces.getOrPut(face.file to axes) {
        // Before Android 8, a font that varies stays as it is in its file.
        if (axes.isEmpty() || Build.VERSION.SDK_INT < 26) Typeface.createFromFile(face.file)
        else Typeface.Builder(face.file).setFontVariationSettings(axes.entries.joinToString { "'${it.key}' ${it.value}" }).build()
    }

    private companion object {
        /** From this weight on, a font is a bold one. */
        const val BOLD = 600
        /** Apple's own scale: between regular and bold, medium is closer to bold. */
        val WEIGHTS = floatArrayOf(-1f, -0.8f, -0.6f, -0.4f, 0f, 0.23f, 0.3f, 0.4f, 0.56f, 0.62f, 0.8f)
        fun scale(weight: Int): Float { val low = weight.coerceIn(0, 999) / 100; return WEIGHTS[low] + (WEIGHTS[low + 1] - WEIGHTS[low]) * (weight.coerceIn(0, 999) % 100) / 100f }
        fun distance(a: Int, b: Int) = abs(scale(a) - scale(b))

        /** What a font says of itself, in the tables of its file: `name`, `OS/2` and, if it varies, `fvar`. */
        fun read(file: File): List<Face> = RandomAccessFile(file, "r").use { font ->
            fun short(at: Long) = font.run { seek(at); readUnsignedShort() }
            fun int(at: Long) = font.run { seek(at); readInt() }
            val tables = (0 until short(4)).associate { index ->
                val at = 12L + index * 16
                val tag = ByteArray(4).also { font.seek(at); font.readFully(it) }.decodeToString()
                tag to int(at + 8).toLong()
            }
            val start = tables.getValue("name")
            val texts = start + short(start + 4)
            // The same name comes in several languages: English, in the form of Windows, is in every font of today.
            val names = (0 until short(start + 2)).map { start + 6 + it * 12 }.filter { short(it) == 3 && short(it + 4) == 0x409 }.associate { at ->
                short(at + 6) to ByteArray(short(at + 8)).also { font.seek(texts + short(at + 10)); font.readFully(it) }.toString(Charsets.UTF_16BE)
            }
            // 16: the whole family, where 1 only holds four fonts.
            val family = names[16] ?: names.getValue(1)
            val os2 = tables.getValue("OS/2")
            val weight = short(os2 + 4)
            val isItalic = short(os2 + 62) and 1 != 0
            fun face(names: List<String?>, weight: Int, axes: Map<String, Float>, weights: IntRange?) = Face(file, names.filterNotNull().map { it.lowercase() }.toSet(), family.lowercase(), weight, isItalic, axes, weights)
            val itself = listOf(names[6], names[4])
            val fvar = tables["fvar"] ?: return listOf(face(itself, weight, emptyMap(), null))

            // A font that varies: its axes, then the fonts it has a name for.
            fun fixed(at: Long) = int(at) / 65_536f
            val axes = (0 until short(fvar + 8)).map { index ->
                val at = fvar + short(fvar + 4) + index * short(fvar + 10)
                Triple(ByteArray(4).also { font.seek(at); font.readFully(it) }.decodeToString(), fixed(at + 8), fixed(at + 4) to fixed(at + 12))
            }
            val weights = axes.firstOrNull { it.first == "wght" }?.third?.let { it.first.toInt()..it.second.toInt() }
            val first = face(itself, weight, axes.associate { it.first to it.second }, weights)
            val size = short(fvar + 14)
            val instances = fvar + short(fvar + 4) + axes.size * short(fvar + 10)
            listOf(first) + (0 until short(fvar + 12)).map { index ->
                val at = instances + index * size
                val values = axes.withIndex().associate { (place, axis) -> axis.first to fixed(at + 4 + place * 4) }
                // Its PostScript name is only written in some fonts. Otherwise: "Family-SemiBold".
                val written = if (size >= 6 + axes.size * 4) names[short(at + 4 + axes.size * 4)] else null
                val prefix = names[25] ?: family.filter { it.isLetterOrDigit() }
                face(listOf(written ?: "$prefix-${names[short(at)].orEmpty().replace(" ", "")}"), values["wght"]?.toInt() ?: weight, values, weights)
            }
        }
    }
}
