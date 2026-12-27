plugins {
    `kotlin-dsl`
}

// The Android and Kotlin versions of every app: they do not have to write them.
dependencies {
    implementation("com.android.tools.build:gradle:9.3.0")
    // Part of the one above, with its number plus 23: Google's own converter of SVG images.
    implementation("com.android.tools:sdk-common:32.3.0")
    // Also part of it, at its own number: writes classes.
    implementation("org.ow2.asm:asm-commons:9.9")
    runtimeOnly("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.21")
}

// The plugin has to find the rest of Salangane.
val folder = layout.projectDirectory.dir("../../..").asFile.canonicalPath
tasks.processResources {
    inputs.property("folder", folder)
    val text = resources.text.fromString(folder)
    from(text) { rename { "salangane.txt" } }
}

gradlePlugin {
    plugins {
        create("settings") {
            id = "io.github.frankois944.salangane.settings"
            implementationClass = "io.github.frankois944.salangane.gradle.SalanganeSettings"
        }
        create("app") {
            id = "io.github.frankois944.salangane"
            implementationClass = "io.github.frankois944.salangane.gradle.SalanganeApp"
        }
    }
}
