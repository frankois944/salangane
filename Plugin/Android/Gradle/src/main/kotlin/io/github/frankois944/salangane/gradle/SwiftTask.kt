package io.github.frankois944.salangane.gradle

import groovy.json.JsonSlurper
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.OutputStream
import java.security.MessageDigest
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
internal const val SETUP_HINT = ". What this Mac needs: swift package --disable-sandbox setup"

/**
 * The version of a tool, in `Plugin/dependencies.json`. Read every time: Gradle stays in memory, and would not see a change.
 * With `readText`, so that Gradle notices the file for its configuration cache.
 */
internal fun toolVersion(name: String) = ((JsonSlurper().parseText(SalanganeSettings.root.resolve("Plugin/dependencies.json").readText()) as Map<*, *>)[name] as Map<*, *>)["version"] as String

/** Calls SwiftPM: the one from swift.org, as Xcode's does not target Android. */
abstract class SwiftTask @Inject constructor(@get:Internal protected val processes: ExecOperations) : DefaultTask() {
    /** What `Places` needs to find the tools. */
    @get:Internal abstract val tools: Property<String>
    @get:Internal abstract val androidSDK: DirectoryProperty
    @get:Internal abstract val variables: MapProperty<String, String>
    @get:Internal abstract val swiftPackage: DirectoryProperty
    /** `debug` for the debug app: quicker to build, and Xcode can follow it step by step. `release`, optimised, for the release app. */
    @get:Input abstract val configuration: Property<String>
    /** Counts the lines the tests go through (`-Psalangane.coverage=true`). Only for Salangane's own tests. */
    @get:Input abstract val coverage: Property<Boolean>
    /** Another folder than the one of every app (`-Psalangane.cache`): Salangane's own tests build several apps at the same time. */
    @get:Internal abstract val cache: Property<String>
    /** How long to wait before building once more, in milliseconds (`-Psalangane.pause`). Only Salangane's own tests change it. */
    @get:Internal abstract val retryPause: Property<Long>

    // A new version builds everything again.
    @get:Input val swiftVersion: String get() = toolVersion("swift")
    @get:Input val ndkVersion: String get() = toolVersion("ndk")
    // So does another place: what the debugger opens is written with it.
    @get:Input val toolPaths: List<String> get() = places.let { listOf(it.swift.path, it.swiftSDKs.path, it.ndk.path) }
    // Looked for every time: Gradle keeps its configuration, and a tool may have moved since.
    @get:Internal internal val places get() = Places(tools.get(), androidSDK.get().asFile, variables.get())

    @get:Internal protected val caches get() = cache.orNull?.let(::File) ?: File(System.getProperty("user.home"), "Library/Caches/Salangane")
    /**
     * The same folder for every app on this Mac: Salangane is only built there once.
     * And above all not `.build`: `swift package android` already holds it, and a second SwiftPM would wait there forever.
     */
    @get:Internal protected val scratch get() = caches.resolve("build-swift-$swiftVersion-${System.getProperty("os.arch")}${if (coverage.get()) "-coverage" else ""}")

    protected fun run(vararg command: String, output: OutputStream? = null, errors: OutputStream? = null, mayFail: Boolean = false) =
        start(command, output, errors).also { if (!mayFail) it.assertNormalExitValue() }.exitValue

    private fun start(command: Array<out String>, output: OutputStream?, errors: OutputStream?) = processes.exec {
        commandLine(*command)
        // SwiftPM notes what it read in `Package.swift` under its text and its variables: with this one, it reads it again when files come or go, and only then.
        fileNames()?.let { environment("SALANGANE_FILES", it) }
        // SwiftPM reads the second one first: a wrong one, left by the developer, would win.
        environment("ANDROID_NDK_HOME", places.ndk.path)
        environment("ANDROID_NDK_ROOT", places.ndk.path)
        output?.let { standardOutput = it }
        errors?.let { errorOutput = it }
        isIgnoreExitValue = true
    }

