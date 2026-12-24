plugins {
    `kotlin-dsl`
}

// Les versions d'Android et de Kotlin de toutes les apps : elles n'ont pas à les écrire.
dependencies {
    implementation("com.android.tools.build:gradle:9.3.0")
    runtimeOnly("org.jetbrains.kotlin:kotlin-gradle-plugin:2.4.21")
}

// Le plugin doit retrouver `Swift/` et `Kotlin/`, à côté de lui.
val folder = layout.projectDirectory.dir("..").asFile.canonicalPath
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
