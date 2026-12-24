package io.github.frankois944.salangane.gradle

import org.gradle.api.DefaultTask
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.TaskAction

/** Les fichiers de `Common` qui ne sont pas du Swift (textes traduits, données) : Swift les lit sous le même nom. */
abstract class CopyResources : DefaultTask() {
    @get:InputFiles abstract val files: ConfigurableFileCollection
    @get:OutputDirectory abstract val output: DirectoryProperty

    @TaskAction fun copy() {
        output.get().asFile.deleteRecursively()
        for (file in files) file.copyTo(output.get().file("app/${file.name}").asFile, overwrite = true)
    }
}
