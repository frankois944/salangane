package io.github.frankois944.salangane.gradle

import javax.inject.Inject
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.provider.Property
import org.gradle.api.tasks.Input
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import org.gradle.process.ExecOperations

/** Les écrans de `Common`, compilés pour Android (ARM 64 bits, Android 7 au minimum). */
abstract class BuildSwift @Inject constructor(processes: ExecOperations) : SwiftTask(processes) {
    @get:InputFiles @get:PathSensitive(PathSensitivity.RELATIVE) abstract val sources: ConfigurableFileCollection
    @get:Input abstract val library: Property<String>
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun build() {
        val built = build(*android())
        val llvm = tool("android-ndk-r30/toolchains/llvm/prebuilt/darwin-x86_64")
        val folder = output.get().asFile.resolve("arm64-v8a")
        folder.mkdirs()
        val name = "lib${library.get()}.so"
        run("$llvm/bin/llvm-strip", "--strip-unneeded", "-o", folder.resolve(name).path, built.resolve(name).path)
        // Swift s'appuie dessus, et Android ne la fournit pas.
        llvm.resolve("sysroot/usr/lib/aarch64-linux-android/libc++_shared.so").copyTo(folder.resolve("libc++_shared.so"), overwrite = true)
    }
}
