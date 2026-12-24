package io.github.frankois944.salangane.gradle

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

/** Calls SwiftPM. The `tools` folder must hold the Swift from swift.org (Xcode's does not target Android), its Android SDK and the NDK. */
abstract class SwiftTask @Inject constructor(private val processes: ExecOperations) : DefaultTask() {
    @get:Input abstract val tools: Property<String>
    @get:Internal abstract val swiftPackage: DirectoryProperty

    protected fun tool(name: String): File {
        if (tools.get().isEmpty()) throw GradleException("Say where the Swift tools are: swift.tools in local.properties, or SWIFT_ANDROID_TOOLS")
        return File(tools.get(), name).also { if (!it.exists()) throw GradleException("$it is missing") }
    }
    @get:Internal protected val caches get() = File(System.getProperty("user.home"), "Library/Caches/Salangane")
    /**
     * The same folder for every app on this Mac: swift-java, its modules and Salangane are only built there once.
     * And above all not `.build`: `swift package deploy-android` already holds it, and a second SwiftPM would wait there forever.
     */
    @get:Internal protected val scratch get() = caches.resolve("build-swift-6.4.4-${System.getProperty("os.arch")}")

    protected fun run(vararg command: String, output: OutputStream? = null, errors: OutputStream? = null, mayFail: Boolean = false) = processes.exec {
        commandLine(*command)
        environment("ANDROID_NDK_HOME", tool("android-ndk-r30").path)
        output?.let { standardOutput = it }
        errors?.let { errorOutput = it }
        isIgnoreExitValue = mayFail
    }.exitValue

    /** 64-bit ARM, Android 7 at least. The same options everywhere, or SwiftPM would start all over again. */
    @get:Internal protected val android get() = arrayOf("--swift-sdks-path", tool("sdk").path, "--swift-sdk", "swift-6.4.4-RELEASE_android", "--triple", "aarch64-unknown-linux-android24",
        "--static-swift-stdlib", "-Xswiftc", "-enforce-exclusivity=unchecked")

    /** Builds, and returns the folder where SwiftPM put the result. */
    protected fun build(vararg options: String): File {
        val command = arrayOf(tool("swift-6.4.4-RELEASE/usr/bin/swift").path, "build", "--package-path", swiftPackage.get().asFile.path, "--scratch-path", scratch.path, "-c", "release", *options)
        run(*command)
        val folder = ByteArrayOutputStream()
        run(*command, "--show-bin-path", output = folder)
        return File(folder.toString().trim())
    }
}
