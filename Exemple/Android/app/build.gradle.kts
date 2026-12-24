import com.android.build.api.artifact.ScopedArtifact
import com.android.build.api.variant.ScopedArtifacts
import java.io.ByteArrayOutputStream
import java.io.OutputStream
import java.nio.file.Files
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

/** Appelle SwiftPM. Il faut, dans le dossier `tools`, le Swift de swift.org (celui de Xcode ne vise pas Android), son SDK Android et le NDK. */
abstract class SwiftTask @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    @get:Input abstract val tools: Property<String>
    @get:Internal abstract val swiftPackage: DirectoryProperty

    protected fun tool(name: String): File {
        if (tools.get().isEmpty()) throw GradleException("Dire où sont les outils Swift : outils.swift dans local.properties, ou OUTILS_ANDROID")
        return File(tools.get(), name).also { if (!it.exists()) throw GradleException("Il manque $it") }
    }
    /** À part : `swift package deploy-android` tient déjà `.build`, et s'y remettre attendrait sans fin. */
    @get:Internal protected val scratch get() = swiftPackage.get().asFile.resolve(".build/android")

    protected fun run(vararg command: String, output: OutputStream? = null, errors: OutputStream? = null, mayFail: Boolean = false) = processes.exec {
        commandLine(*command)
        environment("ANDROID_NDK_HOME", tool("android-ndk-r30").path)
        output?.let { standardOutput = it }
        errors?.let { errorOutput = it }
        isIgnoreExitValue = mayFail
    }.exitValue

    /** Compile, et rend le dossier où SwiftPM a rangé le résultat. */
    protected fun build(vararg options: String): File {
        val command = arrayOf(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "build", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", "release", *options)
        run(*command)
        val folder = ByteArrayOutputStream()
        run(*command, "--show-bin-path", output = folder)
        return File(folder.toString().trim())
    }
}

/** Les classes Kotlin et Java de `swift-java.config`, de l'app ou de ses bibliothèques, refaites en Swift par swift-java. */
abstract class ImportKotlin @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appJars: ListProperty<RegularFile>
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val appFolders: ListProperty<Directory>
    @get:Classpath abstract val libraries: ConfigurableFileCollection
    @get:InputFile @get:PathSensitive(PathSensitivity.RELATIVE) abstract val config: RegularFileProperty
    /** `Package.resolved`, qui dit la version exacte de swift-java. Absent tant que SwiftPM n'a rien cherché. */
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val versions: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    /** L'outil met plusieurs minutes à se compiler : il est gardé pour toutes les apps de ce Mac, un dossier par version. */
    private fun swiftJava(): File {
        val resolved = versions.singleFile
        if (!resolved.exists()) run(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "package", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "resolve")
        val revision = Regex(""""identity" : "swift-java",.*?"revision" : "(\w+)"""", RegexOption.DOT_MATCHES_ALL).find(resolved.readText())?.groupValues?.get(1)
            ?: throw GradleException("swift-java n'est pas dans $resolved")
        val caches = File(System.getProperty("user.home"), "Library/Caches/Salangane")
        val cached = caches.resolve("swift-java-$revision-swift-6.4.4-${System.getProperty("os.arch")}")
        if (cached.exists()) return cached

        logger.lifecycle("Première fois sur ce Mac : swift-java se compile, plusieurs minutes")
        val built = build("--product", "swift-java").resolve("swift-java")
        // Rempli à côté puis mis en place d'un coup : une compilation coupée, ou deux à la fois, ne laissent pas de cache à moitié fait.
        caches.mkdirs()
        val draft = Files.createTempDirectory(caches.toPath(), "brouillon").toFile()
        try {
            built.copyTo(draft.resolve("swift-java")).setExecutable(true)
            // Ce que swift-java sait déjà traduire, et qu'il relit à chaque import.
            val sources = scratch.resolve("checkouts/swift-java/Sources")
            sources.resolve("SwiftJava/swift-java.config").copyTo(draft.resolve("SwiftJava.config"))
            sources.resolve("JavaStdlib/JavaUtil/swift-java.config").copyTo(draft.resolve("JavaUtil.config"))
            if (!draft.renameTo(cached) && !cached.exists()) throw GradleException("Impossible d'écrire $cached")
        } finally { draft.deleteRecursively() }
        return cached
    }

    @TaskAction fun run() {
        val swiftJava = swiftJava()
        val folder = output.get().asFile
        folder.deleteRecursively()
        folder.mkdirs()
        // Un `--cp` par chemin : plusieurs dans le même font planter swift-java 0.7.0.
        val paths = (appFolders.get().map { it.asFile } + appJars.get().map { it.asFile } + libraries).filter { it.exists() }.flatMap { listOf("--cp", it.path) }
        // Ce qui n'a pas pu entrer se lit dans ce journal, à côté des fichiers.
        val journal = folder.resolve("journal.txt")
        val result = journal.outputStream().use {
            run(swiftJava.resolve("swift-java").path, "wrap-java", "--swift-module", config.get().asFile.parentFile.name, "-o", folder.path, "--config", config.get().asFile.path, *paths.toTypedArray(),
                "--depends-on", "SwiftJava=$swiftJava/SwiftJava.config", "--depends-on", "JavaUtil=$swiftJava/JavaUtil.config", output = it, errors = it, mayFail = true)
        }
        val lines = journal.readLines()
        if (result != 0) throw GradleException("swift-java a échoué :\n" + lines.takeLast(20).joinToString("\n"))
        logger.lifecycle("${folder.listFiles().orEmpty().count { it.extension == "swift" }} classes importées, ${lines.count { it.startsWith("[warning]") }} fonctions laissées de côté : $journal")
    }
}

/** Les écrans de `Commun`, compilés pour Android (ARM 64 bits, Android 9 au minimum). */
abstract class BuildSwift @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val sources: ConfigurableFileCollection
    @get:Input abstract val library: Property<String>
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun build() {
        val built = build("--swift-sdks-path", tool("sdk").path, "--swift-sdk", "swift-6.4.4-RELEASE_android", "--triple", "aarch64-unknown-linux-android28",
            "--static-swift-stdlib", "-Xswiftc", "-enforce-exclusivity=unchecked")
        val llvm = tool("android-ndk-r30/toolchains/llvm/prebuilt/darwin-x86_64")
        val folder = output.get().asFile.resolve("arm64-v8a")
        folder.mkdirs()
        val name = "lib${library.get()}.so"
        run("$llvm/bin/llvm-strip", "--strip-unneeded", "-o", folder.resolve(name).path, built.resolve(name).path)
        // Swift s'appuie dessus, et Android ne la fournit pas.
        llvm.resolve("sysroot/usr/lib/aarch64-linux-android/libc++_shared.so").copyTo(folder.resolve("libc++_shared.so"), overwrite = true)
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
    versions.from(screens.file("Package.resolved"))
    swiftPackage.set(screens)
    tools.set(swiftTools)
    output.set(importedModule.dir("Genere"))
    libraries.from(androidComponents.sdkComponents.bootClasspath)
}
val copyResources = tasks.register<CopyResources>("copyResources") {
    files.from(shared.asFileTree.matching { exclude("**/*.swift", "**/.*") })
}
val buildSwift = tasks.register<BuildSwift>("buildSwift") {
    tools.set(swiftTools)
    library.set("Exemple")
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
        // Le minimum du SDK Swift choisi dans `BuildSwift`.
        minSdk = 28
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
