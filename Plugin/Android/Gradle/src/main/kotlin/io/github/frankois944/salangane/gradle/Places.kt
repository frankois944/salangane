package io.github.frankois944.salangane.gradle

import java.io.File
import java.util.Properties
import org.gradle.api.GradleException

/**
 * Where the tools are: first where their own installers put them, then in the folders the developer chose. Only the version we need counts.
 * The same as `Places` in `Dependencies.swift`, which explains it: change them together.
 */
internal class Places(chosen: String, private val androidSDK: File?, private val variables: Map<String, String>) {
    private val home = File(System.getProperty("user.home"))
    private val chosen = chosen.split(":").filter { it.isNotEmpty() }.map(::File)
    // An empty variable is as if it was not there.
    private fun variable(name: String) = variables[name]?.ifEmpty { null }?.let(::File)

    private val toolchains get() = variable("SWIFTLY_TOOLCHAINS_DIR") ?: home.resolve("Library/Developer/Toolchains")

    val swift get() = "swift-${toolVersion("swift")}-RELEASE".let { name ->
        (listOf(toolchains) + chosen).flatMap { listOf(it.resolve("$name.xctoolchain"), it.resolve(name)) } }
        .map { it.resolve("usr/bin/swift") }.firstOrNull { it.exists() } ?: missing("Swift ${toolVersion("swift")} of swift.org")
    /** The folder that holds it: SwiftPM wants that one. */
    val swiftSDKs get() = listOf(toolchains, home.resolve("Library/org.swift.swiftpm/swift-sdks")).plus(chosen.flatMap { listOf(it, it.resolve("sdk")) })
        .firstOrNull { it.resolve("swift-${toolVersion("swiftSDK")}-RELEASE_android.artifactbundle/swift-android/swift-sdk.json").exists() } ?: missing("The Swift SDK ${toolVersion("swiftSDK")} for Android")
    val ndk: File get() {
        val version = toolVersion("ndk")
        val places = listOfNotNull(variable("ANDROID_NDK_HOME"), variable("ANDROID_NDK_ROOT")) + androidSDK?.resolve("ndk")?.listFiles().orEmpty().sorted() + chosen.map { it.resolve("android-ndk-$version") }
        return places.firstOrNull { folder ->
            val description = folder.resolve("source.properties")
            description.exists() && folder.resolve("toolchains/llvm/prebuilt/darwin-x86_64").exists() && Properties().apply { load(description.readText().reader()) }.getProperty("Pkg.ReleaseName") == version
        } ?: missing("The Android NDK $version")
    }

    private fun missing(name: String): Nothing = throw GradleException("$name was not found$SETUP_HINT")

    companion object { val VARIABLES = listOf("SWIFTLY_TOOLCHAINS_DIR", "ANDROID_NDK_HOME", "ANDROID_NDK_ROOT") }
}
