package io.github.frankois944.salangane.gradle

import groovy.json.JsonSlurper
import java.io.File
import org.gradle.api.GradleException
import org.gradle.api.provider.ProviderFactory

/** A `.kotlin("Module", "group:name:version")` target of `Package.swift`, or `.kotlin("Module", "android.bluetooth")`. */
class KotlinModule(val name: String, val libraries: List<String>, val dependencies: List<String>)

/** The `androidSettings` of `Package.swift`. */
class AndroidSettings(val id: String, val name: String, val version: String, val build: Int, val permissions: List<String>, /** The folder of its Kotlin, from the one of `Package.swift`. */ val kotlin: String)

/** What `Package.swift` says about the app. SwiftPM reads it for us: nothing has to be repeated in Gradle. */
class SwiftPackage(val library: String, /** The app's folder, and those of its folders that go to Android. */ val folder: String, val sources: List<String>, /** Where the Swift of its other modules is. */ val modules: List<String>, val kotlinModules: List<KotlinModule>, val settings: AndroidSettings) {
    companion object {
        fun read(folder: File, swift: File, providers: ProviderFactory): SwiftPackage {
            val text = providers.exec {
                commandLine(swift.path, "package", "--package-path", folder.path, "--scratch-path", folder.resolve(".build/manifest").path, "dump-package")
            }.standardOutput.asText.get()
            val content = JsonSlurper().parseText(text)
            // `"type": { "library": ["dynamic"] }`
            val library = content.list("products").firstOrNull { "dynamic" in (((it as Map<*, *>)["type"] as Map<*, *>)["library"] as? List<*>).orEmpty() }
                ?: throw GradleException("$folder/Package.swift has no library of type .dynamic: it is the one Android opens")
            val name = (library as Map<*, *>)["name"] as String
            val app = content.list("targets").first { (it as Map<*, *>)["name"] in library.list("targets") } as Map<*, *>
            val kotlinModules = content.list("targets").map { target ->
                KotlinModule((target as Map<*, *>)["name"] as String, target.defines("KOTLIN_IMPORT"),
                    target.list("dependencies").mapNotNull { ((it as Map<*, *>)["byName"] as? List<*>)?.first() as? String })
            }.filter { it.libraries.isNotEmpty() }.let(::checked)
            val modules = content.list("targets").map { it as Map<*, *> }.filter { target -> target["name"] != app["name"] && kotlinModules.none { it.name == target["name"] } }
            fun values(key: String) = content.list("targets").flatMap { it.defines("ANDROID_$key") }
            val id = values("ID").firstOrNull() ?: throw GradleException("$folder/Package.swift does not describe the Android app: androidSettings is missing")
            val sources = app["path"] as? String ?: "Sources/$name"
            // An older `Package.swift`, which `android` has not updated yet, does not say it: this is where the Kotlin was.
            val kotlin = values("KOTLIN").firstOrNull() ?: "$sources/Android/Kotlin"
            val settings = AndroidSettings(id, values("NAME").firstOrNull() ?: name, values("VERSION").firstOrNull() ?: "1.0", values("BUILD").firstOrNull()?.toInt() ?: 1, values("PERMISSION"), kotlin)
            return SwiftPackage(name, sources, (app["sources"] as? List<*>).orEmpty().map { it as String }, modules.map { it["path"] as? String ?: "Sources/${it["name"]}" }, kotlinModules, settings)
        }

        /** Modules every app is built with, which another one would hide. SwiftPM itself refuses the names of Salangane's own (`UIKit`, `os`). */
        private val taken = setOf("Foundation", "JavaUtil", "Swift", "SwiftJava", "SwiftJavaJNICore")

        /** Says at once what would only fail much later, or without a clear reason. Then each module after those it uses. */
        private fun checked(modules: List<KotlinModule>): List<KotlinModule> {
            modules.firstOrNull { it.name in taken }?.let { throw GradleException(".kotlin(\"${it.name}\") has the name of a module that already exists: choose another one") }
            val app = modules.filter { it.libraries == listOf("app") }
            if (app.size > 1) throw GradleException("The app's own Kotlin is imported twice, by ${app.joinToString(" and ") { ".kotlin(\"${it.name}\")" }}: keep only .kotlin(\"KotlinImporter\")")
            val sorted = linkedSetOf<KotlinModule>()
            // SwiftPM has already refused a circle.
            fun add(module: KotlinModule) { modules.filter { it.name in module.dependencies }.forEach(::add); sorted += module }
            modules.forEach(::add)
            return sorted.toList()
        }

        /** The free text `Package.swift` lets through, in C settings: "KEY=value". */
        private fun Any?.defines(key: String) = list("settings").mapNotNull { (((it as Map<*, *>)["kind"] as Map<*, *>)["define"] as? Map<*, *>)?.get("_0") as? String }.filter { it.startsWith("$key=") }.map { it.substringAfter('=') }
        private fun Any?.list(key: String) = (this as Map<*, *>)[key] as List<*>
    }
}
