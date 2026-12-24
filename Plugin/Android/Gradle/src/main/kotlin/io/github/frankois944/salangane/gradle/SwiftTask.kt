package io.github.frankois944.salangane.gradle

import groovy.json.JsonSlurper
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.OutputStream
import javax.inject.Inject
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.Internal
import org.gradle.process.ExecOperations

/** Appelle SwiftPM. Il faut, dans le dossier `tools`, le Swift de swift.org (celui de Xcode ne vise pas Android), son SDK Android et le NDK. */
abstract class SwiftTask @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    @get:Input abstract val tools: Property<String>
    @get:Internal abstract val swiftPackage: DirectoryProperty

    protected fun tool(name: String): File {
        if (tools.get().isEmpty()) throw GradleException("Dire où sont les outils Swift : outils.swift dans local.properties, ou OUTILS_ANDROID")
        return File(tools.get(), name).also { if (!it.exists()) throw GradleException("Il manque $it") }
    }
    @get:Internal protected val caches get() = File(System.getProperty("user.home"), "Library/Caches/Salangane")
    /**
     * Le même dossier pour toutes les apps de ce Mac : Salangane ne s'y compile qu'une fois.
     * Et surtout pas `.build` : `swift package deploy-android` le tient déjà, et s'y remettre attendrait sans fin.
     */
    @get:Internal protected val scratch get() = caches.resolve("compilation-swift-6.4.4-${System.getProperty("os.arch")}")

    protected fun run(vararg command: String, output: OutputStream? = null, errors: OutputStream? = null, mayFail: Boolean = false) = processes.exec {
        commandLine(*command)
        environment("ANDROID_NDK_HOME", tool("android-ndk-r30").path)
        output?.let { standardOutput = it }
        errors?.let { errorOutput = it }
        isIgnoreExitValue = mayFail
    }.exitValue

    /** ARM 64 bits, Android 7 au minimum. Les mêmes options partout, sinon SwiftPM recommencerait tout. */
    // Des fonctions, et non des propriétés : Gradle lit celles-ci en préparant la compilation, trop tôt pour télécharger.
    /** ARM 64 bits, Android 7 au minimum. Les mêmes options partout, sinon SwiftPM recommencerait tout. */
    protected fun android() = arrayOf("--swift-sdks-path", tool("sdk").path, "--swift-sdk", "swift-6.4.4-RELEASE_android", "--triple", "aarch64-unknown-linux-android24",
        "--static-swift-stdlib", "-Xswiftc", "-enforce-exclusivity=unchecked",
        // SwiftPM relie ces bibliothèques, mais ne sait pas qu'elles contiennent aussi des modules Swift et une macro.
        "-Xswiftc", "-I${binary("SwiftJavaAndroid").resolve("include").path}", "-Xswiftc", "-I${binary("SwiftSyntaxMac").resolve("include").path}", "-Xswiftc", "-load-plugin-executable", "-Xswiftc", "${binary("SwiftJavaAndroid").resolve("SwiftJavaMacros").path}#SwiftJavaMacros")

    /** Les binaires de swift-java et de swift-syntax, téléchargés par SwiftPM d'après le `Package.swift` de Salangane. */
    @Transient private var binaries: Map<String, File>? = null
    private fun binary(name: String): File {
        val found = binaries ?: run {
            run(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "package", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "resolve")
            // Leur dossier dépend du nom que porte celui de Salangane : SwiftPM l'écrit ici.
            val state = (JsonSlurper().parse(scratch.resolve("workspace-state.json")) as Map<*, *>)["object"] as Map<*, *>
            (state["artifacts"] as List<*>).associate { artifact -> (artifact as Map<*, *>).let { it["targetName"] as String to File(it["path"] as String) } }
        }
        binaries = found
        return found[name] ?: throw GradleException("SwiftPM n'a pas téléchargé $name")
    }
    /** L'outil qui écrit le Swift, et ce qu'il sait déjà traduire. */
    protected fun swiftJavaTool() = binary("SwiftJavaTool")

    /** Compile, et rend le dossier où SwiftPM a rangé le résultat. */
    protected fun build(vararg options: String): File {
        val command = arrayOf(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "build", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", "release", *options)
        run(*command)
        val folder = ByteArrayOutputStream()
        run(*command, "--show-bin-path", output = folder)
        return File(folder.toString().trim())
    }
}
