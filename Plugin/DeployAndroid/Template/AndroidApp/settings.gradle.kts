pluginManagement {
    // `swift package --disable-sandbox deploy-android` writes there where Salangane is on this machine.
    val salangane = file("local.properties").takeIf { it.exists() }?.reader()?.use { java.util.Properties().apply { load(it) } }?.getProperty("salangane.dir")
        ?: error("Run this once, next to Package.swift: swift package --disable-sandbox deploy-android --build-only")
    includeBuild("$salangane/Plugin/Android/Gradle")
    repositories { google(); mavenCentral(); gradlePluginPortal() }
}
plugins { id("io.github.frankois944.salangane.settings") }
rootProject.name = "AndroidApp"
