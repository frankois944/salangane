import com.android.build.api.artifact.ScopedArtifact
import com.android.build.api.variant.ScopedArtifacts
import java.util.Properties
import javax.inject.Inject

plugins {
    id("com.android.application")
}

/** Les fichiers de `Commun` qui ne sont pas du Swift (textes traduits, données) : Swift les lit sous le même nom. */
abstract class CopyResources : DefaultTask() {
    @get:InputFiles abstract val files: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun copy() {
        output.get().asFile.deleteRecursively()
        for (file in files) file.copyTo(output.get().file("app/${file.name}").asFile, overwrite = true)
    }
}

/** Les classes Kotlin et Java de `swift-java.config`, de l'app ou de ses bibliothèques, refaites en Swift. */
abstract class ImportKotlin @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appJars: ListProperty<RegularFile>
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appFolders: ListProperty<Directory>
    @get:Classpath abstract val libraries: ConfigurableFileCollection
    @get:InputFile @get:PathSensitive(PathSensitivity.RELATIVE) abstract val config: RegularFileProperty
    @get:InputFile @get:PathSensitive(PathSensitivity.RELATIVE) abstract val script: RegularFileProperty
    @get:Input abstract val tools: Property<String>
    @get:Internal abstract val module: DirectoryProperty
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun run() {
        val paths = temporaryDir.resolve("chemins.txt")
        paths.writeText((appFolders.get().map { it.asFile } + appJars.get().map { it.asFile } + libraries).joinToString("\n", postfix = "\n") { it.path })
        processes.exec {
            environment("OUTILS_ANDROID", tools.get())
            commandLine(script.get().asFile.path, module.get().asFile.path, paths.path)
        }
    }
}

/** Les écrans de `Commun`, compilés pour Android. */
abstract class BuildSwift @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val sources: ConfigurableFileCollection
    @get:Input abstract val tools: Property<String>
    @get:Input abstract val library: Property<String>
    @get:Internal abstract val script: RegularFileProperty
    @get:Internal abstract val swiftPackage: DirectoryProperty
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun build() {
        processes.exec {
            environment("OUTILS_ANDROID", tools.get())
            commandLine(script.get().asFile.path, swiftPackage.get().asFile.path, library.get(), output.get().asFile.path)
        }
    }
}

val shared = rootProject.layout.projectDirectory.dir("../Commun")
val framework = rootProject.layout.projectDirectory.dir("../../Swift")
val screens = rootProject.layout.projectDirectory.dir("ecrans")

// Propre à chaque machine : `outils.swift` dans local.properties, hors du dépôt, ou OUTILS_ANDROID.
val swiftTools = providers.environmentVariable("OUTILS_ANDROID").orElse(
    providers.fileContents(rootProject.layout.projectDirectory.file("local.properties")).asText.map { text -> Properties().apply { load(text.reader()) }.getProperty("outils.swift").orEmpty() })
val importedModule = screens.dir("Sources/KotlinImporte")

val importKotlin = tasks.register<ImportKotlin>("importKotlin") {
    config.set(importedModule.file("swift-java.config"))
    script.set(framework.file("importer.sh"))
    tools.set(swiftTools)
    module.set(importedModule)
    output.set(importedModule.dir("Genere"))
    libraries.from(androidComponents.sdkComponents.bootClasspath)
}
val copyResources = tasks.register<CopyResources>("copyResources") {
    files.from(shared.asFileTree.matching { exclude("**/*.swift", "**/.*") })
}
val buildSwift = tasks.register<BuildSwift>("buildSwift") {
    tools.set(swiftTools)
    library.set("Exemple")
    script.set(framework.file("construire.sh"))
    swiftPackage.set(screens)
    sources.from(
        shared.asFileTree.matching { include("**/*.swift") },
        framework.asFileTree.matching { exclude(".build/**") },
        screens.asFileTree.matching { include("Package.swift", "Sources/Exemple/Propre/**") },
        importKotlin.flatMap { it.output },
    )
}

android {
    namespace = "io.github.frankois944.salangane.exemple"
    compileSdk = 37
    defaultConfig {
        applicationId = "io.github.frankois944.salangane.exemple"
        // Le même que dans construire.sh et dans la bibliothèque Kotlin.
        minSdk = 24
        targetSdk = 37
        versionCode = 1
        versionName = "0.1"
        // Swift n'est compilé que pour ces processeurs : presque tous les appareils, et l'émulateur d'un Mac récent.
        ndk { abiFilters += "arm64-v8a" }
    }
}

androidComponents {
    onVariants(selector().withBuildType("debug")) {
        // Les classes de l'app, puis celles de toutes ses bibliothèques, même indirectes : l'outil doit pouvoir toutes les ouvrir.
        it.artifacts.forScope(ScopedArtifacts.Scope.PROJECT).use(importKotlin).toGet(ScopedArtifact.CLASSES, ImportKotlin::appJars, ImportKotlin::appFolders)
        val classes = it.runtimeConfiguration.incoming.artifactView { attributes { attribute(Attribute.of("artifactType", String::class.java), "android-classes-jar") } }
        importKotlin.configure { libraries.from(classes.files) }
    }
    onVariants {
        it.sources.assets?.addGeneratedSourceDirectory(copyResources, CopyResources::output)
        it.sources.jniLibs?.addGeneratedSourceDirectory(buildSwift, BuildSwift::output)
    }
}

dependencies { implementation(project(":salangane")) }
