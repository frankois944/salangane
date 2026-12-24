package io.github.frankois944.salangane.gradle

import groovy.json.JsonSlurper
import java.io.File
import org.gradle.api.GradleException
import org.gradle.api.provider.ProviderFactory

/** Une cible `.kotlin("Module", "groupe:nom:version")` de `Package.swift`. */
class KotlinModule(val name: String, val libraries: List<String>, val dependencies: List<String>)

/** Ce que `Package.swift` dit de l'app. SwiftPM le relit pour nous : rien n'est à répéter dans Gradle. */
class SwiftPackage(val library: String, /** Le dossier de l'app, et ceux de ses dossiers qui vont sur Android. */ val folder: String, val sources: List<String>, val kotlinModules: List<KotlinModule>) {
    companion object {
        fun read(folder: File, tools: String, providers: ProviderFactory): SwiftPackage {
            if (tools.isEmpty()) throw GradleException("Dire où sont les outils Swift : outils.swift dans local.properties, ou OUTILS_ANDROID")
            val text = providers.exec {
                commandLine("$tools/swift-6.4.4-RELEASE/usr/bin/swift", "package", "--package-path", folder.path, "--scratch-path", folder.resolve(".build/manifest").path, "dump-package")
            }.standardOutput.asText.get()
            val content = JsonSlurper().parseText(text)
            // `"type": { "library": ["dynamic"] }`
            val library = content.list("products").firstOrNull { "dynamic" in (((it as Map<*, *>)["type"] as Map<*, *>)["library"] as? List<*>).orEmpty() }
                ?: throw GradleException("$folder/Package.swift n'a pas de bibliothèque de type .dynamic : c'est elle qu'Android ouvre")
            val name = (library as Map<*, *>)["name"] as String
            val app = content.list("targets").first { (it as Map<*, *>)["name"] in library.list("targets") } as Map<*, *>
            return SwiftPackage(name, app["path"] as? String ?: "Sources/$name", (app["sources"] as? List<*>).orEmpty().map { it as String }, content.list("targets").map { target ->
                val defines = target.list("settings").mapNotNull { (((it as Map<*, *>)["kind"] as Map<*, *>)["define"] as? Map<*, *>)?.get("_0") as? String }
                KotlinModule((target as Map<*, *>)["name"] as String, defines.filter { it.startsWith("KOTLIN_IMPORT=") }.map { it.substringAfter('=') },
                    target.list("dependencies").mapNotNull { ((it as Map<*, *>)["byName"] as? List<*>)?.first() as? String })
            }.filter { it.libraries.isNotEmpty() })
        }

        private fun Any?.list(key: String) = (this as Map<*, *>)[key] as List<*>
    }
}
