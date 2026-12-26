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
 * In the app's project: builds the Swift package and puts it in the app, with the Kotlin and Java libraries it asks for.
 *
 * The package is the folder that holds the Android project. What `Package.swift` says (identifier, name, version, permissions) is only a default value:
 * this plugin is applied first, so what the project writes in `android { }` wins.
 */
class SalanganeApp : Plugin<Project> {
    override fun apply(project: Project): Unit = with(project) {
        pluginManager.apply("com.android.application")
        val screens = rootProject.layout.projectDirectory.dir("..")
        // Specific to each machine, and only for the tools that are not in their usual folder: SWIFT_ANDROID_TOOLS, and `swift.tools` in local.properties, outside the repository.
        val swiftTools = providers.environmentVariable("SWIFT_ANDROID_TOOLS").orElse("").zip(
            providers.fileContents(rootProject.layout.projectDirectory.file("local.properties")).asText.map { text -> Properties().apply { load(text.reader()) }.getProperty("swift.tools").orEmpty() }.orElse("")) { variable, written -> "$variable:$written" }
        val swiftConfiguration = providers.gradleProperty("salangane.swift").orElse("release")
        val measures = providers.gradleProperty("salangane.coverage").map { it == "true" }.orElse(false)
        val places = Places.VARIABLES.associateWith { providers.environmentVariable(it).getOrElse("") }
        val swift = SwiftPackage.read(screens.asFile, Places(swiftTools.get(), null, places).swift, providers)
        val android = extensions.getByType<ApplicationAndroidComponentsExtension>()
        tasks.withType<SwiftTask>().configureEach {
            tools.set(swiftTools)
            variables.set(places)
            androidSDK.set(android.sdkComponents.sdkDirectory)
        }

        extensions.configure<ApplicationExtension> {
            compileSdk = 37
            namespace = swift.settings.id
            buildFeatures.resValues = true
            defaultConfig {
                applicationId = swift.settings.id
                versionCode = swift.settings.build
                versionName = swift.settings.version
                resValue("string", "salangane_name", androidString(swift.settings.name))
                // The same as in `SwiftTask` and in the Kotlin library.
                minSdk = 24
                targetSdk = 37
                // Swift is only built for these processors: almost every device, and the emulator of a recent Mac.
                ndk { abiFilters += "arm64-v8a" }
            }
        }
        // What the developer writes for Android only: Kotlin, images, a manifest. All of it is optional.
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
            versions.from(SalanganeSettings.root.resolve("Package.swift"))
            swiftPackage.set(screens)
            configuration.set(swiftConfiguration)
            coverage.set(measures)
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
            configuration.set(swiftConfiguration)
            coverage.set(measures)
            library.set(swift.library)
            debugger.set(layout.buildDirectory.file("debugger.json"))
            swiftPackage.set(screens)
            sources.from(
                SalanganeSettings.root.resolve("Package.swift"), fileTree(SalanganeSettings.root.resolve("Plugin/Sources")), fileTree(SalanganeSettings.root.resolve("Plugin/Android/Overrides")), fileTree(SalanganeSettings.root.resolve("Plugin/AddOverrides")),
                screens.asFileTree.matching { include("Package.swift", "*.xcodeproj/project.xcproj"); include(swift.sources.ifEmpty { listOf("") }.flatMap { listOf("${swift.folder}/$it/**/*.swift", "${swift.folder}/$it/**/*.xcstrings") }.map { it.replace("//", "/") }); include(swift.modules.map { "$it/**/*.swift" }) },
                importKotlin.map { it.output },
            )
        }

        android.onVariants(android.selector().withBuildType("debug")) { variant ->
            // The app's classes, then those of all its libraries, even indirect ones: the tool must be able to open them all.
            variant.artifacts.forScope(ScopedArtifacts.Scope.PROJECT).use(importKotlin).toGet(ScopedArtifact.CLASSES, ImportKotlin::appJars, ImportKotlin::appFolders)
            val classes = variant.runtimeConfiguration.incoming.artifactView { attributes { attribute(Attribute.of("artifactType", String::class.java), "android-classes-jar") } }
            importKotlin.configure {
                libraries.from(classes.files)
                libraryJars.putAll(classes.artifacts.resolvedArtifacts.map { all ->
                    all.mapNotNull { artifact -> (artifact.id.componentIdentifier as? ModuleComponentIdentifier)?.let { "${it.group}:${it.module}" to artifact.file.path } }.toMap()
                })
            }
        }
        val writePermissions = tasks.register<WritePermissions>("writePermissions") { permissions.set(swift.settings.permissions) }
        android.onVariants { variant ->
            variant.sources.manifests.addGeneratedManifestFile(writePermissions, WritePermissions::output)
            variant.sources.assets?.addGeneratedSourceDirectory(copyResources, CopyResources::output)
            variant.sources.jniLibs?.addGeneratedSourceDirectory(buildSwift, BuildSwift::output)
        }
    }
}
