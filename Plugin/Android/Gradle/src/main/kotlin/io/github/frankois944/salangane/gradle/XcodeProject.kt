package io.github.frankois944.salangane.gradle

import groovy.json.JsonException
import groovy.json.JsonSlurper
import java.io.File
import java.io.Serializable
import java.nio.file.FileSystems
import javax.xml.parsers.DocumentBuilderFactory
import org.w3c.dom.Element
import org.xml.sax.SAXException
import org.gradle.api.file.Directory
import org.gradle.api.provider.ProviderFactory

/**
 * What the Xcode project next to `Package.swift` says of the resources: Android takes those that every platform takes. Without a project, all of them.
 *
 * Only `EXCLUDED_SOURCE_FILE_NAMES` counts, and what `INCLUDED_SOURCE_FILE_NAMES` takes back, as the target that starts `android` sees them.
 * Their values for one of Apple's systems (`[sdk=iphoneos*]`) say nothing of Android.
 *
 * `unread`: the project, when it cannot be read. Nothing is left out then, and the build says it.
 *
 * `plist`: the `Info.plist` of the app, as `INFOPLIST_FILE` names it.
 */
class XcodeProject private constructor(private val excluded: List<String>, private val included: List<String>, val unread: String? = null, val plist: String? = null) : Serializable {
    fun takes(file: File): Boolean = (catalog(file) ?: file).let { resource -> included.any { fits(resource, it) } || excluded.none { fits(resource, it) } }

    // Like Xcode: "a.png" is a name, in any folder, and "*/Common/a.png" the end of a path. A star does not cross folders.
    private fun fits(file: File, pattern: String): Boolean {
        val wanted = pattern.split("/").filter { it.isNotEmpty() }
        val parts = file.invariantSeparatorsPath.split("/").filter { it.isNotEmpty() }.takeLast(wanted.size)
        return parts.size == wanted.size && parts.zip(wanted).all { (part, one) -> FileSystems.getDefault().getPathMatcher("glob:$one").matches(File(part).toPath()) }
    }

    /** The fonts an `Info.plist` has the iPhone load (`UIAppFonts`), each with its line. `fonts` is null without that list: every font is taken then. */
    class Plist(val fonts: Map<String, Int>?, val isUnread: Boolean = false)

    companion object {
        fun readPlist(text: String): Plist {
            val root = try {
                val factory = DocumentBuilderFactory.newInstance()
                // It names a description of its format on Apple's site: a build does not go there.
                factory.setFeature("http://apache.org/xml/features/nonvalidating/load-external-dtd", false)
                factory.newDocumentBuilder().parse(text.byteInputStream()).documentElement
            } catch (_: SAXException) { return Plist(null, isUnread = true) }
            fun Element.children() = (0 until childNodes.length).mapNotNull { childNodes.item(it) as? Element }
            val entries = root.children().firstOrNull { it.tagName == "dict" }?.children().orEmpty()
            val key = entries.indexOfFirst { it.tagName == "key" && it.textContent == "UIAppFonts" }
            val list = entries.getOrNull(key + 1)?.takeIf { key >= 0 && it.tagName == "array" } ?: return Plist(null)
            val lines = text.lines()
            // Only its name: the files of the app are side by side, on the iPhone too.
            return Plist(list.children().associate { font -> font.textContent.substringAfterLast('/') to lines.indexOfFirst { font.textContent in it } + 1 })
        }

        /** An asset catalog is a folder, but a single resource: the one this file is in, if any. */
        fun catalog(file: File): File? = generateSequence(file) { it.parentFile }.lastOrNull { it.extension == "xcassets" }

        fun read(folder: Directory, providers: ProviderFactory): XcodeProject {
            val file = folder.asFile.listFiles().orEmpty().filter { it.extension == "xcodeproj" }.map { it.resolve("project.xcproj") }.sorted().firstOrNull { it.exists() } ?: return XcodeProject(emptyList(), emptyList())
            val text = providers.fileContents(folder.file(file.path)).asText.get()
            // Xcode writes a comma after the last element too, which is not JSON.
            val written = Regex("\"(?:\\\\.|[^\"\\\\])*\"|,(?=\\s*[}\\]])").replace(text) { if (it.value == ",") "" else it.value }
            val content = try { JsonSlurper().parseText(written) as Map<*, *> } catch (_: JsonException) { return XcodeProject(emptyList(), emptyList(), file.path) }
            val target = (content["targets"] as? List<*>).orEmpty().map { it as Map<*, *> }.firstOrNull { "android" in (it["build-tool-arguments"] as? String).orEmpty().split(" ") }
            // The target comes first, then the project it inherits from.
            fun settings(vararg from: Map<*, *>?) = listOfNotNull(*from).map { it["build-settings"] as? Map<*, *> ?: emptyMap<String, Any>() }
            fun value(levels: List<Map<*, *>>, key: String, level: Int, depth: Int = 0): String {
                val found = (level until levels.size).firstOrNull { key in levels[it] } ?: return ""
                val written = levels[found][key].let { if (it is List<*>) it.joinToString(" ") else it.toString() }
                return if (depth > 20) written else Regex("\\$[({](\\w+)[)}]").replace(written) { match ->
                    if (match.groupValues[1] == "inherited") value(levels, key, found + 1, depth + 1) else value(levels, match.groupValues[1], 0, depth + 1)
                }
            }
            val levels = settings(target, content)
            // A name with a space is written between quotes.
            fun names(key: String) = Regex("\"([^\"]+)\"|(\\S+)").findAll(value(levels, key, 0)).map { it.groupValues[1].ifEmpty { it.groupValues[2] } }.toList()
            // The `Info.plist` belongs to the app, not to the target that starts `android`: the first application of the project, as it is built for an iPhone.
            val app = (content["targets"] as? List<*>).orEmpty().map { it as Map<*, *> }.firstOrNull { it["product-type"] == "application" }
            val where = mapOf("SRCROOT" to ".", "PROJECT_DIR" to ".", "TARGET_NAME" to app?.get("name").toString())
            val ofApp = settings(app, content) + where
            val key = listOf("INFOPLIST_FILE[sdk=iphoneos*]", "INFOPLIST_FILE[sdk=iphone*]").firstOrNull { key -> ofApp.any { key in it } } ?: "INFOPLIST_FILE"
            val plist = value(ofApp, key, 0).ifEmpty { null }
            return XcodeProject(names("EXCLUDED_SOURCE_FILE_NAMES"), names("INCLUDED_SOURCE_FILE_NAMES"), plist = plist)
        }
    }
}
