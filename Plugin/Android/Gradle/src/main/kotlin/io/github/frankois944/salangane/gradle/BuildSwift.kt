package io.github.frankois944.salangane.gradle

import groovy.json.JsonOutput
import javax.inject.Inject
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.RegularFileProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.OutputFile
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations

/** The screens of `Common`, built for Android (64-bit ARM, Android 7 at least). */
abstract class BuildSwift @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val sources: ConfigurableFileCollection
    @get:Input abstract val library: Property<String>
    @get:OutputDirectory abstract val output: DirectoryProperty
    /** What the debugger needs from here, for `deploy-android --debug`. */
    @get:OutputFile abstract val debugger: RegularFileProperty

    @TaskAction fun build() {
        val built = build(*android())
        val llvm = tool("android-ndk-r30/toolchains/llvm/prebuilt/darwin-x86_64")
        val folder = output.get().asFile.resolve("arm64-v8a")
        folder.mkdirs()
        val name = "lib${library.get()}.so"
        run("$llvm/bin/llvm-strip", "--strip-unneeded", "-o", folder.resolve(name).path, built.resolve(name).path)
        // Swift relies on it, and Android does not provide it.
        llvm.resolve("sysroot/usr/lib/aarch64-linux-android/libc++_shared.so").copyTo(folder.resolve("libc++_shared.so"), overwrite = true)
        // The app receives a library without its symbols, far lighter: the debugger reads them in the original.
        debugger.get().asFile.writeText(JsonOutput.toJson(mapOf(
            "symbols" to built.path,
            "server" to llvm.resolve("lib/clang").listFiles().orEmpty().map { it.resolve("lib/linux/aarch64/lldb-server") }.first { it.exists() }.path)))
    }
}
