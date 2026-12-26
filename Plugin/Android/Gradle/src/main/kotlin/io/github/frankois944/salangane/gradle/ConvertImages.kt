package io.github.frankois944.salangane.gradle

import com.android.ide.common.vectordrawable.Svg2Vector
import groovy.json.JsonException
import groovy.json.JsonSlurper
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.text.Normalizer
import javax.imageio.ImageIO
import javax.lang.model.SourceVersion
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction

/**
 * The images of the asset catalogs (`.xcassets`), given to Android as resources: "My Logo" becomes `R.drawable.my_logo`, with a file for each density, for the dark theme and for tablets.
 *
 * A PNG or a JPEG is copied as it is, never written again: nothing of its quality is lost. An SVG becomes Android's own kind of drawing, which stays sharp at every size.
 * What Android cannot show in the same way is left out, with a warning.
 * Swift keeps the name of the catalog: `values/salangane_images.xml` says which drawable it is (`Images.kt`).
 */
abstract class ConvertImages : ResourceTask() {
    /** Everything in the catalogs. */
    @get:InputFiles abstract val files: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    /** One file of an image. `theme`: "light", "dark", or nothing for both. `density`: nothing for a drawing, made for all of them. `vector`: that drawing, for Android. */
    private class Variant(val file: File, val idiom: String, val theme: String?, val density: String?, val vector: ByteArray?)
    private class Picture(val name: String, val isTemplate: Boolean, val variants: List<Variant>)

    @TaskAction fun convert() {
        start()
        val folder = output.get().asFile
        folder.deleteRecursively()
        val names = HashSet<String>()
        val drawables = LinkedHashMap<String, Picture>()
        for (picture in files.files.mapNotNull(XcodeProject::catalog).distinct().sorted().flatMap { read(it, names) }.sortedBy { it.name }) {
            val name = drawableName(picture.name, drawables.keys)
            drawables[name] = picture
            fun write(qualifiers: String, variants: List<Variant>) {
                for (variant in variants.distinctBy { it.density }) {
                    val file = folder.resolve("drawable$qualifiers${variant.density?.let { "-$it" }.orEmpty()}/$name.${if (variant.vector == null) kind(start(variant.file)) else "xml"}")
                    if (variant.vector == null) variant.file.copyTo(file) else { file.parentFile.mkdirs(); file.writeBytes(variant.vector) }
                }
            }
            // Android looks at the size of the device before the theme: tablets need both, or none.
            for ((screen, idioms) in listOf("" to listOf("iphone", "universal", "ipad"), "-sw600dp" to listOf("ipad", "universal", "iphone"))) {
                if (screen.isNotEmpty() && picture.variants.map { it.idiom == "ipad" }.distinct().size < 2) continue
                val own = idioms.firstNotNullOf { idiom -> picture.variants.filter { it.idiom == idiom }.ifEmpty { null } }
                val (light, dark) = listOf(listOf("light", null, "dark"), listOf("dark", null, "light")).map { themes -> themes.firstNotNullOf { theme -> own.filter { it.theme == theme }.ifEmpty { null } } }
                write(screen, light)
                if (dark != light) write("$screen-night", dark)
            }
        }
        folder.resolve("values").mkdirs()
        fun items(kind: String, name: String, values: List<String>) = "    <$kind name=\"$name\">\n${values.joinToString("") { "        <item>$it</item>\n" }}    </$kind>\n"
        folder.resolve("values/salangane_images.xml").writeText("<resources>\n" +
            items("string-array", "salangane_images\" translatable=\"false", drawables.values.map { "\"${androidString(it.name).replace("&", "&amp;").replace("<", "&lt;")}\"" }) +
            items("array", "salangane_drawables", drawables.keys.map { "@drawable/$it" }) +
            items("integer-array", "salangane_templates", drawables.values.map { if (it.isTemplate) "1" else "0" }) + "</resources>\n")
    }

    // What the catalog says

