package io.github.frankois944.salangane.gradle

import groovy.json.JsonSlurper
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.OutputStream
import javax.inject.Inject
import org.gradle.api.DefaultTask
import org.gradle.api.GradleException
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.MapProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.Internal
import org.gradle.process.ExecOperations

/** Ends the messages about a missing tool. */
internal const val SETUP_HINT = ". What this Mac needs: swift package --disable-sandbox setup-android"

/**
 * The version of a tool, in `Plugin/dependencies.json`. Read every time: Gradle stays in memory, and would not see a change.
 * With `readText`, so that Gradle notices the file for its configuration cache.
 */
internal fun toolVersion(name: String) = ((JsonSlurper().parseText(SalanganeSettings.root.resolve("Plugin/dependencies.json").readText()) as Map<*, *>)[name] as Map<*, *>)["version"] as String

/** Calls SwiftPM: the one from swift.org, as Xcode's does not target Android. */
abstract class SwiftTask @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    /** What `Places` needs to find the tools. */
    @get:Internal abstract val tools: Property<String>
    @get:Internal abstract val androidSDK: DirectoryProperty
    @get:Internal abstract val variables: MapProperty<String, String>
    @get:Internal abstract val swiftPackage: DirectoryProperty
    /** `release`, or `debug` to follow the Swift step by step from Xcode: slower, but every variable can be read. */
    @get:Input abstract val configuration: Property<String>
    /** Counts the lines the tests go through (`-Psalangane.coverage=true`). Only for Salangane's own tests. */
    @get:Input abstract val coverage: Property<Boolean>

    // A new version builds everything again.
    @get:Input val swiftVersion: String get() = toolVersion("swift")
    @get:Input val ndkVersion: String get() = toolVersion("ndk")
    // So does another place: what the debugger opens is written with it.
    @get:Input val toolPaths: List<String> get() = places.let { listOf(it.swift.path, it.swiftSDKs.path, it.ndk.path) }
    // Looked for every time: Gradle keeps its configuration, and a tool may have moved since.
    @get:Internal internal val places get() = Places(tools.get(), androidSDK.get().asFile, variables.get())

    @get:Internal protected val caches get() = File(System.getProperty("user.home"), "Library/Caches/Salangane")
    /**
     * The same folder for every app on this Mac: Salangane is only built there once.
     * And above all not `.build`: `swift package deploy-android` already holds it, and a second SwiftPM would wait there forever.
     */
    @get:Internal protected val scratch get() = caches.resolve("build-swift-$swiftVersion-${System.getProperty("os.arch")}${if (coverage.get()) "-coverage" else ""}")

    protected fun run(vararg command: String, output: OutputStream? = null, errors: OutputStream? = null, mayFail: Boolean = false) = processes.exec {
        commandLine(*command)
        environment("ANDROID_NDK_HOME", places.ndk.path)
        output?.let { standardOutput = it }
        errors?.let { errorOutput = it }
        isIgnoreExitValue = mayFail
    }.exitValue

    // Functions, not properties: Gradle reads those while preparing the build, too early to download anything.
    /** 64-bit ARM, Android 7 at least. The same options everywhere, or SwiftPM would start all over again. */
    protected fun android() = arrayOf("--swift-sdks-path", places.swiftSDKs.path, "--swift-sdk", "swift-${toolVersion("swiftSDK")}-RELEASE_android", "--triple", "aarch64-unknown-linux-android24",
        "--static-swift-stdlib", "-Xswiftc", "-enforce-exclusivity=unchecked",
        // SwiftPM links these libraries, but does not know that they also hold Swift modules and a macro.
        "-Xswiftc", "-I${binary("SwiftJavaAndroid").resolve("include").path}", "-Xswiftc", "-I${binary("SwiftSyntaxMac").resolve("include").path}",
        "-Xswiftc", "-load-plugin-executable", "-Xswiftc", "${binary("SwiftJavaAndroid").resolve("SwiftJavaMacros").path}#SwiftJavaMacros",
        *if (coverage.get()) arrayOf("--enable-code-coverage", "-Xswiftc", "-DSALANGANE_COVERAGE") else emptyArray())

    /** The binaries of swift-java and swift-syntax, downloaded by SwiftPM from Salangane's `Package.swift`. */
    @Transient private var binaries: Map<String, File>? = null
    private fun binary(name: String): File {
        val found = binaries ?: run {
            run(places.swift.path, "package", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "resolve")
            // Their folder depends on the name of Salangane's own: SwiftPM writes it here.
            val state = (JsonSlurper().parse(scratch.resolve("workspace-state.json")) as Map<*, *>)["object"] as Map<*, *>
            (state["artifacts"] as List<*>).associate { artifact -> (artifact as Map<*, *>).let { it["targetName"] as String to File(it["path"] as String) } }
        }
        binaries = found
        return found[name] ?: throw GradleException("SwiftPM did not download $name")
    }
    /** The tool that writes the Swift, and what it can already translate. */
    protected fun swiftJavaTool() = binary("SwiftJavaTool")

    /** Builds, and returns the folder where SwiftPM put the result. */
    protected fun build(vararg options: String): File {
        val command = arrayOf(places.swift.path, "build", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", configuration.get(), *options)
        run(*command)
        val folder = ByteArrayOutputStream()
        run(*command, "--show-bin-path", output = folder)
        return File(folder.toString().trim())
    }
}
