pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "ExempleSalangane"
include(":app", ":salangane")
// La bibliothèque réutilisable, à côté de l'exemple.
project(":salangane").projectDir = file("../../Kotlin")
