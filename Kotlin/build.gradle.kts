plugins {
    id("com.android.library")
}

android {
    namespace = "io.github.frankois944.salangane"
    compileSdk = 37
    defaultConfig {
        minSdk = 28
        consumerProguardFiles("proguard.pro")
    }
}

dependencies {
    api("androidx.activity:activity:1.13.0")
    api("androidx.core:core:1.19.0")
    // Demandés par `activity`, et fixés pour n'avoir qu'une version : en `api`, sinon l'app en chercherait une autre.
    api("androidx.collection:collection:1.5.0")
    api("androidx.compose.runtime:runtime-annotation:1.12.1")
    api("androidx.lifecycle:lifecycle-viewmodel-savedstate:2.10.0")
}
