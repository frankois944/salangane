package io.github.frankois944.salangane.gradle

import java.io.ByteArrayOutputStream
import java.io.File
import javax.inject.Inject
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.ListProperty
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.Internal
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations

/**
 * What Xcode reads to complete the Swift of the `Android` folder, and to follow its imports: the modules made from Kotlin and Java, in `.build/xcode`.
 *
 * Its editor refuses those of the build, written by the Swift of swift.org. These are written by its own compiler, for the Mac: nothing runs them.
 * Without them the app is the same: a failure is said, and does not stop the build. So they are only written when Xcode builds (`salangane.xcode`).
 */
abstract class PrepareXcode @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    /** The `.kotlin(…)` modules of `Package.swift`, the app's own first: the others can use it. */
    @get:Input abstract val modules: ListProperty<String>
    @get:Internal abstract val sources: DirectoryProperty
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val generated: ConfigurableFileCollection
    /** `SalanganeKotlin`, and Salangane's `Package.swift`, which says which swift-java binaries to take. */
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val salangane: ConfigurableFileCollection
    @get:Internal abstract val salanganeKotlin: DirectoryProperty
    @get:OutputDirectory abstract val output: DirectoryProperty

    // Another Xcode does not read these modules either. After a failure, there is no note: the next build tries again, and says it again.
    private val note get() = output.get().asFile.resolve("compiler.txt")
    init { outputs.upToDateWhen { task -> (task as PrepareXcode).let { it.note.exists() && it.note.readText() == it.compiler() } } }

    @TaskAction fun prepare() {
        val folder = output.get().asFile
        folder.deleteRecursively()
        folder.mkdirs()
        val library = swiftJavaLibrary()
        for (name in listOf("CSwiftJavaJNI.h", "module.modulemap")) library.resolve("include/$name").copyTo(folder.resolve(name))
        library.resolve("SwiftJavaMacros").copyTo(folder.resolve("SwiftJavaMacros")).setExecutable(true)
        val all = listOf("SwiftJavaJNICore", "SwiftJava", "JavaUtil").map { it to library.resolve("Sources/$it") } + ("SalanganeKotlin" to salanganeKotlin.get().asFile) +
            modules.get().map { it to sources.get().asFile.resolve(it) }
        for ((name, from) in all) {
            val said = ByteArrayOutputStream()
            val files = from.walk().filter { it.extension == "swift" }.map { it.path }.sorted().toList()
            // The body of a function says nothing to who calls it: without them, a large library takes a few seconds.
            val result = xcode(said, "swiftc", "-emit-module", "-module-name", name, "-emit-module-path", folder.resolve("$name.swiftmodule").path, "-swift-version", "5", "-package-name", "salangane",
                "-target", "arm64-apple-macos15", "-I", folder.path, "-load-plugin-executable", "${folder.resolve("SwiftJavaMacros").path}#SwiftJavaMacros", "-suppress-warnings",
                "-Xfrontend", "-experimental-skip-non-inlinable-function-bodies", *files.toTypedArray())
            if (result != 0) {
                // The line that is wrong, rather than the "command failed" that may come before it.
                val errors = said.toString().lines().filter { "error:" in it }
                val first = errors.firstOrNull { ": error:" in it } ?: errors.firstOrNull().orEmpty()
                return logger.warn("warning: Xcode will not complete the Swift of the Android folder: $name does not build with its compiler. ${first.trim()}")
            }
        }
        note.writeText(compiler())
    }

    // The number of the driver comes apart, among the errors: mixed, the two would not always be in the same order.
    private fun compiler() = ByteArrayOutputStream().also { xcode(it, "swiftc", "--version", errors = ByteArrayOutputStream()) }.toString()

    private fun xcode(said: ByteArrayOutputStream, vararg command: String, errors: ByteArrayOutputStream = said) = processes.exec {
        commandLine("/usr/bin/xcrun", "--sdk", "macosx", *command)
        // SwiftPM points them at the Swift of swift.org.
        for (name in listOf("DEVELOPER_DIR", "SDKROOT", "TOOLCHAINS")) environment.remove(name)
        standardOutput = said
        errorOutput = errors
        isIgnoreExitValue = true
    }.exitValue
}