    /** Its images that Android can use. `names`: those already seen, to be completed. */
    private fun read(catalog: File, names: MutableSet<String>): List<Picture> = catalog.walkTopDown().filter { it.isDirectory }.sorted().mapNotNull { folder ->
        val contents = folder.resolve(CONTENTS)
        when (folder.extension) {
            "imageset" -> contents(contents)?.let { values ->
                val name = name(folder, catalog)
                if (!names.add(name)) { warn(contents, "ignored: another image is already named \"$name\""); return@mapNotNull null }
                Picture(name, (values["properties"] as? Map<*, *>)?.get("template-rendering-intent") == "template", variants(contents, values)).takeIf { it.variants.isNotEmpty() }
            }
            // An app has an accent color even when it chose none: only what is filled in is missing on Android.
            in OTHERS -> { if (contents.exists() && Regex("\"(color|filename)\"").containsMatchIn(contents.readText())) warn(contents, "ignored: Android cannot use ${OTHERS[folder.extension]} of a catalog yet, only its images"); null }
            else -> null
        }
    }.toList()

    private fun contents(file: File): Map<*, *>? = try { JsonSlurper().parse(file) as? Map<*, *> } catch (_: JsonException) { null } catch (_: IOException) { null }
        .also { if (it == null) warn(file, "ignored: this file cannot be read") }

    /** "Shapes/dot" when its folder asks for it, "dot" otherwise. */
    private fun name(folder: File, catalog: File): String =
        generateSequence(folder.parentFile) { it.parentFile }.takeWhile { it != catalog }.filter { it.resolve(CONTENTS).exists() && Regex("\"provides-namespace\"\\s*:\\s*true").containsMatchIn(it.resolve(CONTENTS).readText()) }
            .fold(folder.nameWithoutExtension) { name, parent -> "${parent.name}/$name" }

    private fun variants(contents: File, values: Map<*, *>): List<Variant> {
        val special = LinkedHashSet<String>()
        // The others are for Apple's other devices.
        val images = (values["images"] as? List<*>).orEmpty().map { it as Map<*, *> }.filter { "filename" in it && (it["idiom"] ?: "universal") in listOf("universal", "iphone", "ipad") }
        if (images.isEmpty()) warn(contents, "ignored: it has no image for a phone nor a tablet")
        val variants = images.mapNotNull { image ->
            val file = contents.resolveSibling(image["filename"] as String)
            val appearances = (image["appearances"] as? List<*>).orEmpty().associate { (it as Map<*, *>)["appearance"] to it["value"] }
            if ("resizing" in image) special += "the parts to stretch"
            val unknown = image.keys.filter { it !in KNOWN && !(it == "display-gamut" && image[it] == "sRGB") } + appearances.keys.filter { it != "luminosity" }
            special += unknown.map { KINDS[it] ?: "$it" }
            if (unknown.isNotEmpty()) return@mapNotNull null
            val scale = (image["scale"] as? String ?: "1x")
            fun variant(vector: ByteArray?) = Variant(file, image["idiom"] as? String ?: "universal", appearances["luminosity"] as String?, if (vector == null) DENSITIES[scale] else null, vector)
            when {
                !file.exists() -> { warn(contents, "ignored: ${file.name} is missing"); null }
                file.extension.lowercase() != "svg" -> if (isUsable(file)) variant(null) else null
                scale == "1x" -> vector(file)?.let(::variant)
                else -> { warn(file, "ignored: Android takes an SVG as a single file for every scale"); null }
            }
        }
        if (special.isNotEmpty()) warn(contents, "ignored: ${special.joinToString(", ")}")
        return variants
    }

    // The files

    private fun start(file: File) = file.inputStream().use { it.readNBytes(START) }
    private fun ByteArray.text() = toString(Charsets.ISO_8859_1)

    /** What the file is: its name is not enough, Android refuses a PNG that is not one. */
    private fun kind(start: ByteArray): String? = start.text().let { if (it.startsWith("\u0089PNG\r\n")) "png" else if (it.startsWith("\u00FF\u00D8\u00FF")) "jpg" else null }

