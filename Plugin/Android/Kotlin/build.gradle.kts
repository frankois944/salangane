plugins {
    id("com.android.library")
}

android {
    namespace = "io.github.frankois944.salangane"
    compileSdk = 37
    defaultConfig {
        minSdk = 24
        consumerProguardFiles("proguard.pro")
    }
}

dependencies {
    api("androidx.activity:activity:1.13.0")
    api("androidx.core:core:1.19.0")
    // Required by `activity`, and pinned to have a single version: as `api`, or the app would look for another one.
    api("androidx.collection:collection:1.5.0")
    api("androidx.compose.runtime:runtime-annotation:1.12.1")
    api("androidx.lifecycle:lifecycle-viewmodel-savedstate:2.10.0")
}
