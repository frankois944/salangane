package io.github.frankois944.salangane.gradle

import java.io.File
import org.gradle.api.Plugin
import org.gradle.api.initialization.Settings
import org.gradle.api.initialization.resolve.RepositoriesMode

/** Dans `settings.gradle.kts` : ajoute la bibliothèque Android de Salangane, et de quoi trouver les autres. */
class SalanganeSettings : Plugin<Settings> {
    override fun apply(settings: Settings) {
        settings.dependencyResolutionManagement {
            @Suppress("UnstableApiUsage") repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
            @Suppress("UnstableApiUsage") repositories { google(); mavenCentral() }
        }
        settings.include(":salangane")
        settings.project(":salangane").projectDir = root.resolve("Plugin/Android/Kotlin")
    }

    companion object {
        /** Le dossier de Salangane, écrit à la compilation de ce plugin. */
        val root by lazy { File(SalanganeSettings::class.java.getResource("/salangane.txt")!!.readText().trim()) }
    }
}