    /**
     * `swift build`. When memory is short, macOS empties the cache where SwiftPM 6.4.4 notes the place of the NDK, and SwiftPM then says that there is none
     * (https://github.com/swiftlang/swift-build/pull/1799): only then, it is started again, five times in all. Memory can stay short for a while, and a build that fails this way only takes a moment: each time, it waits two seconds more.
     * `LostNDK.swift` does the same for the tests of the engine: change them together.
     */
    protected fun swiftBuild(vararg options: String, output: OutputStream? = null, errors: OutputStream? = null, mayFail: Boolean = false): Int {
        val command = arrayOf(places.swift.path, "build", *options)
        repeat(4) { attempt ->
            val said = Listener(output ?: System.out)
            val complained = Listener(errors ?: System.err)
            val result = start(command, said, complained)
            said.finish()
            complained.finish()
            if (result.exitValue == 0 || !(said.lostNDK || complained.lostNDK)) {
                if (!mayFail) result.assertNormalExitValue()
                return result.exitValue
            }
            logger.lifecycle("SwiftPM did not see the Android NDK, which is there: building once more")
            Thread.sleep(retryPause.get() * (attempt + 1))
        }
        // The last time, the message is shown if it comes again.
        return run(*command, output = output, errors = errors, mayFail = mayFail)
    }

    /** Lets everything through line by line, except the wrong message: Xcode would count it as an error. */
    private class Listener(private val next: OutputStream) : OutputStream() {
        var lostNDK = false
        private val line = ByteArrayOutputStream()

        override fun write(byte: Int) { line.write(byte); if (byte == '\n'.code) finish() }

        fun finish() {
            if ("No Android NDK is installed at any of the standard locations" in line.toString()) lostNDK = true else line.writeTo(next)
            line.reset()
            next.flush()
        }
    }

    /** All that a `Package.swift` looks at besides its own text: the names of the files of its folder, to leave resources out. */
    @Transient private var listed: String? = null
    private fun fileNames(): String? = listed ?: swiftPackage.orNull?.asFile?.let { root ->
        val names = root.walk().onEnter { it == root || it.name !in setOf(".build", ".git", ".gradle", ".swiftpm") }.map { it.relativeTo(root).path }
        sha256(names.sorted().joinToString("\n"))
    }?.also { listed = it }

    private fun sha256(text: String) = MessageDigest.getInstance("SHA-256").digest(text.toByteArray()).joinToString("") { "%02x".format(it) }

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
            // Where they are is written here, by the last app built with this cache, which may use another Salangane. SwiftPM takes a moment to resolve:
            // it is asked only when the files noted are not the ones Salangane's `Package.swift` asks for.
            val asked = SalanganeSettings.root.resolve("Package.swift").readText()
            fun noted(): List<Pair<Map<*, *>, File>> {
                val state = scratch.resolve("workspace-state.json").takeIf { it.isFile } ?: return emptyList()
                val artifacts = ((JsonSlurper().parse(state) as Map<*, *>)["object"] as Map<*, *>)["artifacts"] as List<*>
                return artifacts.map { artifact -> (artifact as Map<*, *>).let { it to File(it["path"] as String) } }
            }
            fun isAskedFor(artifact: Map<*, *>) = (artifact["source"] as Map<*, *>)["checksum"].let { it != null && "$it" in asked }
            val current = noted().takeIf { found -> found.isNotEmpty() && found.all { (artifact, file) -> isAskedFor(artifact) && file.exists() } } ?: run {
                run(places.swift.path, "package", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "resolve")
                noted()
            }
            current.associate { (artifact, file) -> artifact["targetName"] as String to file }
        }
        binaries = found
        return found[name] ?: throw GradleException("SwiftPM did not download $name")
    }
    /** Its Swift, its C headers and its macro. */
    protected fun swiftJavaLibrary() = binary("SwiftJavaAndroid")
    /** The tool that writes the Swift, and what it can already translate. */
    protected fun swiftJavaTool() = binary("SwiftJavaTool")

    /** Builds, and returns the folder where SwiftPM put the result. */
    protected fun build(vararg others: String): File {
        val options = arrayOf("--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", configuration.get(), *others)
        swiftBuild(*options)
        // Asked once for each set of options: to answer, SwiftPM loads the whole package again.
        val noted = scratch.resolve("salangane-products-${sha256(options.joinToString("\n"))}")
        noted.takeIf { it.isFile }?.let { File(it.readText()) }?.takeIf { it.isDirectory }?.let { return it }
        val folder = ByteArrayOutputStream()
        swiftBuild(*options, "--show-bin-path", output = folder)
        return File(folder.toString().trim()).also { noted.writeText(it.path) }
    }
}
