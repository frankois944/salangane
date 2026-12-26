import java.util.Properties

// Builds the Swift, imports the Kotlin, and takes the identifier, the name, the version and the permissions from Package.swift.
plugins { id("io.github.frankois944.salangane") }

// This project is yours: Salangane created it and never changes it. What is written here wins over Package.swift.
android {
    // The key that signs the app for the store. keystore.properties goes next to settings.gradle.kts, outside the repository, with four lines:
    // storeFile (from that folder), storePassword, keyAlias and keyPassword.
    val keys = rootProject.file("keystore.properties")
    if (keys.exists()) {
        val values = keys.reader().use { Properties().apply { load(it) } }
        signingConfigs.create("release") {
            storeFile = rootProject.file(values.getProperty("storeFile"))
            storePassword = values.getProperty("storePassword")
            keyAlias = values.getProperty("keyAlias")
            keyPassword = values.getProperty("keyPassword")
        }
        buildTypes.getByName("release").signingConfig = signingConfigs.getByName("release")
    }
}

dependencies {
}
