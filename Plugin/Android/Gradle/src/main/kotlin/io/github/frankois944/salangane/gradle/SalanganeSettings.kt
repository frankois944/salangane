package io.github.frankois944.salangane.gradle

import java.io.File
import org.gradle.api.Plugin
import org.gradle.api.initialization.Settings
import org.gradle.api.initialization.resolve.RepositoriesMode

/** In `settings.gradle.kts`: adds Salangane's Android library, and what it takes to find the others. */
class SalanganeSettings : Plugin<Settings> {
    override fun apply(settings: Settings) {
        settings.dependencyResolutionManagement {
            @Suppress("UnstableApiUsage") repositoriesMode.set(RepositoriesMode.PREFER_SETTINGS)
            @Suppress("UnstableApiUsage") repositories { google(); mavenCentral() }
        }
        // What is built never goes in the app's project.
        settings.gradle.rootProject { layout.buildDirectory.set(layout.projectDirectory.dir("../.build/gradle/build")) }
        settings.include(":salangane")
        settings.project(":salangane").projectDir = root.resolve("Plugin/Android/Kotlin")
        // Nor next to the library: two apps built at the same time would write over each other.
        val built = settings.rootDir.resolve("../.build/gradle/salangane")
        settings.gradle.beforeProject { if (path == ":salangane") layout.buildDirectory.set(built) }
    }

    companion object {
        /** Salangane's folder, written when this plugin is built. */
        val root by lazy { File(SalanganeSettings::class.java.getResource("/salangane.txt")!!.readText().trim()) }
    }
}