    /** Android shows this file as Apple does, without a change. */
    private fun isUsable(file: File): Boolean {
        val start = start(file)
        val kind = kind(start)
        val problem = when {
            kind == null -> "Android only takes PNG, JPEG and SVG images"
            !isReadable(file, kind) -> "this image cannot be read"
            isTurned(start) -> "this photo is turned by its Exif orientation, which Android does not follow"
            else -> return true
        }
        warn(file, "ignored: $problem")
        return false
    }

    /** The colors of some JPEG files are unknown to Java, but not to Android: for them, only the size. */
    private fun isReadable(file: File, kind: String): Boolean = try {
        if (kind == "png") ImageIO.read(file) != null
        else ImageIO.createImageInputStream(file).use { input -> ImageIO.getImageReaders(input).next().run { this.input = input; getWidth(0) > 0 } }
    } catch (_: IOException) { false }

    /** A phone writes in a photo how it was held (Exif, tag 0x112): 1 when it is already straight. */
    private fun isTurned(start: ByteArray): Boolean {
        val at = start.text().indexOf("Exif\u0000\u0000") + 6
        if (at < 6) return false
        val tags = ByteBuffer.wrap(start, at, start.size - at).slice().order(if (start[at] == 'I'.code.toByte()) ByteOrder.LITTLE_ENDIAN else ByteOrder.BIG_ENDIAN)
        return try { tags.getInt(4).let { first -> (0 until tags.getShort(first)).map { first + 2 + it * 12 }.any { tags.getShort(it).toInt() == 0x112 && tags.getShort(it + 8) > 1 } } } catch (_: IndexOutOfBoundsException) { false }
    }

    /** An SVG, as Google's tool writes it for Android. It does not know everything: a drawing with a part missing is not the same drawing. */
    private fun vector(file: File): ByteArray? {
        val vector = ByteArrayOutputStream()
        val problem = try { Svg2Vector.parseSvgToXml(file.toPath(), vector) } catch (e: IllegalStateException) { "ERROR: ${e.message}" }
        if ("ERROR" !in problem) return vector.toByteArray()
        val line = Regex("line (\\d+)").find(problem)?.groupValues?.get(1)?.toInt() ?: 1
        warn(file, "ignored, Android's tool cannot convert this SVG: ${problem.trim().lines().joinToString("; ") { it.substringAfter(": ") }}", line)
        return null
    }

    private companion object {
        const val CONTENTS = "Contents.json"
        /** Enough to see what comes before the pixels. */
        const val START = 16_384
        /** A point has one pixel in the first one, two in the second one… */
        val DENSITIES = mapOf("1x" to "mdpi", "2x" to "xhdpi", "3x" to "xxhdpi")
        val OTHERS = mapOf("colorset" to "the colors", "dataset" to "the data", "symbolset" to "the symbols")
        val KNOWN = listOf("filename", "idiom", "scale", "appearances", "resizing")
        val KINDS = mapOf("contrast" to "high contrast", "locale" to "languages", "display-gamut" to "Display P3", "width-class" to "size classes", "height-class" to "size classes", "language-direction" to "reading direction")

        /** Android wants "folder_my_logo" where the catalog says "Folder/My Logo", and refuses the words of Java. */
        fun drawableName(name: String, taken: Set<String>): String {
            val plain = Normalizer.normalize(name, Normalizer.Form.NFD).replace(Regex("\\p{M}"), "").replace(Regex("([a-z0-9])([A-Z])"), "$1_$2").lowercase().replace(Regex("[^a-z0-9]+"), "_").trim('_')
            val valid = if (plain.isEmpty() || plain[0].isDigit() || SourceVersion.isKeyword(plain)) "image_$plain".trimEnd('_') else plain
            return generateSequence(1) { it + 1 }.map { if (it == 1) valid else "${valid}_$it" }.first { it !in taken }
        }
    }
}
