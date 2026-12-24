package io.github.frankois944.salangane.gradle

import com.android.build.api.artifact.ScopedArtifact
import com.android.build.api.dsl.ApplicationExtension
import com.android.build.api.variant.ApplicationAndroidComponentsExtension
import com.android.build.api.variant.ScopedArtifacts
import java.util.Properties
import org.gradle.api.Plugin
import org.gradle.api.Project
import org.gradle.api.artifacts.component.ModuleComponentIdentifier
import org.gradle.api.attributes.Attribute
import org.gradle.kotlin.dsl.*

/**
 * Dans le module de l'app : compile le paquet Swift et le met dans l'app, avec les bibliothèques Kotlin et Java qu'il demande.
 *
 * La propriété `salangane.paquet` dit où il est. `swift package deploy-android` écrit ce projet lui-même.
 */
class SalanganeApp : Plugin<Project> {
    override fun apply(project: Project): Unit = with(project) {
        pluginManager.apply("com.android.application")
        val screens = rootProject.layout.projectDirectory.dir(providers.gradleProperty("salangane.paquet").get())
        // Propre à chaque machine : `outils.swift` dans local.properties, hors du dépôt, ou OUTILS_ANDROID.
        val swiftTools = providers.environmentVariable("OUTILS_ANDROID").orElse(
            providers.fileContents(rootProject.layout.projectDirectory.file("local.properties")).asText.map { text -> Properties().apply { load(text.reader()) }.getProperty("outils.swift").orEmpty() }).orElse("")
        val swift = SwiftPackage.read(screens.asFile, swiftTools.get(), providers)
        val android = extensions.getByType<ApplicationAndroidComponentsExtension>()

        extensions.configure<ApplicationExtension> {
            compileSdk = 37
            defaultConfig {
                // Le même que dans `SwiftTask` et dans la bibliothèque Kotlin.
                minSdk = 24
                targetSdk = 37
                // Swift n'est compilé que pour ces processeurs : presque tous les appareils, et l'émulateur d'un Mac récent.
                ndk { abiFilters += "arm64-v8a" }
            }
        }
        // Ce que le développeur écrit pour Android seulement : du Kotlin, des images, un manifeste. Tout est facultatif.
        val extras = screens.dir("${swift.folder}/Android/Kotlin")
        extensions.configure<ApplicationExtension> {
            sourceSets.getByName("main") {
                kotlin.directories += extras.asFile.path
                if (extras.dir("res").asFile.exists()) res.directories += extras.dir("res").asFile.path
            }
        }
        if (extras.file("AndroidManifest.xml").asFile.exists()) android.onVariants { it.sources.manifests.addStaticManifestFile(extras.file("AndroidManifest.xml").asFile.path) }
        dependencies {
            add("implementation", project(":salangane"))
            swift.kotlinModules.flatMap { it.libraries }.filter { it != "app" }.forEach { add("implementation", it) }
        }

        val importKotlin = tasks.register<ImportKotlin>("importKotlin") {
            versions.from(screens.file("Package.resolved"))
            swiftPackage.set(screens)
            tools.set(swiftTools)
            sources.set(screens.dir(".build/Generated"))
            output.from(swift.kotlinModules.map { screens.dir(".build/Generated/${it.name}") })
            for (module in swift.kotlinModules) {
                modules.put(module.name, module.libraries.joinToString(" "))
                dependencies.put(module.name, module.dependencies)
            }
            libraries.from(android.sdkComponents.bootClasspath)
        }
        val copyResources = tasks.register<CopyResources>("copyResources") {
            files.from(screens.dir(swift.folder).asFileTree.matching { include(swift.sources.map { "$it/**" }); exclude("**/*.swift", "**/.*", "Android/Kotlin/**") })
        }
        val buildSwift = tasks.register<BuildSwift>("buildSwift") {
            tools.set(swiftTools)
            library.set(swift.library)
            swiftPackage.set(screens)
            sources.from(
                SalanganeSettings.root.resolve("Package.swift"), fileTree(SalanganeSettings.root.resolve("Plugin/Sources")), fileTree(SalanganeSettings.root.resolve("Plugin/Android/Overrides")), fileTree(SalanganeSettings.root.resolve("Plugin/AddOverrides")),
                screens.asFileTree.matching { include("Package.swift"); include(swift.sources.ifEmpty { listOf("") }.map { "${swift.folder}/$it/**/*.swift".replace("//", "/") }) },
                importKotlin.map { it.output },
            )
        }

        android.onVariants(android.selector().withBuildType("debug")) { variant ->
            // Les classes de l'app, puis celles de toutes ses bibliothèques, même indirectes : l'outil doit pouvoir toutes les ouvrir.
            variant.artifacts.forScope(ScopedArtifacts.Scope.PROJECT).use(importKotlin).toGet(ScopedArtifact.CLASSES, ImportKotlin::appJars, ImportKotlin::appFolders)
            val classes = variant.runtimeConfiguration.incoming.artifactView { attributes { attribute(Attribute.of("artifactType", String::class.java), "android-classes-jar") } }
            importKotlin.configure {
                libraries.from(classes.files)
                libraryJars.putAll(classes.artifacts.resolvedArtifacts.map { all ->
                    all.mapNotNull { artifact -> (artifact.id.componentIdentifier as? ModuleComponentIdentifier)?.let { "${it.group}:${it.module}" to artifact.file.path } }.toMap()
                })
            }
        }
        android.onVariants { variant ->
            variant.sources.assets?.addGeneratedSourceDirectory(copyResources, CopyResources::output)
            variant.sources.jniLibs?.addGeneratedSourceDirectory(buildSwift, BuildSwift::output)
        }
    }
}
