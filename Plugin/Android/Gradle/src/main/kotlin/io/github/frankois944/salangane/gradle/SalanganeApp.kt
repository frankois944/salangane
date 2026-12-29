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
import org.gradle.api.tasks.TaskProvider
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
        val swiftConfiguration = providers.gradleProperty("salangane.swift").orElse("debug")
        val measures = providers.gradleProperty("salangane.coverage").map { it == "true" }.orElse(false)
        val ownCache = providers.gradleProperty("salangane.cache")
        val pause = providers.gradleProperty("salangane.pause").map { it.toLong() }.orElse(2_000L)
        val places = Places.VARIABLES.associateWith { providers.environmentVariable(it).getOrElse("") }
        val swift = SwiftPackage.read(screens.asFile, Places(swiftTools.get(), null, places).swift, providers)
        val android = extensions.getByType<ApplicationAndroidComponentsExtension>()
        tasks.withType<SwiftTask>().configureEach {
            tools.set(swiftTools)
            variables.set(places)
            cache.set(ownCache)
            retryPause.set(pause)
            androidSDK.set(android.sdkComponents.sdkDirectory)
        }

        // What Xcode says of the app, when `android` runs there: it comes before `Package.swift`. The namespace stays: it is the package of the generated Kotlin.
        fun fromXcode(key: String) = providers.gradleProperty("salangane.$key").orNull
        extensions.configure<ApplicationExtension> {
            compileSdk = 37
            namespace = swift.settings.id
            buildFeatures.resValues = true
            defaultConfig {
                applicationId = fromXcode("id") ?: swift.settings.id
                versionCode = fromXcode("build")?.toInt() ?: swift.settings.build
                versionName = fromXcode("version") ?: swift.settings.version
                resValue("string", "salangane_name", androidString(fromXcode("name") ?: swift.settings.name))
                // The same as in `SwiftTask` and in the Kotlin library.
                minSdk = 24
                targetSdk = 37
                // Swift is only built for these processors: almost every device, and the emulator of a recent Mac.
                ndk { abiFilters += "arm64-v8a" }
            }
            // Android refuses to install an app without a signature. This key is only for trying it, stores refuse it: the project gives its own.
            buildTypes.getByName("release").signingConfig = signingConfigs.getByName("debug")
            // The images reach the device as they are, in the release app too.
            buildTypes.getByName("release").isCrunchPngs = false
        }
        // What the developer writes for Android only: Kotlin, images, a manifest. All of it is optional.
        val extras = screens.dir(swift.settings.kotlin)
        // Gradle already builds what is in the project: the same file given twice would be a class written twice.
        val isInProject = listOf("kotlin", "java").any { extras.asFile.canonicalFile.startsWith(layout.projectDirectory.dir("src/main/$it").asFile.canonicalFile) }
        extensions.configure<ApplicationExtension> {
            sourceSets.getByName("main") {
                if (!isInProject) kotlin.directories += extras.asFile.path
                if (extras.dir("res").asFile.exists()) res.directories += extras.dir("res").asFile.path
            }
        }
        if (extras.file("AndroidManifest.xml").asFile.exists()) android.onVariants { it.sources.manifests.addStaticManifestFile(extras.file("AndroidManifest.xml").asFile.path) }
        dependencies {
            add("implementation", project(":salangane"))
            swift.kotlinModules.flatMap { it.libraries }.filter(ImportKotlin::isLibrary).forEach { add("implementation", it) }
        }

        // The Xcode project decides, as for Apple's platforms: what it leaves out everywhere does not come here either.
        val xcode = XcodeProject.read(screens, providers)
        val resources = screens.dir(swift.folder).asFileTree.matching { include(swift.sources.map { "$it/**" }); exclude("**/*.swift", "**/.*"); exclude { it.file.startsWith(extras.asFile) || !xcode.takes(it.file) } }
        // Read now, through Gradle: a change of the list is then seen by the next build.
        val plistFile = xcode.plist?.let { screens.file(it) }
        val list = plistFile?.let { providers.fileContents(it).asText.orNull }?.let(XcodeProject::readPlist)
        val copyResources = tasks.register<CopyResources>("copyResources") {
            files.from(resources.matching { exclude("**/*.xcassets/**") })
            xcode.unread?.let(unreadProject::set)
            if (list != null && (list.isUnread || list.fonts != null)) {
                plist.set(plistFile!!.asFile.path)
                unreadPlist.set(list.isUnread)
                fonts.set(list.fonts.orEmpty())
            }
        }
        val convertImages = tasks.register<ConvertImages>("convertImages") { files.from(resources.matching { include("**/*.xcassets/**") }) }
        // Two tasks for each version of the app. The debug one has the short names: it is the one built every day.
        val androidJar = android.sdkComponents.bootClasspath
        val earlier = mutableListOf<TaskProvider<out SwiftTask>>()
        // What the editor of Xcode reads takes almost half of a first build: it is only written when Xcode builds, which `android` says.
        val forXcode = fromXcode("xcode") == "true" && screens.asFile.listFiles().orEmpty().any { it.extension == "xcodeproj" }
        android.onVariants { variant ->
            val suffix = if (variant.name == "debug") "" else variant.name.replaceFirstChar { it.uppercase() }
            // The Swift of the debug app is not optimised: building it takes much less time, which is what counts while writing an app.
            val chosen = if (variant.buildType == "debug") swiftConfiguration else provider { "release" }
            // They all write the imported Swift in the same place, where `Package.swift` expects it: one version is finished before the next one starts.
            val before = earlier.toList()
            val importKotlin = tasks.register<ImportKotlin>("importKotlin$suffix") {
                mustRunAfter(before)
                versions.from(SalanganeSettings.root.resolve("Package.swift"))
                swiftPackage.set(screens)
                configuration.set(chosen)
                coverage.set(measures)
                sources.set(screens.dir(".build/Generated"))
                output.from(swift.kotlinModules.map { screens.dir(".build/Generated/${it.name}") })
                for (module in swift.kotlinModules) {
                    modules.put(module.name, module.libraries.joinToString(" "))
                    dependencies.put(module.name, module.dependencies)
                }
                libraries.from(androidJar)
                warnings.set(layout.buildDirectory.file("imports$suffix.txt"))
            }
            val sayWarnings = tasks.register<SayWarnings>("sayWarnings$suffix") { warnings.set(layout.buildDirectory.file("imports$suffix.txt")) }
            importKotlin.configure { finalizedBy(sayWarnings) }
            val buildSwift = tasks.register<BuildSwift>("buildSwift$suffix") {
                mustRunAfter(before)
                configuration.set(chosen)
                coverage.set(measures)
                library.set(swift.library)
                debugger.set(layout.buildDirectory.file("debugger$suffix.json"))
                swiftPackage.set(screens)
                sources.from(
                    SalanganeSettings.root.resolve("Package.swift"), fileTree(SalanganeSettings.root.resolve("Plugin/Sources")), fileTree(SalanganeSettings.root.resolve("Plugin/Android/Overrides")), fileTree(SalanganeSettings.root.resolve("Plugin/AddOverrides")),
                    screens.asFileTree.matching { include("Package.swift", "*.xcodeproj/project.xcproj"); include(swift.sources.ifEmpty { listOf("") }.flatMap { listOf("*.swift", "*.xcstrings", "*.xcassets/**/Contents.json").map { file -> "${swift.folder}/$it/**/$file" } }.map { it.replace("//", "/") }); include(swift.modules.map { "$it/**/*.swift" }) },
                    importKotlin.map { it.output },
                )
            }
            earlier += buildSwift
            if (forXcode && swift.kotlinModules.isNotEmpty()) {
                val prepareXcode = tasks.register<PrepareXcode>("prepareXcode$suffix") {
                    mustRunAfter(before)
                    swiftPackage.set(screens)
                    configuration.set(chosen)
                    coverage.set(measures)
                    modules.set(swift.kotlinModules.sortedBy { it.libraries != listOf("app") }.map { it.name })
                    sources.set(screens.dir(".build/Generated"))
                    generated.from(importKotlin.map { it.output })
                    salanganeKotlin.set(SalanganeSettings.root.resolve("Plugin/Sources/SalanganeKotlin"))
                    salangane.from(salanganeKotlin, SalanganeSettings.root.resolve("Package.swift"))
                    output.set(screens.dir(".build/xcode"))
                }
                importKotlin.configure { finalizedBy(prepareXcode) }
                earlier += prepareXcode
            }

            val writeCallbacks = tasks.register<WriteCallbacks>("writeCallbacks$suffix") {
                names.set(swift.kotlinModules.flatMap { it.libraries }.filter { it != "app" && !ImportKotlin.isLibrary(it) })
                platform.from(androidJar)
            }
            variant.artifacts.forScope(ScopedArtifacts.Scope.PROJECT).use(writeCallbacks).toAppend(ScopedArtifact.CLASSES, WriteCallbacks::output)

            // The app's classes, then those of all its libraries, even indirect ones: the tool must be able to open them all.
            variant.artifacts.forScope(ScopedArtifacts.Scope.PROJECT).use(importKotlin).toGet(ScopedArtifact.CLASSES, ImportKotlin::appJars, ImportKotlin::appFolders)
            val classes = variant.runtimeConfiguration.incoming.artifactView { attributes { attribute(Attribute.of("artifactType", String::class.java), "android-classes-jar") } }
            importKotlin.configure {
                libraries.from(classes.files)
                libraryJars.putAll(classes.artifacts.resolvedArtifacts.map { all ->
                    all.mapNotNull { artifact -> (artifact.id.componentIdentifier as? ModuleComponentIdentifier)?.let { "${it.group}:${it.module}" to artifact.file.path } }.toMap()
                })
            }
            variant.sources.jniLibs?.addGeneratedSourceDirectory(buildSwift, BuildSwift::output)
        }
        val writePermissions = tasks.register<WritePermissions>("writePermissions") { permissions.set(swift.settings.permissions) }
        android.onVariants { variant ->
            variant.sources.manifests.addGeneratedManifestFile(writePermissions, WritePermissions::output)
            variant.sources.assets?.addGeneratedSourceDirectory(copyResources, CopyResources::output)
            variant.sources.res?.addGeneratedSourceDirectory(convertImages, ConvertImages::output)
        }
    }
}
