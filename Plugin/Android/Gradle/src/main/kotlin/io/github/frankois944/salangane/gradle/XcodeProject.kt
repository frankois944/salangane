package io.github.frankois944.salangane.gradle

import groovy.json.JsonException
import groovy.json.JsonSlurper
import java.io.File
import java.io.Serializable
import java.nio.file.FileSystems
import org.gradle.api.file.Directory
import org.gradle.api.provider.ProviderFactory

/**
 * What the Xcode project next to `Package.swift` says of the resources: Android takes those that every platform takes. Without a project, all of them.
 *
 * Only `EXCLUDED_SOURCE_FILE_NAMES` counts, and what `INCLUDED_SOURCE_FILE_NAMES` takes back, as the target that starts `android` sees them.
 * Their values for one of Apple's systems (`[sdk=iphoneos*]`) say nothing of Android.
 *
 * `unread`: the project, when it cannot be read. Nothing is left out then, and the build says it.
 */
class XcodeProject private constructor(private val excluded: List<String>, private val included: List<String>, val unread: String? = null) : Serializable {
    fun takes(file: File): Boolean = (catalog(file) ?: file).let { resource -> included.any { fits(resource, it) } || excluded.none { fits(resource, it) } }

    // Like Xcode: "a.png" is a name, in any folder, and "*/Common/a.png" the end of a path. A star does not cross folders.
    private fun fits(file: File, pattern: String): Boolean {
        val wanted = pattern.split("/").filter { it.isNotEmpty() }
        val parts = file.invariantSeparatorsPath.split("/").filter { it.isNotEmpty() }.takeLast(wanted.size)
        return parts.size == wanted.size && parts.zip(wanted).all { (part, one) -> FileSystems.getDefault().getPathMatcher("glob:$one").matches(File(part).toPath()) }
    }

    companion object {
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
            val levels = listOfNotNull(target, content).map { it["build-settings"] as? Map<*, *> ?: emptyMap<String, Any>() }
            fun value(key: String, level: Int, depth: Int = 0): String {
                val found = (level until levels.size).firstOrNull { key in levels[it] } ?: return ""
                val written = levels[found][key].let { if (it is List<*>) it.joinToString(" ") else it.toString() }
                return if (depth > 20) written else Regex("\\$[({](\\w+)[)}]").replace(written) { match ->
                    if (match.groupValues[1] == "inherited") value(key, found + 1, depth + 1) else value(match.groupValues[1], 0, depth + 1)
                }
            }
            // A name with a space is written between quotes.
            fun names(key: String) = Regex("\"([^\"]+)\"|(\\S+)").findAll(value(key, 0)).map { it.groupValues[1].ifEmpty { it.groupValues[2] } }.toList()
            return XcodeProject(names("EXCLUDED_SOURCE_FILE_NAMES"), names("INCLUDED_SOURCE_FILE_NAMES"))
        }
    }
}
